import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';

/// Um deck do WispDj: toca uma musica do aparelho, com volume,
/// velocidade, equalizador (grave/agudo) e modo voz.
class DeckController extends ChangeNotifier {
  DeckController(this.label);

  final String label; // "A" ou "B"

  final AndroidEqualizer equalizer = AndroidEqualizer();
  late final AudioPlayer player = AudioPlayer(
    audioPipeline: AudioPipeline(androidAudioEffects: [equalizer]),
  );

  String? title;
  String? path;
  double volume = 0.85;
  double crossGain = 1.0;
  double speed = 1.0;
  bool voiceMode = false;
  bool loading = false;

  double bass = 0.0; // -1..1, vem do painel de efeitos
  double treble = 0.0; // -1..1

  AndroidEqualizerParameters? _eqParams;
  final List<StreamSubscription<dynamic>> _subs = [];

  bool get hasTrack => path != null;
  bool get playing => player.playing;
  Duration get position => player.position;
  Duration get duration => player.duration ?? Duration.zero;
  int? get audioSessionId => player.androidAudioSessionId;

  void init() {
    _subs.add(player.playerStateStream.listen((_) => notifyListeners()));
    _subs.add(player.positionStream.listen((_) => notifyListeners()));
    _subs.add(player.durationStream.listen((_) => notifyListeners()));
  }

  Future<void> load(String filePath, String fileTitle) async {
    loading = true;
    notifyListeners();
    try {
      await player.setFilePath(filePath);
      path = filePath;
      title = fileTitle;
      await _applyVolume();
      await player.setSpeed(speed);
      await _setupEqualizer();
      await applyEq();
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  Future<void> togglePlay() async {
    if (!hasTrack) return;
    if (player.playing) {
      await player.pause();
    } else {
      if (duration > Duration.zero && position >= duration) {
        await player.seek(Duration.zero);
      }
      await player.play();
    }
    notifyListeners();
  }

  Future<void> stop() async {
    await player.pause();
    await player.seek(Duration.zero);
    notifyListeners();
  }

  Future<void> setVolume(double value) async {
    volume = value.clamp(0.0, 1.0);
    await _applyVolume();
    notifyListeners();
  }

  Future<void> setCrossGain(double gain) async {
    crossGain = gain.clamp(0.0, 1.0);
    await _applyVolume();
  }

  Future<void> _applyVolume() async {
    final effective = (volume * crossGain).clamp(0.0, 1.0);
    await player.setVolume(effective);
  }

  Future<void> setSpeed(double value) async {
    speed = value.clamp(0.5, 1.5);
    await player.setSpeed(speed);
    notifyListeners();
  }

  Future<void> setVoiceMode(bool on) async {
    voiceMode = on;
    await applyEq();
    notifyListeners();
  }

  Future<void> _setupEqualizer() async {
    try {
      await equalizer.setEnabled(true);
      _eqParams = await equalizer.parameters
          .timeout(const Duration(seconds: 3));
    } catch (_) {
      _eqParams = null; // aparelho sem equalizador: segue sem travar
    }
  }

  /// Aplica grave/agudo nas bandas do equalizador do Android.
  /// No modo voz, corta grave e agudo extremos e realca a faixa da
  /// voz humana, reduzindo o instrumental (aproximacao por filtro).
  Future<void> applyEq() async {
    final params = _eqParams;
    if (params == null) return;
    final minDb = params.minDecibels;
    final maxDb = params.maxDecibels;
    for (final band in params.bands) {
      final freq = band.centerFrequency;
      double gain;
      if (voiceMode) {
        if (freq < 200) {
          gain = minDb; // tira o peso do instrumental
        } else if (freq < 400) {
          gain = -6;
        } else if (freq <= 4000) {
          gain = 7; // faixa principal da voz
        } else if (freq <= 8000) {
          gain = -4;
        } else {
          gain = minDb + 3;
        }
      } else {
        // Peso do grave cai com a frequencia; o do agudo sobe.
        final lowWeight = freq <= 250
            ? 1.0
            : freq <= 1000
                ? 0.4
                : 0.0;
        final highWeight = freq >= 6000
            ? 1.0
            : freq >= 2500
                ? 0.4
                : 0.0;
        gain = (bass * lowWeight + treble * highWeight) * 10;
      }
      try {
        await band.setGain(gain.clamp(minDb, maxDb));
      } catch (_) {
        // banda recusou o ganho: ignora e continua
      }
    }
  }

  String get timeLabel {
    String fmt(Duration d) {
      final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
      final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
      return '$m:$s';
    }

    return '${fmt(position)} / ${fmt(duration)}';
  }

  double get progress {
    final total = duration.inMilliseconds;
    if (total <= 0) return 0;
    return (position.inMilliseconds / total).clamp(0.0, 1.0);
  }

  @override
  void dispose() {
    for (final sub in _subs) {
      sub.cancel();
    }
    player.dispose();
    super.dispose();
  }
}

/// Ganho de cada deck no crossfader (curva de potencia igual).
(double, double) crossfadeGains(double cross) {
  final angle = cross.clamp(0.0, 1.0) * math.pi / 2;
  return (math.cos(angle), math.sin(angle));
}

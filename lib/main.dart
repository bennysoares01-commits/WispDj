import 'dart:math' as math;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'deck_controller.dart';

const _blue = Color(0xFF00C2FF);
const _purple = Color(0xFFB537F2);
const _pink = Color(0xFFFF2E9E);
const _bg = Color(0xFF05060F);
const _card = Color(0xFF0B0E22);

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // Em pe e deitado: nao trava a orientacao.
  SystemChrome.setPreferredOrientations(DeviceOrientation.values);
  runApp(const WispDjApp());
}

class WispDjApp extends StatelessWidget {
  const WispDjApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'WispDj',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark(useMaterial3: true).copyWith(
        scaffoldBackgroundColor: _bg,
        colorScheme: const ColorScheme.dark(
          primary: _blue,
          secondary: _purple,
          surface: _card,
        ),
      ),
      home: const DjPage(),
    );
  }
}

class DjPage extends StatefulWidget {
  const DjPage({super.key});

  @override
  State<DjPage> createState() => _DjPageState();
}

class _DjPageState extends State<DjPage> {
  final DeckController deckA = DeckController('A');
  final DeckController deckB = DeckController('B');
  static const _effectsChannel = MethodChannel('wispdj/effects');

  double crossfade = 0.5;
  bool ecoOn = false;
  bool reverbOn = false;
  double bass = 0.0;
  double treble = 0.0;
  int orientationMode = 0; // 0 livre, 1 deitado, 2 em pe

  @override
  void initState() {
    super.initState();
    deckA.init();
    deckB.init();
    deckA.addListener(_refresh);
    deckB.addListener(_refresh);
    _applyCrossfade();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    deckA.removeListener(_refresh);
    deckB.removeListener(_refresh);
    deckA.dispose();
    deckB.dispose();
    super.dispose();
  }

  void _toast(String message) {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: const Color(0xFF141936),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Future<void> _pickTrack(DeckController deck) async {
    _toast('Escolha a musica do Deck ${deck.label}');
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.audio,
        allowMultiple: false,
      );
      final file = result?.files.single;
      if (file == null) return;
      final path = file.path;
      if (path == null) {
        _toast('Nao consegui abrir esse arquivo');
        return;
      }
      final title = file.name.replaceAll(RegExp(r'\.[^.]+$'), '');
      await deck.load(path, title);
      await _applyNativeEffects(deck);
      _toast('Deck ${deck.label}: $title');
    } catch (e) {
      _toast('Erro ao carregar a musica do Deck ${deck.label}');
    }
  }

  void _applyCrossfade() {
    final (gainA, gainB) = crossfadeGains(crossfade);
    deckA.setCrossGain(gainA);
    deckB.setCrossGain(gainB);
  }

  Future<void> _applyNativeEffects(DeckController deck) async {
    final session = deck.audioSessionId;
    if (session == null || session == 0) return;
    try {
      await _effectsChannel.invokeMethod('setEffect', {
        'session': session,
        'eco': ecoOn,
        'reverb': reverbOn,
      });
    } catch (_) {
      // Aparelho sem o efeito: o app continua tocando normal.
    }
  }

  Future<void> _toggleEffect({bool? eco, bool? reverb}) async {
    setState(() {
      if (eco != null) ecoOn = eco;
      if (reverb != null) reverbOn = reverb;
    });
    await _applyNativeEffects(deckA);
    await _applyNativeEffects(deckB);
    if (!deckA.hasTrack && !deckB.hasTrack) {
      _toast('Efeito ligado: vale quando a musica tocar');
    }
  }

  Future<void> _applyEqAll() async {
    deckA.bass = bass;
    deckA.treble = treble;
    deckB.bass = bass;
    deckB.treble = treble;
    await deckA.applyEq();
    await deckB.applyEq();
  }

  void _cycleOrientation() {
    setState(() => orientationMode = (orientationMode + 1) % 3);
    switch (orientationMode) {
      case 1:
        SystemChrome.setPreferredOrientations([
          DeviceOrientation.landscapeLeft,
          DeviceOrientation.landscapeRight,
        ]);
        _toast('Modo deitado');
        break;
      case 2:
        SystemChrome.setPreferredOrientations([
          DeviceOrientation.portraitUp,
          DeviceOrientation.portraitDown,
        ]);
        _toast('Modo em pe');
        break;
      default:
        SystemChrome.setPreferredOrientations(DeviceOrientation.values);
        _toast('Gira livre: em pe ou deitado');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF071228), _bg, Color(0xFF160726)],
          ),
        ),
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final landscape = constraints.maxWidth > constraints.maxHeight;
              return Column(
                children: [
                  _header(landscape),
                  Expanded(
                    child: landscape ? _landscapeBody() : _portraitBody(),
                  ),
                  const Padding(
                    padding: EdgeInsets.only(bottom: 4, top: 2),
                    child: Text(
                      'WispDj v0.1.1  •  by Benny',
                      style: TextStyle(color: Colors.white38, fontSize: 11),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _header(bool landscape) {
    return Padding(
      padding: EdgeInsets.fromLTRB(14, landscape ? 4 : 8, 8, 2),
      child: Row(
        children: [
          const _LogoMark(size: 34),
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              RichText(
                text: const TextSpan(
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1,
                  ),
                  children: [
                    TextSpan(
                        text: 'Wisp', style: TextStyle(color: Colors.white)),
                    TextSpan(
                      text: 'Dj',
                      style: TextStyle(color: _purple),
                    ),
                  ],
                ),
              ),
              const Text(
                'MODO PERFORMANCE',
                style: TextStyle(
                  color: Colors.white54,
                  fontSize: 10,
                  letterSpacing: 2,
                ),
              ),
            ],
          ),
          const Spacer(),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              border: Border.all(color: _blue.withOpacity(0.6)),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 7,
                  height: 7,
                  decoration: const BoxDecoration(
                    color: _blue,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 6),
                const Text('AO VIVO',
                    style: TextStyle(fontSize: 11, letterSpacing: 1)),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Girar a tela (em pe / deitado)',
            onPressed: _cycleOrientation,
            icon: const Icon(Icons.screen_rotation, color: Colors.white70),
          ),
        ],
      ),
    );
  }

  Widget _portraitBody() {
    return Column(
      children: [
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: _deckCard(deckA, _blue, compact: false)),
              Expanded(child: _deckCard(deckB, _pink, compact: false)),
            ],
          ),
        ),
        _mixerPanel(landscape: false),
      ],
    );
  }

  Widget _landscapeBody() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(child: _deckCard(deckA, _blue, compact: true)),
        SizedBox(width: 230, child: _mixerPanel(landscape: true)),
        Expanded(child: _deckCard(deckB, _pink, compact: true)),
      ],
    );
  }

  Widget _deckCard(DeckController deck, Color color,
      {required bool compact}) {
    final number = deck.label == 'A' ? '1' : '2';
    return Container(
      margin: const EdgeInsets.all(6),
      padding: EdgeInsets.all(compact ? 8 : 10),
      decoration: BoxDecoration(
        color: _card.withOpacity(0.92),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: color.withOpacity(0.55)),
        boxShadow: [
          BoxShadow(color: color.withOpacity(0.18), blurRadius: 18),
        ],
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final discSize = math.min(
            constraints.maxWidth * 0.86,
            constraints.maxHeight * (compact ? 0.34 : 0.36),
          );
          return Column(
            children: [
              Row(
                children: [
                  Text(
                    'DECK $number',
                    style: TextStyle(
                      color: color,
                      fontWeight: FontWeight.w800,
                      fontSize: compact ? 14 : 16,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                    decoration: BoxDecoration(
                      color: color.withOpacity(0.25),
                      borderRadius: BorderRadius.circular(5),
                    ),
                    child: Text(deck.label,
                        style: const TextStyle(
                            fontSize: 11, fontWeight: FontWeight.bold)),
                  ),
                  const Spacer(),
                  Text(
                    '${deck.speed >= 1 ? '+' : ''}${((deck.speed - 1) * 100).toStringAsFixed(0)}%',
                    style: const TextStyle(
                        fontSize: 13, fontWeight: FontWeight.bold),
                  ),
                ],
              ),
              const SizedBox(height: 2),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  deck.title ?? 'Nenhuma musica',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: compact ? 13 : 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  deck.hasTrack ? deck.timeLabel : 'Toque em Escolher',
                  style: TextStyle(color: color, fontSize: 11),
                ),
              ),
              const SizedBox(height: 4),
              _VinylDisc(deck: deck, color: color, size: discSize),
              SizedBox(height: compact ? 2 : 6),
              _Waveform(deck: deck, color: color, height: compact ? 22 : 30),
              _labeledSlider(
                label: 'VOL',
                color: color,
                value: deck.volume,
                min: 0,
                max: 1,
                onChanged: (v) => deck.setVolume(v),
              ),
              _labeledSlider(
                label: 'TEMPO',
                color: color,
                value: deck.speed,
                min: 0.5,
                max: 1.5,
                onChanged: (v) => deck.setSpeed(v),
              ),
              const Spacer(),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _roundButton(
                    icon: Icons.folder_open,
                    color: color,
                    size: compact ? 40 : 46,
                    tooltip: 'Escolher musica',
                    onTap: () => _pickTrack(deck),
                  ),
                  _roundButton(
                    icon: deck.loading
                        ? Icons.hourglass_top
                        : deck.playing
                            ? Icons.pause
                            : Icons.play_arrow,
                    color: color,
                    size: compact ? 54 : 64,
                    filled: true,
                    tooltip: deck.playing ? 'Pausar' : 'Tocar',
                    onTap: () {
                      if (!deck.hasTrack) {
                        _pickTrack(deck);
                      } else {
                        deck.togglePlay();
                      }
                    },
                  ),
                  _roundButton(
                    icon: Icons.stop,
                    color: color,
                    size: compact ? 40 : 46,
                    tooltip: 'Parar e voltar ao inicio',
                    onTap: () => deck.stop(),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _toggleChip(
                    label: 'VOZ',
                    icon: Icons.mic,
                    color: color,
                    on: deck.voiceMode,
                    onTap: () async {
                      await deck.setVoiceMode(!deck.voiceMode);
                      _toast(deck.voiceMode
                          ? 'Deck ${deck.label}: voz em destaque'
                          : 'Deck ${deck.label}: som normal');
                    },
                  ),
                  const SizedBox(width: 8),
                  _toggleChip(
                    label: 'ESCOLHER',
                    icon: Icons.library_music,
                    color: color,
                    on: false,
                    onTap: () => _pickTrack(deck),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _labeledSlider({
    required String label,
    required Color color,
    required double value,
    required double min,
    required double max,
    required ValueChanged<double> onChanged,
  }) {
    return Row(
      children: [
        SizedBox(
          width: 44,
          child: Text(label,
              style: const TextStyle(fontSize: 10, color: Colors.white60)),
        ),
        Expanded(
          child: SliderTheme(
            data: SliderTheme.of(context).copyWith(
              activeTrackColor: color,
              inactiveTrackColor: Colors.white12,
              thumbColor: color,
              overlayColor: color.withOpacity(0.2),
              trackHeight: 3,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 8),
            ),
            child: Slider(
              value: value.clamp(min, max),
              min: min,
              max: max,
              onChanged: onChanged,
            ),
          ),
        ),
      ],
    );
  }

  Widget _roundButton({
    required IconData icon,
    required Color color,
    required double size,
    required VoidCallback onTap,
    bool filled = false,
    String? tooltip,
  }) {
    final button = InkWell(
      onTap: onTap,
      customBorder: const CircleBorder(),
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: filled ? color.withOpacity(0.18) : Colors.transparent,
          border: Border.all(color: color, width: filled ? 2.4 : 1.4),
          boxShadow: filled
              ? [BoxShadow(color: color.withOpacity(0.45), blurRadius: 16)]
              : null,
        ),
        child: Icon(icon, color: filled ? Colors.white : color, size: size * 0.5),
      ),
    );
    return tooltip == null ? button : Tooltip(message: tooltip, child: button);
  }

  Widget _toggleChip({
    required String label,
    required IconData icon,
    required Color color,
    required bool on,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          color: on ? color.withOpacity(0.3) : Colors.white.withOpacity(0.04),
          border: Border.all(color: on ? color : Colors.white24),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: on ? Colors.white : Colors.white60),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: on ? Colors.white : Colors.white60,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _mixerPanel({required bool landscape}) {
    final effects = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('EFEITOS',
            style: TextStyle(
                fontSize: 11, letterSpacing: 2, color: Colors.white70)),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            _toggleChip(
              label: 'ECO',
              icon: Icons.graphic_eq,
              color: _blue,
              on: ecoOn,
              onTap: () => _toggleEffect(eco: !ecoOn),
            ),
            _toggleChip(
              label: 'REVERB',
              icon: Icons.waves,
              color: _purple,
              on: reverbOn,
              onTap: () => _toggleEffect(reverb: !reverbOn),
            ),
          ],
        ),
      ],
    );

    final eq = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Align(
          alignment: Alignment.centerLeft,
          child: Text('EQUALIZADOR',
              style: TextStyle(
                  fontSize: 11, letterSpacing: 2, color: Colors.white70)),
        ),
        _labeledSlider(
          label: 'GRAVE',
          color: _blue,
          value: bass,
          min: -1,
          max: 1,
          onChanged: (v) {
            setState(() => bass = v);
            _applyEqAll();
          },
        ),
        _labeledSlider(
          label: 'AGUDO',
          color: _pink,
          value: treble,
          min: -1,
          max: 1,
          onChanged: (v) {
            setState(() => treble = v);
            _applyEqAll();
          },
        ),
      ],
    );

    final cross = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text('CROSSFADER',
            style: TextStyle(
                fontSize: 11, letterSpacing: 2, color: Colors.white70)),
        Row(
          children: [
            const Text('DECK A',
                style: TextStyle(color: _blue, fontWeight: FontWeight.bold, fontSize: 12)),
            Expanded(
              child: SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  activeTrackColor: _purple,
                  inactiveTrackColor: _blue.withOpacity(0.5),
                  thumbColor: Colors.white,
                  overlayColor: _purple.withOpacity(0.25),
                  trackHeight: 5,
                  thumbShape:
                      const RoundSliderThumbShape(enabledThumbRadius: 13),
                ),
                child: Slider(
                  value: crossfade,
                  min: 0,
                  max: 1,
                  onChanged: (v) {
                    setState(() => crossfade = v);
                    _applyCrossfade();
                  },
                ),
              ),
            ),
            const Text('DECK B',
                style: TextStyle(color: _pink, fontWeight: FontWeight.bold, fontSize: 12)),
          ],
        ),
      ],
    );

    return Container(
      margin: const EdgeInsets.fromLTRB(6, 0, 6, 4),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      decoration: BoxDecoration(
        color: _card.withOpacity(0.92),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _purple.withOpacity(0.45)),
      ),
      child: landscape
          ? SingleChildScrollView(
              child: Column(
                children: [
                  effects,
                  const SizedBox(height: 10),
                  eq,
                  const SizedBox(height: 6),
                  cross,
                ],
              ),
            )
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: effects),
                    const SizedBox(width: 12),
                    Expanded(child: eq),
                  ],
                ),
                cross,
              ],
            ),
    );
  }
}

/// Logo WispDj: onda sonora azul/roxa, no estilo da referencia.
class _LogoMark extends StatelessWidget {
  const _LogoMark({required this.size});
  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _LogoPainter()),
    );
  }
}

class _LogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final heights = [0.35, 0.65, 1.0, 0.55, 0.85, 0.4];
    final barWidth = size.width / (heights.length * 1.7);
    for (var i = 0; i < heights.length; i++) {
      final t = i / (heights.length - 1);
      final color = Color.lerp(_blue, _pink, t)!;
      final h = size.height * heights[i];
      final x = i * barWidth * 1.7 + barWidth * 0.35;
      final rect = RRect.fromRectAndRadius(
        Rect.fromLTWH(x, (size.height - h) / 2, barWidth, h),
        Radius.circular(barWidth),
      );
      canvas.drawRRect(rect, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Disco de vinil que gira enquanto a musica toca.
class _VinylDisc extends StatefulWidget {
  const _VinylDisc({required this.deck, required this.color, required this.size});
  final DeckController deck;
  final Color color;
  final double size;

  @override
  State<_VinylDisc> createState() => _VinylDiscState();
}

class _VinylDiscState extends State<_VinylDisc>
    with SingleTickerProviderStateMixin {
  late final AnimationController _spin = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  );

  @override
  void initState() {
    super.initState();
    widget.deck.addListener(_sync);
    _sync();
  }

  @override
  void didUpdateWidget(covariant _VinylDisc oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.deck != widget.deck) {
      oldWidget.deck.removeListener(_sync);
      widget.deck.addListener(_sync);
    }
    _sync();
  }

  void _sync() {
    final ms = (1800 / widget.deck.speed).round().clamp(600, 4000);
    if (_spin.duration?.inMilliseconds != ms) {
      _spin.duration = Duration(milliseconds: ms);
    }
    if (widget.deck.playing && !_spin.isAnimating) {
      _spin.repeat();
    } else if (!widget.deck.playing && _spin.isAnimating) {
      _spin.stop();
    }
  }

  @override
  void dispose() {
    widget.deck.removeListener(_sync);
    _spin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = widget.size;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        children: [
          AnimatedBuilder(
            animation: _spin,
            builder: (context, child) => Transform.rotate(
              angle: _spin.value * 2 * math.pi,
              child: child,
            ),
            child: CustomPaint(
              size: Size(size, size),
              painter: _VinylPainter(color: widget.color),
            ),
          ),
          // Braco do toca-discos, parado no canto.
          Positioned(
            top: size * 0.02,
            right: size * 0.04,
            child: Transform.rotate(
              angle: 0.6,
              child: Container(
                width: 4,
                height: size * 0.34,
                decoration: BoxDecoration(
                  color: Colors.white70,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _VinylPainter extends CustomPainter {
  const _VinylPainter({required this.color});
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2;

    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..shader = RadialGradient(
          colors: [const Color(0xFF1A1D33), const Color(0xFF05060F)],
        ).createShader(Rect.fromCircle(center: center, radius: radius)),
    );
    // Sulcos do vinil.
    for (var i = 0; i < 7; i++) {
      final r = radius * (0.52 + i * 0.065);
      canvas.drawCircle(
        center,
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = Colors.white.withOpacity(0.07),
      );
    }
    // Borda neon.
    canvas.drawCircle(
      center,
      radius - 1.5,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..color = color,
    );
    // Rotulo central colorido.
    canvas.drawCircle(center, radius * 0.34, Paint()..color = color);
    canvas.drawCircle(
      center,
      radius * 0.34,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..color = Colors.white.withOpacity(0.65),
    );
    // Marca de rotacao no rotulo.
    canvas.drawCircle(
      center + Offset(radius * 0.2, -radius * 0.2),
      radius * 0.045,
      Paint()..color = Colors.white,
    );
    // Letra W no centro.
    final painter = TextPainter(
      text: TextSpan(
        text: 'W',
        style: TextStyle(
          color: Colors.white,
          fontSize: radius * 0.42,
          fontWeight: FontWeight.w900,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    painter.paint(
      canvas,
      center - Offset(painter.width / 2, painter.height / 2),
    );
    canvas.drawCircle(center, radius * 0.05, Paint()..color = _bg);
  }

  @override
  bool shouldRepaint(covariant _VinylPainter oldDelegate) =>
      oldDelegate.color != color;
}

/// Onda sonora decorativa com o progresso da musica.
class _Waveform extends StatelessWidget {
  const _Waveform({required this.deck, required this.color, required this.height});
  final DeckController deck;
  final Color color;
  final double height;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      width: double.infinity,
      child: CustomPaint(
        painter: _WaveformPainter(
          color: color,
          progress: deck.progress,
          seed: (deck.title ?? deck.label).hashCode,
        ),
      ),
    );
  }
}

class _WaveformPainter extends CustomPainter {
  const _WaveformPainter({
    required this.color,
    required this.progress,
    required this.seed,
  });
  final Color color;
  final double progress;
  final int seed;

  @override
  void paint(Canvas canvas, Size size) {
    final random = math.Random(seed);
    const bars = 42;
    final barWidth = size.width / (bars * 1.6);
    for (var i = 0; i < bars; i++) {
      final wave = 0.35 +
          0.65 *
              (0.5 +
                  0.5 * math.sin(i * 0.55 + seed % 7) * random.nextDouble());
      final h = size.height * wave.clamp(0.12, 1.0);
      final x = i * barWidth * 1.6 + barWidth * 0.3;
      final played = i / bars <= progress;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, (size.height - h) / 2, barWidth, h),
          Radius.circular(barWidth),
        ),
        Paint()..color = played ? color : color.withOpacity(0.25),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _WaveformPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.seed != seed ||
      oldDelegate.color != color;
}

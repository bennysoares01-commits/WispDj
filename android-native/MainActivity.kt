package com.benny.wispdj

import android.media.audiofx.EnvironmentalReverb
import android.media.audiofx.PresetReverb
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Efeitos nativos do WispDj (eco e reverb) ligados na sessao de
 * audio de cada deck, usando AudioEffect do Android.
 */
class MainActivity : FlutterActivity() {
    private val activeEffects = mutableMapOf<Int, MutableList<Any>>()

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "wispdj/effects"
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "setEffect" -> {
                    val session = call.argument<Int>("session") ?: 0
                    val eco = call.argument<Boolean>("eco") ?: false
                    val reverb = call.argument<Boolean>("reverb") ?: false
                    try {
                        applyEffects(session, eco, reverb)
                        result.success(true)
                    } catch (e: Exception) {
                        // Aparelho sem suporte ao efeito: nao quebra o app.
                        result.success(false)
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun applyEffects(session: Int, eco: Boolean, reverb: Boolean) {
        // Solta os efeitos antigos dessa sessao antes de ligar novos.
        activeEffects.remove(session)?.forEach { effect ->
            when (effect) {
                is EnvironmentalReverb -> effect.release()
                is PresetReverb -> effect.release()
            }
        }
        if (session == 0 || (!eco && !reverb)) return

        val created = mutableListOf<Any>()
        if (eco) {
            // Eco: sala pequena com reflexoes marcadas.
            val effect = EnvironmentalReverb(0, session)
            effect.enabled = true
            effect.roomLevel = (-200).toShort()
            effect.decayTime = 900
            effect.reflectionsLevel = 200.toShort()
            effect.reverbLevel = 350.toShort()
            created.add(effect)
        }
        if (reverb) {
            // Reverb: salao grande.
            val effect = PresetReverb(0, session)
            effect.preset = PresetReverb.PRESET_LARGEHALL
            effect.enabled = true
            created.add(effect)
        }
        if (created.isNotEmpty()) {
            activeEffects[session] = created
        }
    }
}

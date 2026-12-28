import 'dart:async';

import 'package:just_audio/just_audio.dart';

/// Equalizador dentro do app, usando o motor de áudio do Android
/// (AndroidEqualizer do just_audio). O usuário nunca sai do app:
/// a tela é nossa, o motor é do sistema.
///
/// Expõe 5 faixas amigáveis (graves..agudos) mapeadas para as bandas
/// reais do aparelho. Em aparelho sem equalizador, vira no-op silencioso.
class EqualizerService {
  EqualizerService() : equalizer = AndroidEqualizer();

  final AndroidEqualizer equalizer;
  AndroidEqualizerParameters? _parameters;

  /// Pipeline para plugar no AudioPlayer principal.
  AudioPipeline get pipeline =>
      AudioPipeline(androidAudioEffects: [equalizer]);

  Future<void> init(List<double> gainsDb) async {
    try {
      await equalizer.setEnabled(true);
      // Timeout: em alguns aparelhos os parâmetros só chegam depois que
      // uma música carrega; sem timeout o app travaria na abertura.
      _parameters = await equalizer.parameters.timeout(
        const Duration(seconds: 3),
      );
      await applyGains(gainsDb);
    } catch (_) {
      // Sem equalizador no aparelho: segue sem, sem quebrar a rádio.
      _parameters = null;
    }
  }

  /// Aplica os ganhos das 5 faixas (dB) nas bandas do aparelho.
  Future<void> applyGains(List<double> gainsDb) async {
    if (gainsDb.isEmpty) return;
    // Se na abertura os parâmetros ainda não tinham chegado (timeout),
    // tenta de novo agora — provavelmente já há música carregada.
    if (_parameters == null) {
      try {
        _parameters = await equalizer.parameters.timeout(
          const Duration(seconds: 1),
        );
      } catch (_) {
        return;
      }
    }
    final params = _parameters;
    if (params == null) return;
    final bands = params.bands;
    for (var i = 0; i < bands.length; i++) {
      // Mapeia a banda do aparelho para a faixa amigável mais próxima.
      final slot = bands.length == 1
          ? 0
          : (i * (gainsDb.length - 1) / (bands.length - 1)).round();
      final gain = gainsDb[slot].clamp(
        params.minDecibels,
        params.maxDecibels,
      );
      try {
        await bands[i].setGain(gain.toDouble());
      } catch (_) {
        // Banda individual recusou: ignora e continua.
      }
    }
  }
}

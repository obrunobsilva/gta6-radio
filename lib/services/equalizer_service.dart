import 'dart:async';

import 'package:just_audio/just_audio.dart';

/// Equalizador no app via AndroidEqualizer: 5 faixas mapeadas para
/// as bandas do aparelho; sem suporte, no-op silencioso.
///
/// Os ganhos desejados são aplicados uma única vez: reaplicar os
/// mesmos valores é no-op. Antes, qualquer mudança nas
/// Configurações (ex.: ligar/desligar o chiado) reaplicava o EQ e,
/// se na abertura os parâmetros ainda não tinham chegado, o reforço
/// entrava de repente e o volume "aumentava" sem o usuário mexer
/// no som. Agora, se os parâmetros atrasarem, a aplicação é
/// tentada de novo em segundo plano até pegar — na abertura, não
/// no meio do uso.
class EqualizerService {
  EqualizerService() : equalizer = AndroidEqualizer();

  final AndroidEqualizer equalizer;
  AndroidEqualizerParameters? _parameters;
  List<double>? _desiredGainsDb;
  List<double>? _appliedGainsDb;
  bool _retrying = false;

  AudioPipeline get pipeline =>
      AudioPipeline(androidAudioEffects: [equalizer]);

  Future<void> init(List<double> gainsDb) async {
    _desiredGainsDb = List<double>.of(gainsDb);
    try {
      await equalizer.setEnabled(true);
    } catch (_) {
      return;
    }
    if (!await _tryApply()) _scheduleRetry();
  }

  Future<void> applyGains(List<double> gainsDb) async {
    if (_sameGains(gainsDb, _desiredGainsDb) &&
        _sameGains(gainsDb, _appliedGainsDb)) {
      return;
    }
    _desiredGainsDb = List<double>.of(gainsDb);
    if (!await _tryApply()) _scheduleRetry();
  }

  bool _sameGains(List<double> a, List<double>? b) {
    if (b == null || a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  /// Aplica os ganhos desejados; false se os parâmetros do efeito
  /// ainda não chegaram (em alguns aparelhos só vêm depois que uma
  /// música carrega).
  Future<bool> _tryApply() async {
    final gainsDb = _desiredGainsDb;
    if (gainsDb == null || gainsDb.isEmpty) return true;
    if (_sameGains(gainsDb, _appliedGainsDb)) return true;
    if (_parameters == null) {
      try {
        _parameters = await equalizer.parameters.timeout(
          const Duration(seconds: 1),
        );
      } catch (_) {
        return false;
      }
    }
    final params = _parameters;
    if (params == null) return false;
    final bands = params.bands;
    for (var i = 0; i < bands.length; i++) {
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
        return false;
      }
    }
    _appliedGainsDb = List<double>.of(gainsDb);
    return true;
  }

  void _scheduleRetry() {
    if (_retrying) return;
    _retrying = true;
    unawaited(() async {
      for (final delay in const [2, 4, 8, 15, 30]) {
        await Future<void>.delayed(Duration(seconds: delay));
        if (await _tryApply()) break;
      }
      _retrying = false;
    }());
  }
}

import 'dart:async';

import 'package:just_audio/just_audio.dart';

import '../domain/models/app_settings.dart';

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
  EqualizerService()
      : equalizer = AndroidEqualizer(),
        loudnessEnhancer = AndroidLoudnessEnhancer();

  final AndroidEqualizer equalizer;

  /// Ganho extra de volume (switch nas Configurações).
  final AndroidLoudnessEnhancer loudnessEnhancer;
  AndroidEqualizerParameters? _parameters;
  List<double>? _desiredGainsDb;
  List<double>? _appliedGainsDb;
  bool _enabled = false;
  bool _retrying = false;

  /// Aplicações são serializadas e só a mais recente vale.
  /// Antes, cada tick do slider disparava um applyGains sem
  /// esperar o anterior: os loops de setGain se intercalavam
  /// e uma aplicação antiga podia terminar depois da nova,
  /// deixando o som se reajustando sozinho ao voltar de tela.
  int _applyGeneration = 0;
  Future<void> _applyChain = Future<void>.value();

  // Equalizador antes do ganho: o LoudnessEnhancer por
  // último comprime o que passaria do teto, então reforço
  // de banda não vira clipagem na saída.
  AudioPipeline get pipeline => AudioPipeline(
        androidAudioEffects: [equalizer, loudnessEnhancer],
      );

  bool? _desiredVolumeGain;
  bool? _appliedVolumeGain;

  /// Primeira aplicação, antes do play da primeira faixa.
  /// Sem retry em segundo plano: se os parâmetros ainda não
  /// pegaram, tentar de novo aos 2/4/8/15/30 s caía no meio
  /// da primeira música, pipocando até normalizar. Falhou,
  /// quem tenta de novo é a próxima sintonia, antes do play
  /// dela — igual à troca de estação, que toca limpa.
  /// True só se EQ e ganho aplicaram de verdade.
  Future<bool> init(
    List<double> gainsDb, {
    bool volumeGainEnabled = true,
  }) async {
    _desiredGainsDb = List<double>.of(gainsDb);
    final gainsOk = await _enqueueApply(retry: false);
    final gainOk = await applyVolumeGain(
      volumeGainEnabled,
      retry: false,
    );
    return gainsOk && gainOk;
  }

  /// Liga/desliga o ganho extra. Ligado é sempre o teto
  /// seguro ([kVolumeGainDb]); desligado volta ao volume
  /// padrão. Sem suporte no aparelho, no-op silencioso,
  /// com novas tentativas se o efeito ainda não pegou
  /// (mesma situação dos parâmetros do equalizador).
  Future<bool> applyVolumeGain(
    bool enabled, {
    bool retry = true,
  }) async {
    if (_desiredVolumeGain == enabled &&
        _appliedVolumeGain == enabled) {
      return true;
    }
    _desiredVolumeGain = enabled;
    if (await _tryApplyVolumeGain(enabled)) return true;
    if (!retry) return false;
    unawaited(() async {
      for (final delay in const [2, 4, 8, 15, 30]) {
        await Future<void>.delayed(Duration(seconds: delay));
        // Switch mexeu de novo: a tentativa antiga não
        // pode desfazer o ajuste mais novo.
        if (_desiredVolumeGain != enabled) return;
        if (await _tryApplyVolumeGain(enabled)) return;
      }
    }());
    return false;
  }

  Future<bool> _tryApplyVolumeGain(bool enabled) async {
    try {
      await loudnessEnhancer
          .setTargetGain(enabled ? kVolumeGainDb : 0)
          .timeout(const Duration(seconds: 1));
      await loudnessEnhancer
          .setEnabled(enabled)
          .timeout(const Duration(seconds: 1));
    } catch (_) {
      return false;
    }
    if (_desiredVolumeGain == enabled) {
      _appliedVolumeGain = enabled;
    }
    return true;
  }

  Future<void> applyGains(List<double> gainsDb) async {
    if (_sameGains(gainsDb, _desiredGainsDb) &&
        _sameGains(gainsDb, _appliedGainsDb)) {
      return;
    }
    _desiredGainsDb = List<double>.of(gainsDb);
    await _enqueueApply();
  }

  /// Enfileira a aplicação dos ganhos desejados. Aplicação
  /// substituída por outra mais nova nem começa (ou para no
  /// meio): o que fica no aparelho é sempre o último ajuste.
  Future<bool> _enqueueApply({bool retry = true}) {
    final generation = ++_applyGeneration;
    var applied = false;
    _applyChain = _applyChain.then((_) async {
      if (generation != _applyGeneration) return;
      applied = await _tryApply(generation);
      if (!applied && retry) _scheduleRetry(generation);
    });
    return _applyChain.then((_) => applied);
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
  Future<bool> _tryApply(int generation) async {
    if (generation != _applyGeneration) return true;
    final gainsDb = _desiredGainsDb;
    if (gainsDb == null || gainsDb.isEmpty) return true;
    if (_sameGains(gainsDb, _appliedGainsDb)) return true;
    if (!_enabled) {
      try {
        // Com timeout, igual ao resto: efeito que não responde
        // na abertura não pode travar a inicialização do app
        // (chiado e primeira sintonia vêm depois dela).
        await equalizer
            .setEnabled(true)
            .timeout(const Duration(seconds: 1));
        _enabled = true;
      } catch (_) {
        return false;
      }
    }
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
    // Compensação de headroom antes de aplicar: curva com
    // reforço acima do teto (Personalizado no talo) desce
    // inteira pelo excesso, mantendo o desenho. Sem isso, o
    // pico passava da folga das músicas e o limitador do
    // aparelho comprimia o corpo, soando mais baixo/abafado.
    final stagedGainsDb = eqGainsWithHeadroom(gainsDb);
    double targetGain(int i) {
      final slot = bands.length == 1
          ? 0
          : (i * (stagedGainsDb.length - 1) / (bands.length - 1))
              .round();
      return stagedGainsDb[slot]
          .clamp(params.minDecibels, params.maxDecibels)
          .toDouble();
    }

    // Todas as bandas de uma vez, sem esperar uma a uma.
    // Aplicar em sequência (reforços antes dos cortes)
    // criava uma curva intermediária só de reforços no meio
    // da troca de preset: esse excesso momentâneo empurrava
    // o som para o limitador/headroom do aparelho, que
    // segurava o corpo da música e fazia o volume bombear
    // ao trocar de preset no celular. Disparando juntas, o
    // estado intermediário praticamente não existe e o que
    // entra é a curva final inteira.
    if (generation != _applyGeneration) return true;
    try {
      await Future.wait([
        for (var i = 0; i < bands.length; i++)
          bands[i].setGain(targetGain(i)),
      ]);
    } catch (_) {
      return false;
    }
    if (generation == _applyGeneration) {
      _appliedGainsDb = List<double>.of(gainsDb);
    }
    return true;
  }

  void _scheduleRetry(int generation) {
    if (_retrying) return;
    _retrying = true;
    unawaited(() async {
      for (final delay in const [2, 4, 8, 15, 30]) {
        await Future<void>.delayed(Duration(seconds: delay));
        // Ajuste mais novo já entrou na fila: ele se aplica
        // sozinho, a tentativa antiga não mexe mais no som.
        if (generation != _applyGeneration) break;
        if (await _tryApply(generation)) break;
      }
      _retrying = false;
    }());
  }
}

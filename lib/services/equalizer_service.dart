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

  /// Geração que o retry em curso deve reaplicar. Ajuste novo
  /// durante a espera só troca este alvo: antes, o retry novo
  /// era descartado porque já havia um dormindo, e o antigo
  /// acordava, via geração trocada e desistia — ninguém
  /// reaplicava o ajuste atual.
  int? _retryGeneration;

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

  /// Ganho serializado igual aos ganhos do EQ: toggle rápido
  /// não pode ter aplicação antiga pousando depois da nova.
  int _volumeGainGeneration = 0;
  Future<void> _volumeGainChain = Future<void>.value();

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
    final generation = ++_volumeGainGeneration;
    if (await _enqueueVolumeGain(enabled, generation)) {
      return true;
    }
    if (!retry) return false;
    unawaited(() async {
      for (final delay in const [2, 4, 8, 15, 30]) {
        await Future<void>.delayed(Duration(seconds: delay));
        // Switch mexeu de novo: a tentativa antiga não
        // pode desfazer o ajuste mais novo.
        if (generation != _volumeGainGeneration ||
            _desiredVolumeGain != enabled) {
          return;
        }
        if (await _enqueueVolumeGain(enabled, generation)) {
          return;
        }
      }
    }());
    return false;
  }

  /// Enfileira a aplicação do ganho: uma de cada vez, e só a
  /// geração mais recente encosta no efeito.
  Future<bool> _enqueueVolumeGain(bool enabled, int generation) {
    var applied = false;
    _volumeGainChain = _volumeGainChain.then((_) async {
      if (generation != _volumeGainGeneration) return;
      applied = await _tryApplyVolumeGain(enabled, generation);
    });
    return _volumeGainChain.then((_) => applied);
  }

  Future<bool> _tryApplyVolumeGain(
    bool enabled,
    int generation,
  ) async {
    try {
      await loudnessEnhancer
          .setTargetGain(enabled ? kVolumeGainDb : 0)
          .timeout(const Duration(seconds: 1));
      if (generation != _volumeGainGeneration) return false;
      await loudnessEnhancer
          .setEnabled(enabled)
          .timeout(const Duration(seconds: 1));
    } catch (_) {
      return false;
    }
    if (generation != _volumeGainGeneration ||
        _desiredVolumeGain != enabled) {
      return false;
    }
    _appliedVolumeGain = enabled;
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
    // Curva zerada (Padrão) desliga o efeito em vez de deixar
    // o equalizador inserido na sessão com todas as bandas em
    // 0: efeito inserido pode custar headroom/atenuação no
    // aparelho mesmo sem reforço nenhum, e aí o volume
    // "natural" com o ganho desligado saía abaixo do real —
    // o ligado parecia render muito mais que os +1,5 dB dele.
    // Desligado, Padrão é bypass de verdade.
    final stagedGainsDb = eqGainsWithHeadroom(gainsDb);
    if (stagedGainsDb.every((gain) => gain == 0)) {
      if (_enabled) {
        try {
          await equalizer
              .setEnabled(false)
              .timeout(const Duration(seconds: 1));
          _enabled = false;
        } catch (_) {
          return false;
        }
      }
      if (generation == _applyGeneration) {
        _appliedGainsDb = List<double>.of(gainsDb);
      }
      return true;
    }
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
    // stagedGainsDb já vem com a compensação de headroom:
    // curva com reforço acima do teto (Personalizado no talo)
    // desce inteira pelo excesso, mantendo o desenho. Sem
    // isso, o pico passava da folga das músicas e o limitador
    // do aparelho comprimia o corpo, soando mais baixo.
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
      ]).timeout(const Duration(seconds: 1));
    } catch (_) {
      return false;
    }
    if (generation == _applyGeneration) {
      _appliedGainsDb = List<double>.of(gainsDb);
    }
    return true;
  }

  void _scheduleRetry(int generation) {
    // Já há retry dormindo: só troca o alvo dele para a
    // geração atual, em vez de descartar este pedido.
    _retryGeneration = generation;
    if (_retrying) return;
    _retrying = true;
    unawaited(() async {
      const delays = [2, 4, 8, 15, 30];
      var attempt = 0;
      int? lastTarget;
      while (attempt < delays.length) {
        await Future<void>.delayed(
          Duration(seconds: delays[attempt]),
        );
        final target = _retryGeneration;
        if (target == null) break;
        lastTarget = target;
        if (target != _applyGeneration) {
          // Aplicação mais nova assumiu sem pedir retry (ex.:
          // init da primeira faixa): ela decide sozinha, sem
          // retry em segundo plano no meio da música. Se ela
          // pedir retry ao falhar, agenda um novo.
          _retryGeneration = null;
          break;
        }
        if (await _tryApply(target)) {
          if (_retryGeneration == target) {
            _retryGeneration = null;
          }
          break;
        }
        // Pedido novo chegou durante a tentativa: recomeça a
        // contagem para ele, sem ficar órfão.
        if (_retryGeneration != target) {
          attempt = 0;
          continue;
        }
        attempt++;
      }
      _retrying = false;
      // Pedido que chegou bem no encerramento rearma o retry;
      // alvo que esgotou as tentativas não recomeça sozinho.
      final pending = _retryGeneration;
      if (pending != null && pending != lastTarget) {
        _scheduleRetry(pending);
      } else if (pending != null) {
        _retryGeneration = null;
      }
    }());
  }
}

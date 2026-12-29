import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:just_audio/just_audio.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'tuning_noise_data.dart';

/// Chiado de sintonia contínuo (10 s, em base64). Player próprio
/// sem ativar a sessão de áudio, para não abaixar a música.
/// Pré-carregado e em loop sem emenda: durante o arrasto da fileira
/// ele toca contínuo, sem repetição perceptível, e resolve com um
/// fade rápido quando a música entra.
///
/// handleInterruptions desligado é essencial: quem manda na
/// sessão/foco é o player da música. Ao pausar a música no
/// início do arrasto, ele desativa a sessão e isso gera um
/// evento de interrupção; com o tratamento ligado (padrão do
/// just_audio), o player do chiado se pausava sozinho nesse
/// evento e o chiado simplesmente não soava, mesmo tocando.
class TuningNoise {
  TuningNoise() {
    _player = AudioPlayer(
      handleAudioSessionActivation: false,
      handleInterruptions: false,
    );
  }

  late final AudioPlayer _player;
  String? _path;
  bool _looping = false;
  int _session = 0;
  Future<void>? _initializing;

  bool get available => _path != null;
  bool get looping => _looping;

  /// Idempotente e repetível: se falhar na abertura (arquivo
  /// temporário, player ocupado), o próximo arrasto tenta de
  /// novo em vez de o chiado ficar morto até reabrir o app.
  Future<void> init() async {
    if (_path != null) return;
    await (_initializing ??= _init().whenComplete(() {
      _initializing = null;
    }));
  }

  Future<void> _init() async {
    try {
      final dir = await getTemporaryDirectory();
      // v7: chiado 5 dB mais alto; não reaproveitar cache anterior.
      final file = File(p.join(dir.path, 'chiado_sintonia_v7.wav'));
      await file.writeAsBytes(
        base64Decode(kTuningNoiseWavBase64),
        flush: true,
      );
      await _player.setFilePath(file.path);
      await _player.setLoopMode(LoopMode.one);
      _path = file.path;
    } catch (_) {
      // Chiado é enfeite: sem ele a rádio troca do mesmo jeito.
      _path = null;
    }
  }

  /// Começa o chiado contínuo na hora (idempotente: arrasto +
  /// sintonia chamando junto não reinicia nem duplica). Sem seek
  /// antes do play(): seek aguardado atrasava o chiado e ele só
  /// entrava com a estação já sendo selecionada. Retoma de onde
  /// pausou — ponto já arbitrário, arrastos não soam iguais.
  Future<void> startLoop() async {
    if (_looping) return;
    _looping = true;
    final session = ++_session;
    if (_path == null) {
      // Inicialização falhou na abertura: tenta de novo agora,
      // ainda durante o arrasto, em vez de ficar sem chiado.
      await init();
      // Resolve/stop no meio-tempo assumiu: não começar atrasado.
      if (session != _session || !_looping) return;
      if (_path == null) {
        _looping = false;
        return;
      }
    }
    try {
      // Fonte perdida (player resetado por erro/interrupção do
      // sistema): recarrega antes de tocar, senão play() é mudo.
      if (_player.audioSource == null) {
        await _player.setFilePath(_path!);
        await _player.setLoopMode(LoopMode.one);
        if (session != _session || !_looping) return;
      }
    } catch (_) {
      _looping = false;
      return;
    }
    // Não aguardar play(): o Future só completa ao pausar/terminar.
    unawaited(_player.play());
    // Resolução interrompida pode ter deixado o volume no meio:
    // subir em rampa curta, salto direto pra 1 era clique.
    if (_player.volume < 0.99) unawaited(_rampToFull(session));
  }

  Future<void> _rampToFull(int session) async {
    final from = _player.volume;
    const steps = 6;
    for (var i = 1; i <= steps; i++) {
      if (session != _session || !_looping) return;
      await _player.setVolume(from + (1 - from) * i / steps);
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
  }

  /// Resolução do chiado: fade de ~60 ms até sumir, em degraus
  /// finos (degrau grosso virava zipper por cima do começo da
  /// música). Quem chama dispara a música junto, então ela
  /// entra por cima do rabo do chiado, sem buraco nem espera.
  Future<void> resolve() async {
    if (!_looping) return;
    _looping = false;
    final session = ++_session;
    try {
      final from = _player.volume;
      const steps = 15;
      for (var i = 1; i <= steps; i++) {
        // Um arrasto novo nesse meio-tempo assume o chiado: não matar.
        if (session != _session || _looping) return;
        await _player.setVolume(from * (1 - i / steps));
        await Future<void>.delayed(const Duration(milliseconds: 4));
      }
      if (session != _session || _looping) return;
      await _player.pause();
      await _player.setVolume(1);
    } catch (_) {}
  }

  /// Para já (erro, estação sem músicas, cancelamento).
  Future<void> stop() async {
    _looping = false;
    _session++;
    try {
      await _player.pause();
      await _player.setVolume(1);
    } catch (_) {}
  }

  Future<void> dispose() => _player.dispose();
}

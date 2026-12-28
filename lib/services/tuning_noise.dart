import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:just_audio/just_audio.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'tuning_noise_data.dart';

/// Chiado de sintonia (efeito único aprovado, em base64). Player
/// próprio sem ativar a sessão de áudio, para não abaixar a música.
/// Pré-carregado e em loop: durante o arrasto da fileira ele toca
/// contínuo, sem recarregar o arquivo a cada ciclo.
class TuningNoise {
  final AudioPlayer _player =
      AudioPlayer(handleAudioSessionActivation: false);
  String? _path;
  bool _looping = false;
  int _session = 0;

  bool get available => _path != null;
  bool get looping => _looping;

  Future<void> init() async {
    try {
      final dir = await getTemporaryDirectory();
      // v5: não reaproveitar cache das versões anteriores do chiado.
      final file = File(p.join(dir.path, 'chiado_sintonia_v5.wav'));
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

  /// Começa o chiado em loop (idempotente: arrasto + sintonia
  /// chamando junto não reinicia nem duplica).
  Future<void> startLoop() async {
    if (_path == null || _looping) return;
    _looping = true;
    final session = ++_session;
    try {
      await _player.seek(Duration.zero);
      if (!_looping || session != _session) return;
      // Não aguardar play(): o Future só completa ao pausar/terminar.
      unawaited(_player.play());
    } catch (_) {
      if (session == _session) _looping = false;
    }
  }

  /// Completa no ponto de resolução do ciclo atual (40 ms antes do
  /// fim): é aí que a música nova entra, por cima do rabo do
  /// chiado, sem buraco de silêncio.
  Future<void> waitResolution() async {
    if (!_looping) return;
    const overlap = Duration(milliseconds: 40);
    final target = kTuningNoiseDuration - overlap;
    var position = _player.position;
    if (position > kTuningNoiseDuration) {
      position = Duration(
        microseconds:
            position.inMicroseconds % kTuningNoiseDuration.inMicroseconds,
      );
    }
    final wait = position <= target
        ? target - position
        : kTuningNoiseDuration - position + target;
    if (wait > Duration.zero) await Future<void>.delayed(wait);
  }

  /// Para o chiado depois do overlap com a música que entrou.
  void stopAfterOverlap() {
    if (!_looping) return;
    _looping = false;
    final session = _session;
    unawaited(() async {
      await Future<void>.delayed(const Duration(milliseconds: 40));
      // Um arrasto novo nesse meio-tempo assume o chiado: não matar.
      if (session != _session || _looping) return;
      try {
        await _player.pause();
        await _player.seek(Duration.zero);
      } catch (_) {}
    }());
  }

  /// Para já (erro, estação sem músicas, cancelamento).
  Future<void> stop() async {
    _looping = false;
    _session++;
    try {
      await _player.pause();
      await _player.seek(Duration.zero);
    } catch (_) {}
  }

  Future<void> dispose() => _player.dispose();
}

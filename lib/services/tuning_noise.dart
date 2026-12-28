import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:just_audio/just_audio.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'tuning_noise_data.dart';

/// Chiado de sintonia contínuo (10 s, em base64). Player próprio
/// sem ativar a sessão de áudio, para não abaixar a música.
/// Pré-carregado e em loop sem emenda: durante o arrasto da fileira
/// ele toca contínuo, sem repetição perceptível, e resolve com um
/// fade rápido quando a música entra.
class TuningNoise {
  final AudioPlayer _player =
      AudioPlayer(handleAudioSessionActivation: false);
  final Random _random = Random();
  String? _path;
  bool _looping = false;
  int _session = 0;

  bool get available => _path != null;
  bool get looping => _looping;

  Future<void> init() async {
    try {
      final dir = await getTemporaryDirectory();
      // v6: não reaproveitar cache das versões anteriores do chiado.
      final file = File(p.join(dir.path, 'chiado_sintonia_v6.wav'));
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

  /// Começa o chiado contínuo (idempotente: arrasto + sintonia
  /// chamando junto não reinicia nem duplica). Ponto de partida
  /// aleatório, para arrastos seguidos não soarem iguais.
  Future<void> startLoop() async {
    if (_path == null || _looping) return;
    _looping = true;
    final session = ++_session;
    try {
      final startMs = _random.nextInt(
        kTuningNoiseDuration.inMilliseconds - 1000,
      );
      await _player.setVolume(1);
      await _player.seek(Duration(milliseconds: startMs));
      if (!_looping || session != _session) return;
      // Não aguardar play(): o Future só completa ao pausar/terminar.
      unawaited(_player.play());
    } catch (_) {
      if (session == _session) _looping = false;
    }
  }

  /// Resolução do chiado: fade de ~45 ms até sumir. Quem chama
  /// dispara a música junto, então ela entra por cima do rabo do
  /// chiado, sem buraco de silêncio nem espera de ciclo.
  Future<void> resolve() async {
    if (!_looping) return;
    _looping = false;
    final session = ++_session;
    try {
      const steps = 9;
      for (var i = 1; i <= steps; i++) {
        // Um arrasto novo nesse meio-tempo assume o chiado: não matar.
        if (session != _session || _looping) return;
        await _player.setVolume(1 - i / steps);
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      if (session != _session || _looping) return;
      await _player.pause();
      await _player.seek(Duration.zero);
      await _player.setVolume(1);
    } catch (_) {}
  }

  /// Para já (erro, estação sem músicas, cancelamento).
  Future<void> stop() async {
    _looping = false;
    _session++;
    try {
      await _player.pause();
      await _player.seek(Duration.zero);
      await _player.setVolume(1);
    } catch (_) {}
  }

  Future<void> dispose() => _player.dispose();
}

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:just_audio/just_audio.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'tuning_noise_data.dart';

/// Chiado curto de sintonia ao trocar de estação (efeito único
/// aprovado, em base64). Player próprio sem ativar a sessão de
/// áudio, para não abaixar a música.
class TuningNoise {
  final AudioPlayer _player =
      AudioPlayer(handleAudioSessionActivation: false);
  String? _path;

  bool get available => _path != null;

  Future<void> init() async {
    try {
      final dir = await getTemporaryDirectory();
      // v5: não reaproveitar cache das versões anteriores do chiado.
      final file = File(p.join(dir.path, 'chiado_sintonia_v5.wav'));
      await file.writeAsBytes(base64Decode(kTuningNoiseWavBase64),
          flush: true);
      _path = file.path;
    } catch (_) {
      // Chiado é enfeite: sem ele a rádio troca do mesmo jeito.
      _path = null;
    }
  }

  /// Toca um ciclo e completa no ponto em que a música deve entrar:
  /// junto com a resolução do chiado, sem buraco de silêncio.
  Future<void> playCycle() async {
    final path = _path;
    if (path == null) return;
    try {
      await _player.setFilePath(path);
      // Não aguardar play(): o Future só completa ao pausar/terminar.
      unawaited(_player.play());
      await Future<void>.delayed(
        kTuningNoiseDuration - const Duration(milliseconds: 40),
      );
    } catch (_) {
      // Falha no chiado nunca trava a troca de estação.
    }
  }

  Future<void> dispose() => _player.dispose();
}

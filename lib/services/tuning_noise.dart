import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:just_audio/just_audio.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'tuning_noise_data.dart';

/// Chiado curto de sintonia ao trocar de estação.
///
/// Variantes pré-geradas (tools/gerar-chiado.py) decodificadas uma vez
/// para o cache: zero síntese na troca, sem pesar no menu. Player
/// próprio sem ativar a sessão de áudio, para não abaixar a música.
class TuningNoise {
  final AudioPlayer _player =
      AudioPlayer(handleAudioSessionActivation: false);
  final Random _random = Random();
  List<String> _paths = const [];
  int _last = -1;

  Future<void> init() async {
    try {
      final dir = await getTemporaryDirectory();
      _paths = [
        for (var i = 0; i < kTuningNoiseWavBase64.length; i++)
          await _writeVariant(dir.path, i),
      ];
    } catch (_) {
      // Chiado é enfeite: sem ele a rádio troca do mesmo jeito.
      _paths = const [];
    }
  }

  Future<String> _writeVariant(String dir, int index) async {
    // v4: não reaproveitar cache das versões anteriores do chiado.
    final file = File(p.join(dir, 'chiado_sintonia_v4_$index.wav'));
    await file.writeAsBytes(base64Decode(kTuningNoiseWavBase64[index]),
        flush: true);
    return file.path;
  }

  void play() {
    if (_paths.isEmpty) return;
    var index = _random.nextInt(_paths.length);
    if (_paths.length > 1 && index == _last) {
      index = (index + 1) % _paths.length;
    }
    _last = index;
    _playPath(_paths[index]);
  }

  Future<void> _playPath(String path) async {
    try {
      await _player.setFilePath(path);
      await _player.play();
    } catch (_) {
      // Idem: falha no chiado nunca trava a troca de estação.
    }
  }

  Future<void> dispose() => _player.dispose();
}

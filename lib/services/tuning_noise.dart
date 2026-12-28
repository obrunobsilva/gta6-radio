import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:just_audio/just_audio.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'tuning_noise_data.dart';

/// Chiado de sintonia pré-gerado (tools/gerar-chiado.py): 3 variantes
/// decodificadas uma vez para o cache e tocadas na troca de estação.
/// Nada é sintetizado ao vivo — era isso que pesava no menu.
class TuningNoise {
  // Sem ativar sessão de áudio: não rouba foco nem abaixa a música.
  final AudioPlayer _player =
      AudioPlayer(handleAudioSessionActivation: false);
  final Random _random = Random();
  List<String> _paths = const [];
  int _lastVariant = -1;

  Future<void> init() async {
    try {
      final dir = await getTemporaryDirectory();
      final paths = <String>[];
      for (var i = 0; i < kTuningNoiseWavBase64.length; i++) {
        final bytes = base64Decode(kTuningNoiseWavBase64[i]);
        // v2: caráter refeito a partir do áudio de referência; nome novo
        // para não reaproveitar o chiado antigo em cache.
        final file = File(p.join(dir.path, 'chiado_sintonia_v2_$i.wav'));
        if (!await file.exists() || await file.length() != bytes.length) {
          await file.writeAsBytes(bytes, flush: true);
        }
        paths.add(file.path);
      }
      _paths = paths;
    } catch (_) {
      _paths = const []; // Sem chiado o app segue normal.
    }
  }

  /// Toca uma variante sorteada (sem repetir a anterior).
  void play() {
    if (_paths.isEmpty) return;
    var variant = _random.nextInt(_paths.length);
    if (variant == _lastVariant) {
      variant = (variant + 1) % _paths.length;
    }
    _lastVariant = variant;
    unawaited(_play(_paths[variant]));
  }

  Future<void> _play(String path) async {
    try {
      await _player.setFilePath(path);
      unawaited(_player.play());
    } catch (_) {
      // Chiado é enfeite: falha aqui nunca trava a sintonia.
    }
  }

  Future<void> dispose() => _player.dispose();
}

import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:just_audio/just_audio.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Chiado curto de sintonia ao trocar de estação (opcional, settings).
///
/// O som é sintetizado em código (ruído branco com envelope) e gravado
/// uma única vez no cache — nenhum arquivo de áudio vai no APK.
class TuningNoise {
  final AudioPlayer _player = AudioPlayer();
  String? _filePath;

  Future<void> play() async {
    try {
      _filePath ??= await _generate();
      await _player.setFilePath(_filePath!);
      await _player.setVolume(0.35);
      unawaited(_player.play());
    } catch (_) {
      // Chiado é enfeite: se falhar, a rádio troca do mesmo jeito.
    }
  }

  Future<String> _generate() async {
    const sampleRate = 22050;
    const seconds = 0.45;
    final frames = (sampleRate * seconds).round();
    final rng = Random();
    final samples = Int16List(frames);
    for (var i = 0; i < frames; i++) {
      final t = i / frames;
      final envelope = sin(pi * t); // entra e sai suave
      samples[i] = ((rng.nextDouble() * 2 - 1) * envelope * 9000).round();
    }
    final bytes = _wavBytes(samples, sampleRate);
    final dir = await getTemporaryDirectory();
    final file = File(p.join(dir.path, 'chiado_sintonia.wav'));
    await file.writeAsBytes(bytes, flush: true);
    return file.path;
  }

  Uint8List _wavBytes(Int16List samples, int sampleRate) {
    final dataSize = samples.length * 2;
    final buffer = ByteData(44 + dataSize);
    void writeString(int offset, String text) {
      for (var i = 0; i < text.length; i++) {
        buffer.setUint8(offset + i, text.codeUnitAt(i));
      }
    }

    writeString(0, 'RIFF');
    buffer.setUint32(4, 36 + dataSize, Endian.little);
    writeString(8, 'WAVE');
    writeString(12, 'fmt ');
    buffer.setUint32(16, 16, Endian.little);
    buffer.setUint16(20, 1, Endian.little); // PCM
    buffer.setUint16(22, 1, Endian.little); // mono
    buffer.setUint32(24, sampleRate, Endian.little);
    buffer.setUint32(28, sampleRate * 2, Endian.little);
    buffer.setUint16(32, 2, Endian.little);
    buffer.setUint16(34, 16, Endian.little);
    writeString(36, 'data');
    buffer.setUint32(40, dataSize, Endian.little);
    for (var i = 0; i < samples.length; i++) {
      buffer.setInt16(44 + i * 2, samples[i], Endian.little);
    }
    return buffer.buffer.asUint8List();
  }

  Future<void> dispose() => _player.dispose();
}

import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:just_audio/just_audio.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Chiado de sintonia sintetizado em código (nenhum arquivo de áudio
/// no APK). Ruído filtrado com varredura de frequência, como um rádio
/// de carro procurando a estação: nada de ruído branco cru, que soa
/// artificial. Algumas variantes são geradas e sorteadas a cada troca
/// para o chiado nunca ser idêntico.
class TuningNoise {
  final AudioPlayer _player = AudioPlayer();
  final Random _rng = Random();
  List<String>? _variants;
  int _lastVariant = -1;

  static const _sampleRate = 44100;
  static const _variantCount = 6;

  Future<void> play() async {
    try {
      _variants ??= await _generateVariants();
      var index = _rng.nextInt(_variants!.length);
      if (index == _lastVariant) {
        index = (index + 1) % _variants!.length;
      }
      _lastVariant = index;
      await _player.setFilePath(_variants![index]);
      // Volume cheio: o nível já vem normalizado na síntese, perto
      // do pico da música para o chiado ser bem audível na troca.
      await _player.setVolume(1.0);
      unawaited(_player.play());
    } catch (_) {
      // Chiado é enfeite: se falhar, a rádio troca do mesmo jeito.
    }
  }

  Future<List<String>> _generateVariants() async {
    final dir = await getTemporaryDirectory();
    final paths = <String>[];
    for (var v = 0; v < _variantCount; v++) {
      final samples = synthesize(_rng);
      final file = File(p.join(dir.path, 'chiado_sintonia_v2_$v.wav'));
      await file.writeAsBytes(_wavBytes(samples), flush: true);
      paths.add(file.path);
    }
    return paths;
  }

  /// Gera uma variante do chiado: amostras estéreo intercaladas
  /// (L, R, L, R...) já normalizadas, com pico em ~0,85 — perto do
  /// pico da música, sem estourar.
  static Float64List synthesize(Random rng) {
    final seconds = 0.48 + rng.nextDouble() * 0.2;
    final frames = (_sampleRate * seconds).round();
    final out = Float64List(frames * 2);

    // Varredura do filtro: sobe ou desce, como girar o dial.
    final rising = rng.nextBool();
    final startHz = rising ? 650.0 : 2800.0;
    final endHz = rising ? 2800.0 : 650.0;
    final wobbleHz = 5 + rng.nextDouble() * 5;
    final wobbleDepth = 0.12 + rng.nextDouble() * 0.12;

    // Quedas breves de intensidade: os "buracos" entre estações.
    final dipCount = 1 + rng.nextInt(3);
    final dips = List.generate(
      dipCount,
      (_) => (
        center: 0.25 + rng.nextDouble() * 0.55,
        width: 0.04 + rng.nextDouble() * 0.05,
        depth: 0.35 + rng.nextDouble() * 0.4,
      ),
    );

    // Apito heteródino bem de fundo, varrendo ao contrário do filtro.
    final whistleStart = rising ? 2400.0 : 900.0;
    final whistleEnd = rising ? 900.0 : 2400.0;
    var whistlePhase = 0.0;

    // Estado dos filtros por canal (fontes decorrelacionadas).
    final channels = [_ChannelState(), _ChannelState()];
    var peak = 0.0;

    // Coeficientes do passa-banda, recalculados em blocos.
    var b0 = 0.0, b1 = 0.0, b2 = 0.0, a1 = 0.0, a2 = 0.0;

    for (var i = 0; i < frames; i++) {
      final t = i / frames;
      if (i % 64 == 0) {
        final sweep = pow(endHz / startHz, t).toDouble();
        final wobble = 1 + wobbleDepth * sin(2 * pi * wobbleHz * t);
        final centerHz = (startHz * sweep * wobble).clamp(300.0, 4500.0);
        final w0 = 2 * pi * centerHz / _sampleRate;
        const q = 0.75;
        final alpha = sin(w0) / (2 * q);
        final a0 = 1 + alpha;
        b0 = alpha / a0;
        b1 = 0;
        b2 = -alpha / a0;
        a1 = -2 * cos(w0) / a0;
        a2 = (1 - alpha) / a0;
      }

      final envelope = _envelope(t, dips);
      final whistleHz = whistleStart * pow(whistleEnd / whistleStart, t);
      whistlePhase += 2 * pi * whistleHz / _sampleRate;
      final whistle = sin(whistlePhase) * 0.05 * sin(pi * t);

      for (var ch = 0; ch < 2; ch++) {
        final state = channels[ch];
        final white = rng.nextDouble() * 2 - 1;
        // Suaviza o branco em direção ao rosa antes do passa-banda.
        state.pink += 0.32 * (white - state.pink);
        final source = state.pink * 2.2 + white * 0.25;

        final band = b0 * source + b1 * state.x1 + b2 * state.x2 -
            a1 * state.y1 -
            a2 * state.y2;
        state.x2 = state.x1;
        state.x1 = source;
        state.y2 = state.y1;
        state.y1 = band;

        // Rolagem de agudos e corte de graves: cara de alto-falante.
        state.low += 0.55 * (band - state.low);
        state.high += 0.03 * (state.low - state.high);
        final filtered = state.low - state.high;

        final sample = (filtered + whistle) * envelope;
        out[i * 2 + ch] = sample;
        peak = max(peak, sample.abs());
      }
    }

    if (peak > 0) {
      final gain = 0.85 / peak;
      for (var i = 0; i < out.length; i++) {
        out[i] *= gain;
      }
    }
    return out;
  }

  /// Ataque e queda suaves (sem estalo), com as quedas de intensidade
  /// dos buracos entre estações no meio.
  static double _envelope(
    double t,
    List<({double center, double width, double depth})> dips,
  ) {
    const attack = 0.14;
    const release = 0.32;
    var env = 1.0;
    if (t < attack) {
      env = 0.5 - 0.5 * cos(pi * t / attack);
    } else if (t > 1 - release) {
      env = 0.5 + 0.5 * cos(pi * (t - (1 - release)) / release);
    }
    for (final dip in dips) {
      final distance = (t - dip.center) / dip.width;
      env *= 1 - dip.depth * exp(-distance * distance);
    }
    return env;
  }

  Uint8List _wavBytes(Float64List samples) {
    const channels = 2;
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
    buffer.setUint16(22, channels, Endian.little);
    buffer.setUint32(24, _sampleRate, Endian.little);
    buffer.setUint32(28, _sampleRate * channels * 2, Endian.little);
    buffer.setUint16(32, channels * 2, Endian.little);
    buffer.setUint16(34, 16, Endian.little);
    writeString(36, 'data');
    buffer.setUint32(40, dataSize, Endian.little);
    for (var i = 0; i < samples.length; i++) {
      final value = (samples[i].clamp(-1.0, 1.0) * 32767).round();
      buffer.setInt16(44 + i * 2, value, Endian.little);
    }
    return buffer.buffer.asUint8List();
  }

  Future<void> dispose() => _player.dispose();
}

class _ChannelState {
  double pink = 0;
  double x1 = 0;
  double x2 = 0;
  double y1 = 0;
  double y2 = 0;
  double low = 0;
  double high = 0;
}

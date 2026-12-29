import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:gta6_radio/services/tuning_noise_data.dart';

void main() {
  test('chiado é WAV contínuo longo, sem buraco e com emenda limpa', () {
    final bytes = base64Decode(kTuningNoiseWavBase64);
    expect(String.fromCharCodes(bytes.sublist(0, 4)), 'RIFF');
    expect(String.fromCharCodes(bytes.sublist(8, 12)), 'WAVE');

    final view = ByteData.sublistView(Uint8List.fromList(bytes));
    final sampleRate = view.getUint32(24, Endian.little);
    final samples = <int>[
      for (var i = 44; i + 1 < bytes.length; i += 2)
        view.getInt16(i, Endian.little),
    ];
    final durationMs = samples.length * 1000 ~/ sampleRate;
    // Longo o bastante para o arrasto não perceber repetição.
    expect(durationMs, inInclusiveRange(8000, 12000));
    expect(
      kTuningNoiseDuration.inMilliseconds,
      closeTo(durationMs, 5),
    );

    int peakOf(List<int> part) =>
        part.map((s) => s.abs()).reduce((a, b) => a > b ? a : b);
    // Começa audível, sem silêncio inicial.
    expect(peakOf(samples.sublist(0, sampleRate ~/ 50)), greaterThan(500));
    // Nenhuma janela de 250 ms em silêncio: contínuo de verdade.
    final window = sampleRate ~/ 4;
    for (var i = 0; i + window <= samples.length; i += window) {
      var sum = 0.0;
      for (final s in samples.sublist(i, i + window)) {
        sum += s * s;
      }
      expect(sqrt(sum / window), greaterThan(800));
    }
    // Emenda do loop sem salto maior que o passo típico do sinal.
    final steps = <int>[
      for (var i = 1; i < samples.length; i++)
        (samples[i] - samples[i - 1]).abs(),
    ]..sort();
    final medianStep = steps[steps.length ~/ 2];
    expect(
      (samples.first - samples.last).abs(),
      lessThan(medianStep * 3),
    );
    // Ganho presente sem clipar: pico abaixo de 0,55, audível sobre
    // a cauda da música sem gritar.
    expect(peakOf(samples), lessThan(18022));
  });
}

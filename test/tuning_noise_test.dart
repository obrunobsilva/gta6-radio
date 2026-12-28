import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:gta6_radio/services/tuning_noise_data.dart';

void main() {
  test('chiado é WAV curto, sem silêncio inicial e com resolução', () {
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
    expect(durationMs, inInclusiveRange(300, 400));
    expect(
      kTuningNoiseDuration.inMilliseconds,
      closeTo(durationMs, 5),
    );

    int peakOf(List<int> part) =>
        part.map((s) => s.abs()).reduce((a, b) => a > b ? a : b);
    // Começa audível (sem os ~36 ms de silêncio do arquivo original)
    // e resolve no final, sem corte seco em volume alto.
    expect(peakOf(samples.sublist(0, sampleRate ~/ 50)), greaterThan(500));
    expect(
      peakOf(samples.sublist(samples.length - sampleRate ~/ 100)),
      lessThan(peakOf(samples) ~/ 4),
    );
    // Ganho contido: pico abaixo de 0,5 para não gritar sobre a música.
    expect(peakOf(samples), lessThan(16384));
  });
}

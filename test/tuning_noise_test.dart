import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:gta6_radio/services/tuning_noise_data.dart';

void main() {
  test('variantes do chiado: WAV mono curto, pico perto da música', () {
    expect(kTuningNoiseWavBase64, hasLength(3));
    for (final encoded in kTuningNoiseWavBase64) {
      final bytes = base64Decode(encoded);
      final data = ByteData.sublistView(bytes);
      expect(String.fromCharCodes(bytes.sublist(0, 4)), 'RIFF');
      final sampleRate = data.getUint32(24, Endian.little);
      final frames = (bytes.length - 44) ~/ 2;
      final seconds = frames / sampleRate;
      expect(seconds, inInclusiveRange(0.28, 0.42));
      var peak = 0;
      for (var i = 0; i < frames; i++) {
        final sample = data.getInt16(44 + i * 2, Endian.little).abs();
        if (sample > peak) peak = sample;
      }
      expect(peak / 32768, inInclusiveRange(0.80, 0.90));
      expect(data.getInt16(44, Endian.little), 0);
      expect(data.getInt16(bytes.length - 2, Endian.little), 0);
    }
  });
}

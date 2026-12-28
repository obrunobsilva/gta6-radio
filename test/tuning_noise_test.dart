import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:gta6_radio/services/tuning_noise_data.dart';

void main() {
  test('3 variantes pré-geradas, curtas e com pico perto da música', () {
    expect(kTuningNoiseWavBase64, hasLength(3));
    for (final encoded in kTuningNoiseWavBase64) {
      final wav = base64Decode(encoded);
      expect(String.fromCharCodes(wav.sublist(0, 4)), 'RIFF');
      final data = ByteData.sublistView(wav);
      final sampleRate = data.getUint32(24, Endian.little);
      final samples = (wav.length - 44) ~/ 2;
      final seconds = samples / sampleRate;
      expect(seconds, inInclusiveRange(0.55, 0.75));
      var peak = 0;
      for (var i = 0; i < samples; i++) {
        final value = data.getInt16(44 + i * 2, Endian.little).abs();
        if (value > peak) peak = value;
      }
      expect(peak / 32767, inInclusiveRange(0.80, 0.90));
      // Pontas em silêncio: sem estalo ao entrar/sair.
      expect(data.getInt16(44, Endian.little), 0);
      expect(data.getInt16(44 + (samples - 1) * 2, Endian.little), 0);
    }
  });
}

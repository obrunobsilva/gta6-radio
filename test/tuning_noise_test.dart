import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:gta6_radio/services/tuning_noise.dart';

void main() {
  test('chiado curto, sem estalo nas pontas e abaixo da música', () {
    for (var seed = 0; seed < 20; seed++) {
      final samples = TuningNoise.synthesize(Random(seed));
      final frames = samples.length ~/ 2;
      final seconds = frames / 44100;
      expect(seconds, inInclusiveRange(0.4, 0.7));
      // Começa e termina em silêncio: nada de clique.
      expect(samples.first.abs(), lessThan(0.001));
      expect(samples.last.abs(), lessThan(0.001));
      var peak = 0.0;
      var energy = 0.0;
      for (final sample in samples) {
        peak = max(peak, sample.abs());
        energy += sample * sample;
      }
      expect(peak, lessThanOrEqualTo(0.33));
      expect(sqrt(energy / samples.length), greaterThan(0.01));
    }
  });

  test('variantes não são idênticas', () {
    final a = TuningNoise.synthesize(Random(1));
    final b = TuningNoise.synthesize(Random(2));
    expect(a, isNot(equals(b)));
  });
}

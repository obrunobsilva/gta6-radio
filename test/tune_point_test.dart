import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:gta6_radio/core/utils/tune_point.dart';

void main() {
  group('randomTunePoint', () {
    test('fica entre o começo e 80% da duração', () {
      const duration = Duration(minutes: 4);
      for (var seed = 0; seed < 200; seed++) {
        final point = randomTunePoint(duration, random: Random(seed));
        expect(point, greaterThanOrEqualTo(Duration.zero));
        expect(
          point.inMilliseconds,
          lessThanOrEqualTo((duration.inMilliseconds * 0.8).floor()),
        );
      }
    });

    test('evita os últimos 10 segundos', () {
      const duration = Duration(seconds: 30);
      for (var seed = 0; seed < 200; seed++) {
        final point = randomTunePoint(duration, random: Random(seed));
        expect(point, lessThanOrEqualTo(const Duration(seconds: 20)));
      }
    });

    test('não é sempre o mesmo segundo', () {
      const duration = Duration(minutes: 3, seconds: 30);
      final points = {
        for (var seed = 0; seed < 50; seed++)
          randomTunePoint(duration, random: Random(seed)).inSeconds,
      };
      expect(points.length, greaterThan(10));
    });

    test('música muito curta começa do início', () {
      expect(
        randomTunePoint(const Duration(seconds: 5), random: Random(1)),
        Duration.zero,
      );
      expect(randomTunePoint(Duration.zero), Duration.zero);
    });
  });

  group('advancedPosition (estação continua tocando sem você)', () {
    test('avança pelo tempo que você ficou fora', () {
      final advanced = advancedPosition(
        positionWhenLeft: const Duration(minutes: 1),
        elapsed: const Duration(seconds: 45),
        duration: const Duration(minutes: 4),
      );
      expect(advanced, const Duration(minutes: 1, seconds: 45));
    });

    test('elapsed negativo (relógio ajustado) não volta no tempo',
        () {
      final advanced = advancedPosition(
        positionWhenLeft: const Duration(minutes: 1),
        elapsed: const Duration(minutes: -5),
        duration: const Duration(minutes: 4),
      );
      expect(advanced, const Duration(minutes: 1));
    });

    test('passou do fim: retorna null para sortear a próxima', () {
      final advanced = advancedPosition(
        positionWhenLeft: const Duration(minutes: 3, seconds: 50),
        elapsed: const Duration(minutes: 2),
        duration: const Duration(minutes: 4),
      );
      expect(advanced, isNull);
    });
  });
}

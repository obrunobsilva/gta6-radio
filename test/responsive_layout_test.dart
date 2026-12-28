import 'dart:ui' show Size;

import 'package:flutter_test/flutter_test.dart';
import 'package:gta6_radio/core/layout/responsive_layout.dart';

void main() {
  group('radioLayoutForSize', () {
    test('celular em pé é portraitPhone', () {
      expect(
        radioLayoutForSize(const Size(393, 873)), // celular típico
        RadioLayoutKind.portraitPhone,
      );
      expect(
        radioLayoutForSize(const Size(360, 640)),
        RadioLayoutKind.portraitPhone,
      );
    });

    test('celular deitado é landscapePhone', () {
      expect(
        radioLayoutForSize(const Size(873, 393)),
        RadioLayoutKind.landscapePhone,
      );
      expect(
        radioLayoutForSize(const Size(740, 360)),
        RadioLayoutKind.landscapePhone,
      );
    });

    test('multimídia/tela larga em paisagem é wide', () {
      expect(
        radioLayoutForSize(const Size(1280, 720)), // multimídia comum
        RadioLayoutKind.wide,
      );
      expect(
        radioLayoutForSize(const Size(1024, 600)),
        RadioLayoutKind.wide,
      );
      expect(
        radioLayoutForSize(
          const Size(kWideLayoutMinWidth, kWideLayoutMinHeight),
        ),
        RadioLayoutKind.wide,
      );
    });

    test('girar o mesmo aparelho troca o layout', () {
      const portrait = Size(412, 915);
      const landscape = Size(915, 412);
      expect(radioLayoutForSize(portrait), RadioLayoutKind.portraitPhone);
      // Largura de tela larga, mas altura curta: paisagem compacta,
      // senão o chrome alto esmaga a fileira de cartões.
      expect(radioLayoutForSize(landscape), RadioLayoutKind.landscapePhone);
    });

    test('tamanhos de referência', () {
      expect(
        radioLayoutForSize(const Size(800, 360)),
        RadioLayoutKind.landscapePhone,
      );
      expect(
        radioLayoutForSize(const Size(1280, 720)),
        RadioLayoutKind.wide,
      );
      expect(
        radioLayoutForSize(const Size(1920, 1080)),
        RadioLayoutKind.wide,
      );
      expect(
        radioLayoutForSize(const Size(390, 844)),
        RadioLayoutKind.portraitPhone,
      );
    });

    test('quadrado conta como vertical', () {
      expect(
        radioLayoutForSize(const Size(600, 600)),
        RadioLayoutKind.portraitPhone,
      );
    });
  });

  group('stationViewportFraction', () {
    test('paisagem e tela larga mostram ~5 estações', () {
      final portrait =
          stationViewportFraction(RadioLayoutKind.portraitPhone);
      final landscape =
          stationViewportFraction(RadioLayoutKind.landscapePhone);
      final wide = stationViewportFraction(RadioLayoutKind.wide);
      expect(portrait, greaterThan(wide));
      // ~5 cartões visíveis na fileira.
      expect(1 / landscape, inInclusiveRange(4.5, 6.0));
      expect(1 / wide, inInclusiveRange(4.0, 5.5));
      for (final fraction in [portrait, landscape, wide]) {
        expect(fraction, inInclusiveRange(0.1, 1.0));
      }
    });
  });
}

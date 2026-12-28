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
        radioLayoutForSize(const Size(kWideLayoutMinWidth, 500)),
        RadioLayoutKind.wide,
      );
    });

    test('girar o mesmo aparelho troca o layout', () {
      const portrait = Size(412, 915);
      const landscape = Size(915, 412);
      expect(radioLayoutForSize(portrait), RadioLayoutKind.portraitPhone);
      // 915 dp de largura já passa do corte de tela larga.
      expect(radioLayoutForSize(landscape), RadioLayoutKind.wide);
    });

    test('quadrado conta como vertical', () {
      expect(
        radioLayoutForSize(const Size(600, 600)),
        RadioLayoutKind.portraitPhone,
      );
    });
  });

  group('stationViewportFraction', () {
    test('cartão mais largo no vertical, mais estreito na multimídia', () {
      final portrait =
          stationViewportFraction(RadioLayoutKind.portraitPhone);
      final landscape =
          stationViewportFraction(RadioLayoutKind.landscapePhone);
      final wide = stationViewportFraction(RadioLayoutKind.wide);
      expect(portrait, greaterThan(landscape));
      expect(landscape, greaterThan(wide));
      for (final fraction in [portrait, landscape, wide]) {
        expect(fraction, inInclusiveRange(0.1, 1.0));
      }
    });
  });
}

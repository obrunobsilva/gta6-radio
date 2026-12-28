import 'dart:math';
import 'dart:ui';

// material.dart (não material_ui) p/ compatibilidade com Flutter >= 3.27.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../core/theme/vice_theme.dart';

/// Fundo Vice City desenhado em código (sem imagem com copyright).
/// Foto real: trocar o CustomPaint por Image.asset com blur.
class ViceBackground extends StatelessWidget {
  const ViceBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Color(0xFF1B0533),
                ViceColors.sunsetPurple,
                ViceColors.sunsetPink,
                ViceColors.sunsetOrange,
              ],
              stops: [0.0, 0.45, 0.75, 1.0],
            ),
          ),
        ),
        // Fundo estático isolado: sem isso o blur recalcula a cada
        // frame da animação (GPU fraca da multimídia).
        RepaintBoundary(
          child: Stack(
            fit: StackFit.expand,
            children: [
              CustomPaint(painter: _SkylinePainter()),
              BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 6, sigmaY: 6),
                child: const ColoredBox(color: Color(0x5512071F)),
              ),
            ],
          ),
        ),
        child,
      ],
    );
  }
}

class _SkylinePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final sunCenter = Offset(size.width * 0.78, size.height * 0.42);
    final sunRadius = size.height * 0.30;
    final sunPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFFFFD200), ViceColors.sunsetPink],
      ).createShader(
        Rect.fromCircle(center: sunCenter, radius: sunRadius),
      );
    canvas.drawCircle(sunCenter, sunRadius, sunPaint);
    final cutPaint = Paint()..color = const Color(0xFF7B2FF7);
    for (var i = 0; i < 5; i++) {
      final y = sunCenter.dy + sunRadius * (0.15 + i * 0.18);
      canvas.drawRect(
        Rect.fromLTWH(
          sunCenter.dx - sunRadius,
          y,
          sunRadius * 2,
          3 + i * 2.2,
        ),
        cutPaint,
      );
    }

    // Silhueta determinística: mesma cidade a cada abertura.
    final rng = Random(1986);
    final buildingPaint = Paint()..color = const Color(0xE612071F);
    var x = 0.0;
    while (x < size.width) {
      final w = 40 + rng.nextDouble() * 90;
      final h = size.height * (0.18 + rng.nextDouble() * 0.30);
      canvas.drawRect(
        Rect.fromLTWH(x, size.height - h, w, h),
        buildingPaint,
      );
      x += w + 4;
    }
    final windowPaint = Paint()..color = const Color(0xCCFFD200);
    for (var i = 0; i < 140; i++) {
      final wx = rng.nextDouble() * size.width;
      final wy = size.height * (0.62 + rng.nextDouble() * 0.34);
      canvas.drawRect(Rect.fromLTWH(wx, wy, 3, 4), windowPaint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

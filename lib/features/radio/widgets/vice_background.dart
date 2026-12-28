import 'dart:math';
import 'dart:ui';

// material_ui so existe no Flutter novo (3.47+); manter
// material.dart p/ compatibilidade com Flutter >= 3.27.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../core/theme/vice_theme.dart';

/// Fundo Vice City desenhado em código: degradê pôr do sol, sol neon
/// e silhueta de cidade desfocada. Nenhuma imagem com copyright no APK.
///
/// Para usar foto de fundo real: coloque em assets/ e troque o
/// CustomPaint por Image.asset com ImageFilter.blur — a estrutura
/// (Stack + blur + véu escuro) continua a mesma.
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
        // RepaintBoundary: o fundo é estático; sem isso o blur era
        // recalculado a cada frame da animação dos cartões, pesando
        // justamente na multimídia (GPU fraca).
        RepaintBoundary(
          child: Stack(
            fit: StackFit.expand,
            children: [
              CustomPaint(painter: _SkylinePainter()),
              // Desfoque + véu para o conteúdo ficar legível dirigindo.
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
    // Sol neon com faixas (clássico synthwave/Vice City).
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

    // Silhueta de prédios + palmeiras (determinística: mesma cidade sempre).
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
    // Janelinhas acesas.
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

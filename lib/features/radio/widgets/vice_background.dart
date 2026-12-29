// material.dart (não material_ui) p/ compatibilidade com Flutter >= 3.27.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../core/theme/vice_theme.dart';

/// Fundo Vice City desfocado (praia/cidade), como na referência.
/// A imagem é local (fora do Git); sem ela, cai no degradê.
class ViceBackground extends StatelessWidget {
  const ViceBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    // cacheWidth proporcional à tela (teto: os 1920px do
    // arquivo): multimídia fraca não decodifica 1920x1080 para
    // uma tela menor. No cover em pé quem manda é a altura,
    // então a largura útil é altura x 16/9.
    final size = MediaQuery.sizeOf(context);
    final coverWidth =
        size.width > size.height * 16 / 9 ? size.width : size.height * 16 / 9;
    final cacheWidth =
        (coverWidth * MediaQuery.devicePixelRatioOf(context))
            .round()
            .clamp(1, 1920);
    return Stack(
      fit: StackFit.expand,
      children: [
        Image.asset(
          'assets/background/vice_city_background.jpg',
          fit: BoxFit.cover,
          cacheWidth: cacheWidth,
          errorBuilder: (_, __, ___) => const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  ViceColors.sunsetPurple,
                  ViceColors.sunsetPink,
                  ViceColors.sunsetOrange,
                ],
              ),
            ),
          ),
        ),
        // Véu leve p/ texto branco ler sobre a foto, como na referência.
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0x3312071F), Color(0x00000000), Color(0x6612071F)],
              stops: [0.0, 0.45, 1.0],
            ),
          ),
        ),
        child,
      ],
    );
  }
}

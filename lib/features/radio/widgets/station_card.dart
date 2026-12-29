// material.dart (não material_ui) p/ compatibilidade com Flutter >= 3.27.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../domain/models/station.dart';

/// Cartão da estação: arte quadrada com o fundo da própria estação,
/// de ponta a ponta, como no jogo. Sem placa por cima.
class StationCard extends StatelessWidget {
  const StationCard({
    super.key,
    required this.station,
    required this.selected,
    required this.trackCount,
  });

  final Station station;
  final bool selected;
  final int trackCount;

  @override
  Widget build(BuildContext context) {
    return AnimatedScale(
      scale: selected ? 1.0 : 0.88,
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOut,
      child: Center(
        child: AspectRatio(
          aspectRatio: 1,
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(2),
              border: Border.all(
                color: selected ? Colors.white : Colors.transparent,
                width: selected ? 5 : 1,
              ),
              boxShadow: selected
                  ? [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.45),
                        blurRadius: 24,
                        spreadRadius: 2,
                      ),
                    ]
                  : const [],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(1),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  if (station.logoAsset == null) return _placeholder();
                  // cacheWidth proporcional ao cartão na tela
                  // (teto: os 640px das logos): multimídia fraca
                  // não decodifica a logo inteira à toa.
                  final cacheWidth = constraints.maxWidth.isFinite
                      ? (constraints.maxWidth *
                              MediaQuery.devicePixelRatioOf(context))
                          .round()
                          .clamp(1, 640)
                      : null;
                  final logo = Image.asset(
                    station.logoAsset!,
                    fit: BoxFit.cover,
                    cacheWidth: cacheWidth,
                    errorBuilder: (_, __, ___) => _placeholder(),
                  );
                  if (trackCount != 0) return logo;
                  // Selo sobre a logo: sem ele, estação sem
                  // músicas parecia igual às demais na fileira.
                  // (O placeholder já traz o aviso no desenho.)
                  return Stack(
                    fit: StackFit.expand,
                    children: [
                      Positioned.fill(child: logo),
                      Positioned(
                        left: 8,
                        bottom: 8,
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth: constraints.maxWidth > 16
                                ? constraints.maxWidth - 16
                                : constraints.maxWidth,
                          ),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.65),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: const Text(
                              'sem músicas',
                              maxLines: 1,
                              softWrap: false,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _placeholder() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final nameSize = (constraints.maxWidth * 0.13).clamp(17.0, 32.0);
        return DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [station.colorA, station.colorB],
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: SizedBox(
                width: constraints.maxWidth > 28
                    ? constraints.maxWidth - 28
                    : constraints.maxWidth,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.radio,
                      color: Colors.white70,
                      size: nameSize + 4,
                    ),
                    const SizedBox(height: 10),
                    Text(
                      station.name.toUpperCase(),
                      textAlign: TextAlign.center,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: nameSize,
                        fontWeight: FontWeight.w900,
                        fontStyle: FontStyle.italic,
                        letterSpacing: 0.5,
                        shadows: const [
                          Shadow(color: Colors.black54, blurRadius: 8),
                        ],
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      station.tagline,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white70,
                        fontSize: (nameSize * 0.52).clamp(11.0, 15.0),
                      ),
                    ),
                    if (trackCount == 0) ...[
                      const SizedBox(height: 8),
                      const Text(
                        'sem músicas',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: Colors.white54, fontSize: 12),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

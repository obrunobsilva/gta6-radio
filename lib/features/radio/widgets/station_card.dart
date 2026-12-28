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
      scale: selected ? 1.0 : 0.82,
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOut,
      child: AnimatedOpacity(
        opacity: selected ? 1.0 : 0.85,
        duration: const Duration(milliseconds: 250),
        child: Center(
          child: AspectRatio(
            aspectRatio: 1,
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 18),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(6),
                border: Border.all(
                  color: selected ? Colors.white : Colors.white24,
                  width: selected ? 3 : 1,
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
                borderRadius: BorderRadius.circular(4),
                child: station.logoAsset != null
                    ? Image.asset(
                        station.logoAsset!,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => _placeholder(),
                      )
                    : _placeholder(),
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

import 'package:flutter/material.dart';

import '../../../domain/models/station.dart';

/// Cartão de uma estação na fileira: logo real se houver, senão
/// placeholder temático (nome estilizado + cores próprias).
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
    final scale = selected ? 1.0 : 0.82;
    return AnimatedScale(
      scale: scale,
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOut,
      child: AnimatedOpacity(
        opacity: selected ? 1.0 : 0.55,
        duration: const Duration(milliseconds: 250),
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 18),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [station.colorA, station.colorB],
            ),
            border: Border.all(
              color: selected ? Colors.white : Colors.white24,
              width: selected ? 3 : 1,
            ),
            boxShadow: selected
                ? [
                    BoxShadow(
                      color: station.colorA.withValues(alpha: 0.75),
                      blurRadius: 34,
                      spreadRadius: 4,
                    ),
                  ]
                : const [],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: station.logoAsset != null
                ? Image.asset(
                    station.logoAsset!,
                    fit: BoxFit.contain,
                    errorBuilder: (_, __, ___) => _placeholder(),
                  )
                : _placeholder(),
          ),
        ),
      ),
    );
  }

  Widget _placeholder() {
    return Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.radio, color: Colors.white70, size: 30),
          const SizedBox(height: 10),
          Text(
            station.name.toUpperCase(),
            textAlign: TextAlign.center,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 26,
              fontWeight: FontWeight.w900,
              fontStyle: FontStyle.italic,
              letterSpacing: 0.5,
              shadows: [Shadow(color: Colors.black54, blurRadius: 8)],
            ),
          ),
          const SizedBox(height: 6),
          Text(
            station.tagline,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Colors.white70, fontSize: 13),
          ),
          if (trackCount == 0) ...[
            const SizedBox(height: 8),
            const Text(
              'sem músicas',
              style: TextStyle(color: Colors.white54, fontSize: 12),
            ),
          ],
        ],
      ),
    );
  }
}

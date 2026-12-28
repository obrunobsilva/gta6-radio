import 'dart:ui';

/// Estação do catálogo. [id] é o nome da pasta dela no pacote
/// de músicas (ex.: `flash-fm/`).
class Station {
  const Station({
    required this.id,
    required this.name,
    required this.genre,
    required this.tagline,
    required this.colorA,
    required this.colorB,
    this.logoAsset,
    this.isSecret = false,
  });

  final String id;

  final String name;

  final String genre;

  final String tagline;

  final Color colorA;
  final Color colorB;

  /// Logo em `assets/stations/`; null = placeholder desenhado.
  final String? logoAsset;

  final bool isSecret;
}

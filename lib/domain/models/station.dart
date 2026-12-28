import 'dart:ui';

/// Uma estação de rádio do catálogo.
///
/// [id] é também o nome da pasta da estação dentro do pacote de músicas
/// (pasta solta ou dentro do ZIP). Ex.: `flash-fm/`.
class Station {
  const Station({
    required this.id,
    required this.name,
    required this.genre,
    required this.tagline,
    required this.colorA,
    required this.colorB,
    this.logoAsset,
    this.isTalk = false,
    this.isSecret = false,
  });

  /// Slug estável = nome da pasta no pacote de músicas.
  final String id;

  /// Nome exibido na tela. Ex.: "Flash FM".
  final String name;

  /// Gênero exibido embaixo do nome. Ex.: "Pop".
  final String genre;

  /// Frase curta temática (placeholder até ter logo/arte oficial).
  final String tagline;

  /// Cores próprias da estação (placeholder temático e brilho na tela).
  final Color colorA;
  final Color colorB;

  /// Logo real opcional em `assets/stations/`. Null = placeholder desenhado.
  final String? logoAsset;

  /// Estação de conversa (talk). Entra no catálogo por autenticidade;
  /// toca os arquivos que o usuário colocar na pasta, igual às outras.
  final bool isTalk;

  /// Estação secreta/desbloqueável no jogo. Aqui já vem liberada.
  final bool isSecret;
}

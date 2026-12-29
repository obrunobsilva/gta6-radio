/// Referência a uma música do pacote local (sem bytes: só a origem).
enum TrackSource { file, zipEntry }

class TrackRef {
  const TrackRef({
    required this.stationId,
    required this.title,
    required this.source,
    required this.location,
  });

  final String stationId;

  /// "Artista - Música", vindo do nome do arquivo.
  final String title;

  String get artist {
    final i = title.indexOf(' - ');
    return i <= 0 ? '' : title.substring(0, i).trim();
  }

  String get song {
    final i = title.indexOf(' - ');
    return i <= 0 ? title : title.substring(i + 3).trim();
  }

  final TrackSource source;

  /// Caminho do arquivo ou nome da entrada no ZIP, conforme a origem.
  final String location;

  @override
  bool operator ==(Object other) =>
      other is TrackRef &&
      other.stationId == stationId &&
      other.location == location;

  @override
  int get hashCode => Object.hash(stationId, location);

  @override
  String toString() => 'TrackRef($stationId, $title)';
}

/// "01 - Artista - Musica.mp3" -> "Artista - Musica"
///
/// Só sai numeração de faixa com zero à esquerda ("01 - ",
/// "01. ", "001) "): número sem zero pode ser nome da banda,
/// como em "3 Doors Down - Kryptonite", e fica.
String prettyTrackTitle(String fileName) {
  final base = fileName.replaceAll('\\', '/').split('/').last;
  var name = base;
  final dot = name.lastIndexOf('.');
  if (dot > 0) name = name.substring(0, dot);
  final withoutExtension = name.trim();
  name = name.replaceAll('_', ' ').trim();
  name = name.replaceFirst(RegExp(r'^0\d{1,3}(?:\s*[-.)]\s*|\s+)'), '');
  name = name.trim();
  // Título vazio cai para o nome do arquivo sem extensão,
  // nunca para o caminho inteiro.
  if (name.isNotEmpty) return name;
  return withoutExtension.isEmpty ? base : withoutExtension;
}

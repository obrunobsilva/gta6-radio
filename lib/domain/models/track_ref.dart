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
String prettyTrackTitle(String fileName) {
  var name = fileName.replaceAll('\\', '/').split('/').last;
  final dot = name.lastIndexOf('.');
  if (dot > 0) name = name.substring(0, dot);
  name = name.replaceAll('_', ' ').trim();
  name = name.replaceFirst(RegExp(r'^\d{1,3}\s*[-.)]?\s+'), '');
  return name.isEmpty ? fileName : name;
}

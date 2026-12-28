/// Referência a uma música dentro do pacote local.
///
/// Não guarda bytes: só onde a música mora (arquivo solto ou entrada do ZIP).
/// Os bytes só são lidos na hora de tocar.
enum TrackSource { file, zipEntry }

class TrackRef {
  const TrackRef({
    required this.stationId,
    required this.title,
    required this.source,
    required this.location,
  });

  final String stationId;

  /// Título amigável derivado do nome do arquivo.
  final String title;

  final TrackSource source;

  /// Caminho do arquivo (source=file) ou nome da entrada no ZIP
  /// (source=zipEntry). Ex.: `flash-fm/Artista - Musica.mp3`.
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
  // Remove numeração inicial tipo "01 - " / "01. " / "01 "
  name = name.replaceFirst(RegExp(r'^\d{1,3}\s*[-.)]?\s+'), '');
  return name.isEmpty ? fileName : name;
}

import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../domain/models/app_settings.dart';
import '../domain/models/track_ref.dart';
import 'zip_stored_reader.dart';

/// Extensões de áudio aceitas no pacote de músicas.
const Set<String> kAudioExtensions = {
  '.mp3',
  '.m4a',
  '.aac',
  '.ogg',
  '.flac',
  '.wav',
};

bool _isAudio(String name) =>
    kAudioExtensions.contains(p.extension(name).toLowerCase());

/// Biblioteca de músicas locais: varre a pasta ou o ZIP e organiza
/// por estação (subpasta = id da estação).
///
/// Estrutura esperada (pasta ou dentro do ZIP):
///   flash-fm/Artista - Musica.mp3
///   emotion-98-3/...
/// Arquivos fora de pasta de estação conhecida são ignorados.
class MusicLibrary {
  MusicLibrary({required this.settings, required Set<String> stationIds})
      : _stationIds = stationIds;

  final AppSettings settings;
  final Set<String> _stationIds;

  ZipStoredReader? _zipReader;
  final Map<String, ZipEntryInfo> _zipEntriesByName = {};

  /// stationId -> músicas encontradas.
  final Map<String, List<TrackRef>> tracksByStation = {};

  int get totalTracks =>
      tracksByStation.values.fold(0, (sum, list) => sum + list.length);

  List<TrackRef> tracksOf(String stationId) =>
      tracksByStation[stationId] ?? const [];

  /// Varre a fonte configurada. Lança [FormatException]/[FileSystemException]
  /// com mensagem amigável se o caminho estiver errado.
  Future<void> scan() async {
    tracksByStation.clear();
    _zipEntriesByName.clear();
    if (settings.sourcePath.trim().isEmpty) {
      throw const FormatException(
        'Nenhum pacote de músicas configurado. '
        'Vá em Configurações e aponte a pasta ou o arquivo ZIP.',
      );
    }
    if (settings.sourceType == MusicSourceType.folder) {
      await _scanFolder(Directory(settings.sourcePath));
    } else {
      await _scanZip(File(settings.sourcePath));
    }
  }

  Future<void> _scanFolder(Directory root) async {
    if (!await root.exists()) {
      throw FormatException('Pasta não encontrada: ${root.path}');
    }
    await for (final entity in root.list(recursive: true, followLinks: false)) {
      if (entity is! File || !_isAudio(entity.path)) continue;
      final relative = p.relative(entity.path, from: root.path);
      final stationId = _stationIdOf(relative);
      if (stationId == null) continue;
      tracksByStation.putIfAbsent(stationId, () => []).add(
            TrackRef(
              stationId: stationId,
              title: prettyTrackTitle(relative),
              source: TrackSource.file,
              location: entity.path,
            ),
          );
    }
    _sortAll();
  }

  Future<void> _scanZip(File zipFile) async {
    if (!await zipFile.exists()) {
      throw FormatException('Arquivo ZIP não encontrado: ${zipFile.path}');
    }
    _zipReader = ZipStoredReader(zipFile);
    final entries = await _zipReader!.entries();
    for (final entry in entries) {
      if (!_isAudio(entry.name)) continue;
      final stationId = _stationIdOf(entry.name);
      if (stationId == null) continue;
      _zipEntriesByName[entry.name] = entry;
      tracksByStation.putIfAbsent(stationId, () => []).add(
            TrackRef(
              stationId: stationId,
              title: prettyTrackTitle(entry.name),
              source: TrackSource.zipEntry,
              location: entry.name,
            ),
          );
    }
    _sortAll();
  }

  /// Primeiro segmento do caminho, se for uma estação conhecida.
  /// Aceita também um nível extra de pasta raiz (ex.: `radios/flash-fm/...`)
  /// e não diferencia maiúsculas (`Flash-FM/` conta como `flash-fm`).
  String? _stationIdOf(String relativePath) {
    final parts = relativePath
        .replaceAll('\\', '/')
        .split('/')
        .where((part) => part.isNotEmpty && part != '.')
        .toList();
    if (parts.length < 2) return null;
    final first = parts[0].toLowerCase();
    if (_stationIds.contains(first)) return first;
    if (parts.length >= 3) {
      final second = parts[1].toLowerCase();
      if (_stationIds.contains(second)) return second;
    }
    return null;
  }

  void _sortAll() {
    for (final list in tracksByStation.values) {
      list.sort((a, b) => a.title.compareTo(b.title));
    }
  }

  int _extractCounter = 0;

  /// Caminho de arquivo tocável para a música.
  ///
  /// Pasta: o próprio arquivo. ZIP: extrai só aquela música para o
  /// cache do app, num arquivo ÚNICO por extração — reusar o mesmo
  /// nome sobrescrevia o arquivo que o player ainda estava lendo ao
  /// trocar de estação rápido. Arquivos antigos são limpos aqui.
  Future<String> playablePath(TrackRef track) async {
    if (track.source == TrackSource.file) return track.location;
    final entry = _zipEntriesByName[track.location];
    if (entry == null || _zipReader == null) {
      throw FormatException('Música não encontrada no ZIP: ${track.location}');
    }
    final cacheDir = await getTemporaryDirectory();
    final ext = p.extension(track.location).toLowerCase();
    final stamp = '${DateTime.now().microsecondsSinceEpoch}_${_extractCounter++}';
    final destination =
        File(p.join(cacheDir.path, 'tocando_$stamp$ext'));
    await _zipReader!.extractEntry(entry, destination);
    _cleanOldExtracts(cacheDir, keep: destination.path);
    return destination.path;
  }

  void _cleanOldExtracts(Directory cacheDir, {required String keep}) {
    // Best-effort: o player pode ainda ter o anterior aberto; se a
    // exclusão falhar, a próxima extração tenta de novo.
    cacheDir.list().listen(
      (entity) {
        if (entity is File &&
            entity.path != keep &&
            p.basename(entity.path).startsWith('tocando_')) {
          entity.delete().ignore();
        }
      },
      onError: (_) {},
    );
  }
}

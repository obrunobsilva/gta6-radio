import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../domain/models/app_settings.dart';
import '../domain/models/track_ref.dart';
import 'tar_reader.dart';
import 'zip_stored_reader.dart';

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

/// Biblioteca local: varre pasta ou ZIP e organiza por estação
/// (subpasta = id da estação, ex.: `flash-fm/Artista - Musica.mp3`).
/// Arquivos fora de estação conhecida são ignorados.
class MusicLibrary {
  MusicLibrary({required this.settings, required Set<String> stationIds})
      : _stationIds = stationIds;

  final AppSettings settings;
  final Set<String> _stationIds;

  ZipStoredReader? _zipReader;
  TarReader? _tarReader;
  final Map<String, ZipEntryInfo> _zipEntriesByName = {};
  final Map<String, TarEntryInfo> _tarEntriesByName = {};

  final Map<String, List<TrackRef>> tracksByStation = {};

  int get totalTracks =>
      tracksByStation.values.fold(0, (sum, list) => sum + list.length);

  List<TrackRef> tracksOf(String stationId) =>
      tracksByStation[stationId] ?? const [];

  /// Varre a fonte configurada; caminho inválido lança exceção com
  /// mensagem exibível ao usuário.
  Future<void> scan() async {
    tracksByStation.clear();
    _zipEntriesByName.clear();
    _tarEntriesByName.clear();
    _zipReader = null;
    _tarReader = null;
    if (settings.sourcePath.trim().isEmpty) {
      throw const FormatException(
        'Nenhum pacote de músicas configurado. '
        'Vá em Configurações e importe o pacote de músicas.',
      );
    }
    if (settings.sourceType != MusicSourceType.zipFile) {
      // Pasta externa ou músicas extraídas dentro do app.
      await _scanFolder(Directory(settings.sourcePath));
    } else {
      await _scanPackage(File(settings.sourcePath));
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

  /// Pacote em arquivo: ZIP stored ou TAR, detectado pelo
  /// conteúdo — extensão .tar com ZIP dentro (e vice-versa) funciona.
  Future<void> _scanPackage(File packageFile) async {
    if (!await packageFile.exists()) {
      throw FormatException('Pacote não encontrado: ${packageFile.path}');
    }
    if (await TarReader.looksLikeTar(packageFile)) {
      _tarReader = TarReader(packageFile);
      for (final entry in await _tarReader!.entries()) {
        _addPackageTrack(entry.name, () {
          _tarEntriesByName[entry.name] = entry;
        });
      }
    } else {
      _zipReader = ZipStoredReader(packageFile);
      for (final entry in await _zipReader!.entries()) {
        _addPackageTrack(entry.name, () {
          _zipEntriesByName[entry.name] = entry;
        });
      }
    }
    _sortAll();
  }

  void _addPackageTrack(String entryName, void Function() register) {
    if (!_isAudio(entryName)) return;
    final stationId = _stationIdOf(entryName);
    if (stationId == null) return;
    register();
    tracksByStation.putIfAbsent(stationId, () => []).add(
          TrackRef(
            stationId: stationId,
            title: prettyTrackTitle(entryName),
            source: TrackSource.zipEntry,
            location: entryName,
          ),
        );
  }

  /// Estação do caminho, se conhecida. Aceita um nível extra de raiz
  /// (`radios/flash-fm/...`) e ignora maiúsculas (`Flash-FM/`).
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

  /// Arquivo tocável da música. No ZIP, extrai só ela para o cache,
  /// em arquivo único por extração: reusar o nome sobrescreveria o
  /// arquivo ainda em leitura ao trocar de estação rápido.
  Future<String> playablePath(TrackRef track) async {
    if (track.source == TrackSource.file) return track.location;
    final zipEntry = _zipEntriesByName[track.location];
    final tarEntry = _tarEntriesByName[track.location];
    if (zipEntry == null && tarEntry == null) {
      throw FormatException(
        'Música não encontrada no pacote: ${track.location}',
      );
    }
    final cacheDir = await getTemporaryDirectory();
    final ext = p.extension(track.location).toLowerCase();
    final stamp = '${DateTime.now().microsecondsSinceEpoch}_${_extractCounter++}';
    final destination =
        File(p.join(cacheDir.path, 'tocando_$stamp$ext'));
    if (tarEntry != null && _tarReader != null) {
      await _tarReader!.extractEntry(tarEntry, destination);
    } else {
      await _zipReader!.extractEntry(zipEntry!, destination);
    }
    _cleanOldExtracts(cacheDir, keep: destination.path);
    return destination.path;
  }

  void _cleanOldExtracts(Directory cacheDir, {required String keep}) {
    // Best-effort: o player pode ainda ter o anterior aberto.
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

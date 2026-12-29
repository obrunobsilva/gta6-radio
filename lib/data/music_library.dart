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

/// Lixo que o macOS enfia em pacote/pasta: pasta `__MACOSX`
/// e arquivos `._Nome` (resource fork) não são música.
bool _isJunkPath(List<String> parts) {
  if (parts.any((part) => part.toLowerCase() == '__macosx')) {
    return true;
  }
  return parts.isNotEmpty && parts.last.startsWith('._');
}

List<String> _partsOf(String path) => path
    .replaceAll('\\', '/')
    .split('/')
    .where((part) => part.isNotEmpty && part != '.')
    .toList();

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

  /// Caminhos relativos normalizados já vistos neste scan,
  /// para a mesma música não entrar duas vezes (duplicada no
  /// pacote, ou `Flash-FM/A.mp3` + `flash-fm/a.mp3` na pasta).
  final Set<String> _seenPaths = {};

  final Map<String, List<TrackRef>> tracksByStation = {};

  int get totalTracks =>
      tracksByStation.values.fold(0, (sum, list) => sum + list.length);

  List<TrackRef> tracksOf(String stationId) =>
      tracksByStation[stationId] ?? const [];

  /// Fecha a fonte do pacote (handle do ZIP/TAR). Chamado ao
  /// trocar de fonte no [scan] e disponível para quem descarta
  /// a biblioteca; sem isso o handle vazava a cada rescan.
  Future<void> close() async {
    final zipReader = _zipReader;
    final tarReader = _tarReader;
    _zipReader = null;
    _tarReader = null;
    _zipEntriesByName.clear();
    _tarEntriesByName.clear();
    await zipReader?.close();
    await tarReader?.close();
  }

  void dispose() {
    close().ignore();
  }

  /// Varre a fonte configurada; caminho inválido lança exceção com
  /// mensagem exibível ao usuário.
  Future<void> scan() async {
    // Trocar de fonte fecha a anterior antes de abrir a nova.
    await close();
    tracksByStation.clear();
    _seenPaths.clear();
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
    // Sanidade mínima: fonte sem nenhuma música válida é
    // erro claro, não biblioteca vazia silenciosa.
    if (totalTracks == 0) {
      throw const FormatException(
        'Nenhuma música válida encontrada nesse pacote. '
        'Confira se é o pacote de músicas certo e importe '
        'de novo.',
      );
    }
  }

  Future<void> _scanFolder(Directory root) async {
    if (!await root.exists()) {
      throw FormatException('Pasta não encontrada: ${root.path}');
    }
    await for (final entity
        in root.list(recursive: true, followLinks: false)) {
      if (entity is! File || !_isAudio(entity.path)) continue;
      final relative = p.relative(entity.path, from: root.path);
      final stationId = _stationIdOf(relative);
      if (stationId == null) continue;
      // Arquivo de 0 byte é resto de cópia interrompida,
      // não música tocável. Sumiu no meio do scan: ignora.
      int size;
      try {
        size = await entity.length();
      } catch (_) {
        continue;
      }
      if (size == 0) continue;
      if (!_markSeen(relative, stationId)) continue;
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
        _addPackageTrack(entry.name, entry.size, () {
          _tarEntriesByName[entry.name] = entry;
        });
      }
    } else {
      _zipReader = ZipStoredReader(packageFile);
      for (final entry in await _zipReader!.entries()) {
        _addPackageTrack(entry.name, entry.compressedSize, () {
          _zipEntriesByName[entry.name] = entry;
        });
      }
    }
    _sortAll();
  }

  void _addPackageTrack(
    String entryName,
    int size,
    void Function() register,
  ) {
    if (!_isAudio(entryName)) return;
    if (size == 0) return; // entrada vazia não é música
    final stationId = _stationIdOf(entryName);
    if (stationId == null) return;
    if (!_markSeen(entryName, stationId)) return;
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

  /// Registra o caminho normalizado (da estação em diante,
  /// minúsculas); false se já visto neste scan.
  bool _markSeen(String path, String stationId) {
    final parts = _partsOf(path);
    final stationIndex = parts.indexWhere(
      (part) => part.toLowerCase() == stationId,
    );
    final relative = stationIndex < 0
        ? parts.join('/')
        : parts.skip(stationIndex).join('/');
    return _seenPaths.add(relative.toLowerCase());
  }

  /// Estação do caminho, se conhecida. Aceita um nível extra de raiz
  /// (`radios/flash-fm/...`) e ignora maiúsculas (`Flash-FM/`).
  String? _stationIdOf(String relativePath) {
    final parts = _partsOf(relativePath);
    if (parts.length < 2 || _isJunkPath(parts)) return null;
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
    final stamp =
        '${DateTime.now().microsecondsSinceEpoch}_${_extractCounter++}';
    final destination =
        File(p.join(cacheDir.path, 'tocando_$stamp$ext'));
    if (tarEntry != null && _tarReader != null) {
      await _tarReader!.extractEntry(tarEntry, destination);
    } else if (zipEntry != null && _zipReader != null) {
      await _zipReader!.extractEntry(zipEntry, destination);
    } else {
      // Biblioteca fechada/trocada depois do scan.
      throw FormatException(
        'Música não encontrada no pacote: ${track.location}',
      );
    }
    _cleanOldExtracts(cacheDir, keep: destination.path);
    return destination.path;
  }

  /// Apaga extrações antigas do cache, só as com mais de
  /// 10 minutos: a recém-criada (inclusive de outra extração
  /// concorrente) e a que o player ainda pode ter aberta
  /// ficam. Antes apagava todas as outras na hora, inclusive
  /// a música que estava tocando.
  void _cleanOldExtracts(Directory cacheDir, {required String keep}) {
    final cutoff = DateTime.now().subtract(
      const Duration(minutes: 10),
    );
    cacheDir.list().listen(
      (entity) async {
        if (entity is! File || entity.path == keep) return;
        if (!p.basename(entity.path).startsWith('tocando_')) return;
        try {
          final modified = await entity.lastModified();
          if (modified.isBefore(cutoff)) await entity.delete();
        } catch (_) {
          // Best-effort: arquivo em uso some numa próxima.
        }
      },
      onError: (_) {},
    );
  }
}

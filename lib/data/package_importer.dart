import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'music_library.dart' show kAudioExtensions;
import 'package_source.dart';
import 'tar_reader.dart';
import 'zip_stored_reader.dart';

/// Importação do arquivo de data para dentro do app.
///
/// Igual aos jogos com APK + data: o `gta6-radio-data.tar` é
/// extraído para o armazenamento interno do aplicativo, uma pasta
/// por estação, e o arquivo original pode ser apagado depois —
/// nada de depender de arquivo solto que alguém exclui por engano.
///
/// A extração vai para uma pasta temporária e só vira a oficial
/// no fim: importação interrompida nunca deixa a rádio quebrada,
/// e o pacote anterior continua valendo até a troca concluir.
class PackageImporter {
  PackageImporter({
    Directory? baseDirOverride,
    Future<int?> Function()? freeBytesProvider,
  })  : _baseDirOverride = baseDirOverride,
        _freeBytesProvider = freeBytesProvider;

  final Directory? _baseDirOverride;
  final Future<int?> Function()? _freeBytesProvider;

  static const _channel = MethodChannel('gta6_radio/storage');

  /// Margem além do tamanho extraído: a pasta nova convive com a
  /// anterior até a ativação.
  static const _marginBytes = 8 * 1024 * 1024;

  /// Trava de exclusão mútua entre importação, limpeza de
  /// resto e remoção. Estática porque cada tela cria seu
  /// PackageImporter, mas as pastas são as mesmas: limpar ou
  /// remover no meio de uma importação apagaria a extração em
  /// curso (ou a oficial em troca). Quem chega com a trava
  /// ocupada: importação/remoção são recusadas com erro claro,
  /// limpeza vira no-op (é best-effort).
  static bool _busy = false;

  Future<Directory> _baseDir() async {
    final override = _baseDirOverride;
    if (override != null) return override;
    final support = await getApplicationSupportDirectory();
    return Directory(p.join(support.path, 'pacote'));
  }

  /// Pasta interna com as músicas extraídas, por estação.
  Future<Directory> internalDir() async =>
      Directory(p.join((await _baseDir()).path, 'musicas'));

  Future<Directory> _tempDir() async =>
      Directory(p.join((await _baseDir()).path, 'musicas.importando'));

  Future<Directory> _backupDir() async =>
      Directory(p.join((await _baseDir()).path, 'musicas.anterior'));

  /// Tamanho total das músicas dentro do app, ou null se o data
  /// ainda não foi importado.
  Future<int?> internalSize() async {
    final dir = await internalDir();
    if (!await dir.exists()) return null;
    var total = 0;
    var files = 0;
    await for (final entity in dir.list(recursive: true)) {
      if (entity is File) {
        total += await entity.length();
        files++;
      }
    }
    return files == 0 ? null : total;
  }

  /// Limpa resto de importação interrompida e recupera a pasta
  /// oficial se o app fechou no meio da troca. Com importação
  /// em curso, é no-op: o resto é a extração acontecendo.
  Future<void> cleanStaleTemp() async {
    if (_busy) return;
    _busy = true;
    try {
      await _cleanStaleTempLocked();
    } catch (_) {
      // Best-effort: resto órfão não afeta a rádio.
    } finally {
      _busy = false;
    }
  }

  /// Limpeza em si; quem chama já segura a trava. Backup sem
  /// pasta oficial é a biblioteca boa (app fechou no meio da
  /// troca): restaura em vez de apagar.
  Future<void> _cleanStaleTempLocked() async {
    final temp = await _tempDir();
    if (await temp.exists()) await temp.delete(recursive: true);
    final official = await internalDir();
    final backup = await _backupDir();
    if (await backup.exists()) {
      if (await official.exists()) {
        await backup.delete(recursive: true);
      } else {
        await backup.rename(official.path);
      }
    }
  }

  Future<void> removeInternal() async {
    if (_busy) {
      throw const FormatException(
        'Há uma importação em andamento. Aguarde ela terminar '
        'para remover as músicas do app.',
      );
    }
    _busy = true;
    try {
      for (final dir in [
        await internalDir(),
        await _tempDir(),
        await _backupDir(),
      ]) {
        if (await dir.exists()) await dir.delete(recursive: true);
      }
    } finally {
      _busy = false;
    }
  }

  /// Espaço livre no armazenamento interno; null se a plataforma
  /// não souber informar (a extração tenta mesmo assim e o erro
  /// de escrita é tratado).
  Future<int?> freeBytes() async {
    final provider = _freeBytesProvider;
    if (provider != null) return provider();
    try {
      return await _channel.invokeMethod<int>('freeBytes');
    } catch (_) {
      return null;
    }
  }

  /// Músicas válidas do arquivo de data (TAR sem compressão ou
  /// ZIP stored, detectado pelo conteúdo). Lança [FormatException]
  /// com mensagem exibível se o arquivo não servir.
  static Future<List<_DataEntry>> _readEntries(
    PackageSource source,
    Set<String> stationIds,
  ) async {
    if (await source.length() <= 0) {
      throw const FormatException('Arquivo não encontrado ou vazio.');
    }
    final entries = <_DataEntry>[];
    final seenPaths = <String>{};
    void consider(
      String name,
      int size,
      int method,
      Future<void> Function(File) extract,
    ) {
      if (!kAudioExtensions.contains(p.extension(name).toLowerCase())) {
        return;
      }
      // Lixo do macOS (__MACOSX, ._Nome) não é música.
      final parts = name.replaceAll('\\', '/').split('/');
      if (parts.any((part) => part.toLowerCase() == '__macosx') ||
          parts.last.startsWith('._')) {
        return;
      }
      final relative = _stationRelativePath(name, stationIds);
      if (relative == null) return;
      if (method != 0) {
        throw const FormatException(
          'O pacote está comprimido. O arquivo de data precisa ser '
          'TAR sem compressão — monte de novo com o script do kit.',
        );
      }
      // Música de 0 byte é pacote incompleto/corrompido:
      // recusar o pacote inteiro em vez de substituir a
      // biblioteca boa por uma com faixa vazia.
      if (size == 0) {
        throw FormatException(
          'O pacote tem uma música vazia (0 byte): '
          '${p.basename(name)}. Ele está incompleto ou '
          'corrompido — monte de novo com o script do kit.',
        );
      }
      // Dedupe por caminho relativo normalizado: a mesma
      // música repetida (ou só mudando maiúsculas) entra uma
      // vez, a primeira.
      final key = relative.replaceAll('\\', '/').toLowerCase();
      if (!seenPaths.add(key)) return;
      entries.add(
        _DataEntry(relativePath: relative, size: size, extract: extract),
      );
    }

    if (await TarReader.looksLikeTarSource(source)) {
      final reader = TarReader.fromSource(source);
      for (final entry in await reader.entries()) {
        consider(entry.name, entry.size, 0, (destination) async {
          await reader.extractEntry(entry, destination);
        });
      }
    } else {
      final reader = ZipStoredReader.fromSource(source);
      for (final entry in await reader.entries()) {
        consider(entry.name, entry.compressedSize, entry.method,
            (destination) async {
          await reader.extractEntry(entry, destination);
        });
      }
    }
    // Sanidade mínima: pelo menos uma música válida, senão o
    // pacote não substitui a biblioteca atual.
    if (entries.isEmpty) {
      throw const FormatException(
        'Nenhuma música de estação encontrada nesse arquivo. '
        'Confira se é o gta6-radio-data.tar montado pelo kit.',
      );
    }
    return entries;
  }

  /// Caminho dentro da pasta interna (`flash-fm/Artista - Musica.mp3`),
  /// ou null se a entrada não é de estação conhecida. Aceita um
  /// nível extra de raiz e ignora maiúsculas; `..` nunca escapa.
  static String? _stationRelativePath(String name, Set<String> stationIds) {
    final parts = name
        .replaceAll('\\', '/')
        .split('/')
        .where((part) => part.isNotEmpty && part != '.' && part != '..')
        .toList();
    if (parts.length < 2) return null;
    if (stationIds.contains(parts[0].toLowerCase())) {
      return p.joinAll([parts[0].toLowerCase(), ...parts.skip(1)]);
    }
    if (parts.length >= 3 && stationIds.contains(parts[1].toLowerCase())) {
      return p.joinAll([parts[1].toLowerCase(), ...parts.skip(2)]);
    }
    return null;
  }

  /// Extrai o arquivo de data [source] para dentro do app e
  /// retorna a pasta interna já ativada. [onProgress] recebe
  /// 0..1; [isCancelled] cancela no meio sem quebrar nada.
  Future<Directory> importPackage(
    File file, {
    required Set<String> stationIds,
    void Function(double progress)? onProgress,
    bool Function()? isCancelled,
  }) async {
    final source = FilePackageSource(file);
    try {
      return await importPackageSource(
        source,
        stationIds: stationIds,
        onProgress: onProgress,
        isCancelled: isCancelled,
      );
    } finally {
      await source.close();
    }
  }

  /// Mesmo caminho, lendo de qualquer fonte: arquivo do aparelho
  /// ou documento do seletor do sistema, sem copiar o pacote
  /// inteiro antes de extrair.
  Future<Directory> importPackageSource(
    PackageSource source, {
    required Set<String> stationIds,
    void Function(double progress)? onProgress,
    bool Function()? isCancelled,
  }) async {
    // Trava checada e tomada antes de qualquer await: corpo
    // de função async roda síncrono até o primeiro await,
    // então dois imports simultâneos não passam juntos.
    if (_busy) {
      throw const FormatException(
        'Já há uma importação em andamento. Aguarde ela '
        'terminar para importar outro pacote.',
      );
    }
    _busy = true;
    try {
      return await _importLocked(
        source,
        stationIds: stationIds,
        onProgress: onProgress,
        isCancelled: isCancelled,
      );
    } catch (error) {
      // Disco cheio em qualquer etapa vira mensagem clara,
      // não FileSystemException com errno cru.
      if (isNoSpaceLeft(error)) {
        throw const FormatException(noSpaceLeftMessage);
      }
      rethrow;
    } finally {
      _busy = false;
    }
  }

  Future<Directory> _importLocked(
    PackageSource source, {
    required Set<String> stationIds,
    void Function(double progress)? onProgress,
    bool Function()? isCancelled,
  }) async {
    // Resto de importação anterior sai ANTES da checagem de
    // espaço: temp/backup órfãos ocupam justamente o espaço
    // que a checagem diria faltar. Backup sem oficial é
    // restaurado (biblioteca boa), não apagado.
    await _cleanStaleTempLocked();

    // Valida antes de extrair ~4 GB à toa.
    final entries = await _readEntries(source, stationIds);
    final total = entries.fold<int>(0, (sum, entry) => sum + entry.size);

    final free = await freeBytes();
    if (free != null && free < total + _marginBytes) {
      throw FormatException(
        'Espaço insuficiente: a extração precisa de '
        '${formatBytes(total)} livres (além do próprio .tar) e só há '
        '${formatBytes(free)} livres no aparelho. Apague cópias do '
        '.tar ou libere espaço e tente de novo.',
      );
    }

    final base = await _baseDir();
    await base.create(recursive: true);
    final temp = await _tempDir();
    if (await temp.exists()) await temp.delete(recursive: true);
    await temp.create(recursive: true);

    try {
      var extracted = 0;
      var lastPercent = -1;
      for (final entry in entries) {
        if (isCancelled?.call() ?? false) {
          throw const FormatException('Importação cancelada.');
        }
        final destination = File(p.join(temp.path, entry.relativePath));
        await destination.parent.create(recursive: true);
        await entry.extract(destination);
        if (await destination.length() != entry.size) {
          throw const FormatException(
            'Uma música saiu incompleta na extração. '
            'Tente importar de novo.',
          );
        }
        extracted += entry.size;
        final percent = total == 0 ? 100 : (extracted * 100) ~/ total;
        if (percent != lastPercent) {
          lastPercent = percent;
          onProgress?.call(total == 0 ? 1 : extracted / total);
        }
      }
    } catch (_) {
      if (await temp.exists()) await temp.delete(recursive: true);
      rethrow;
    }

    await _activate(temp, await internalDir());
    onProgress?.call(1);
    return internalDir();
  }

  /// Troca a pasta oficial pela recém-extraída, restaurando a
  /// anterior se algo falhar no meio da troca.
  Future<void> _activate(Directory temp, Directory official) async {
    final backup = await _backupDir();
    if (await backup.exists()) await backup.delete(recursive: true);
    final hadPrevious = await official.exists();
    if (hadPrevious) await official.rename(backup.path);
    try {
      await temp.rename(official.path);
    } catch (_) {
      if (hadPrevious && await backup.exists()) {
        await backup.rename(official.path);
      }
      rethrow;
    }
    if (await backup.exists()) await backup.delete(recursive: true);
  }
}

class _DataEntry {
  const _DataEntry({
    required this.relativePath,
    required this.size,
    required this.extract,
  });

  final String relativePath;
  final int size;
  final Future<void> Function(File destination) extract;
}

/// Tamanho legível: 850 MB, 4,1 GB (vírgula, padrão daqui).
String formatBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  const units = ['KB', 'MB', 'GB', 'TB'];
  var value = bytes / 1024;
  var unit = 0;
  while (value >= 1024 && unit < units.length - 1) {
    value /= 1024;
    unit++;
  }
  final text = value >= 100
      ? value.toStringAsFixed(0)
      : value.toStringAsFixed(1).replaceAll('.', ',');
  return '$text ${units[unit]}';
}

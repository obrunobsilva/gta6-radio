import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:gta6_radio/data/package_importer.dart';
import 'package:gta6_radio/data/package_source.dart';
import 'package:gta6_radio/data/tar_reader.dart';
import 'package:path/path.dart' as p;

/// CRC32 bit a bit, independente da tabela do leitor.
int crc32Of(List<int> bytes) {
  var crc = 0xFFFFFFFF;
  for (final byte in bytes) {
    crc ^= byte;
    for (var k = 0; k < 8; k++) {
      crc = (crc & 1) != 0 ? 0xEDB88320 ^ (crc >> 1) : crc >> 1;
    }
  }
  return crc ^ 0xFFFFFFFF;
}

/// ZIP stored mínimo, com CRC32 de verdade (o leitor confere).
List<int> buildStoredZip(Map<String, List<int>> files) {
  final out = BytesBuilder();
  final central = BytesBuilder();
  for (final entry in files.entries) {
    final name = utf8.encode(entry.key);
    final offset = out.length;
    final local = ByteData(30)
      ..setUint32(0, 0x04034b50, Endian.little)
      ..setUint16(4, 20, Endian.little)
      ..setUint32(14, crc32Of(entry.value), Endian.little)
      ..setUint32(18, entry.value.length, Endian.little)
      ..setUint32(22, entry.value.length, Endian.little)
      ..setUint16(26, name.length, Endian.little);
    out
      ..add(local.buffer.asUint8List())
      ..add(name)
      ..add(entry.value);
    final header = ByteData(46)
      ..setUint32(0, 0x02014b50, Endian.little)
      ..setUint16(4, 20, Endian.little)
      ..setUint16(6, 20, Endian.little)
      ..setUint32(16, crc32Of(entry.value), Endian.little)
      ..setUint32(20, entry.value.length, Endian.little)
      ..setUint32(24, entry.value.length, Endian.little)
      ..setUint16(28, name.length, Endian.little)
      ..setUint32(42, offset, Endian.little);
    central
      ..add(header.buffer.asUint8List())
      ..add(name);
  }
  final centralOffset = out.length;
  out.add(central.toBytes());
  final eocd = ByteData(22)
    ..setUint32(0, 0x06054b50, Endian.little)
    ..setUint16(8, files.length, Endian.little)
    ..setUint16(10, files.length, Endian.little)
    ..setUint32(12, central.length, Endian.little)
    ..setUint32(16, centralOffset, Endian.little);
  out.add(eocd.buffer.asUint8List());
  return out.toBytes();
}

/// TAR ustar mínimo, sem compressão.
List<int> buildTar(Map<String, List<int>> files) {
  final out = BytesBuilder();
  for (final entry in files.entries) {
    final header = Uint8List(512);
    void put(int start, String text) {
      final bytes = utf8.encode(text);
      header.setRange(start, start + bytes.length, bytes);
    }

    put(0, entry.key);
    put(124, entry.value.length.toRadixString(8).padLeft(11, '0'));
    header[156] = 0x30; // '0' arquivo comum
    put(257, 'ustar');
    // Checksum: soma com o campo como espaços.
    for (var i = 148; i < 156; i++) {
      header[i] = 0x20;
    }
    var sum = 0;
    for (final byte in header) {
      sum += byte;
    }
    put(148, sum.toRadixString(8).padLeft(6, '0'));
    out
      ..add(header)
      ..add(entry.value);
    final padding = (512 - entry.value.length % 512) % 512;
    out.add(Uint8List(padding));
  }
  out.add(Uint8List(1024));
  return out.toBytes();
}

void main() {
  late Directory tempDir;
  late Directory baseDir;
  const stations = {'flash-fm', 'vcrr'};

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('gta6_import_test');
    baseDir = Directory(p.join(tempDir.path, 'interno'));
  });

  tearDown(() async {
    if (await tempDir.exists()) await tempDir.delete(recursive: true);
  });

  Future<File> writeSource(String name, List<int> bytes) async {
    final file = File(p.join(tempDir.path, name));
    await file.writeAsBytes(bytes);
    return file;
  }

  final zipBytes = buildStoredZip({
    'flash-fm/Artista - Musica.mp3': List.filled(2048, 7),
    'vcrr/Outra - Faixa.mp3': List.filled(1024, 9),
  });

  test('formatBytes usa vírgula e unidade certa', () {
    expect(formatBytes(512), '512 B');
    expect(formatBytes(850 * 1024 * 1024), '850 MB');
    expect(formatBytes(4400 * 1024 * 1024), '4,3 GB');
  });

  test('importa ZIP, extrai para dentro e reporta progresso', () async {
    final source = await writeSource('radios.zip', zipBytes);
    final importer = PackageImporter(
      baseDirOverride: baseDir,
      freeBytesProvider: () async => 10 * 1024 * 1024 * 1024,
    );
    final progress = <double>[];
    final internal = await importer.importPackage(
      source,
      stationIds: stations,
      onProgress: progress.add,
    );
    expect(p.basename(internal.path), 'musicas');
    // Músicas extraídas em pastas por estação, dentro do app.
    final track = File(
      p.join(internal.path, 'flash-fm', 'Artista - Musica.mp3'),
    );
    expect(await track.length(), 2048);
    expect(await importer.internalSize(), 2048 + 1024);
    expect(progress.last, 1);
  });

  test('extrai o data .tar e aceita ZIP renomeado para .tar', () async {
    final tarBytes = buildTar({
      'flash-fm/Artista - Musica.mp3': List.filled(3000, 3),
    });
    final importer = PackageImporter(
      baseDirOverride: baseDir,
      freeBytesProvider: () async => 10 * 1024 * 1024 * 1024,
    );
    final tarSource = await writeSource('gta6-radio-data.tar', tarBytes);
    expect(await TarReader.looksLikeTar(tarSource), isTrue);
    final internal = await importer.importPackage(
      tarSource,
      stationIds: stations,
    );
    final track = File(
      p.join(internal.path, 'flash-fm', 'Artista - Musica.mp3'),
    );
    expect(await track.length(), 3000);

    // ZIP com extensão .tar: detectado pelo conteúdo, extrai igual
    // e substitui as músicas anteriores.
    final renamed = await writeSource('pacote.tar', zipBytes);
    expect(await TarReader.looksLikeTar(renamed), isFalse);
    await importer.importPackage(renamed, stationIds: stations);
    expect(await track.length(), 2048);
    expect(await importer.internalSize(), 2048 + 1024);
  });

  test('arquivo inválido é recusado antes de copiar', () async {
    final source = await writeSource('lixo.zip', List.filled(5000, 1));
    final importer = PackageImporter(baseDirOverride: baseDir);
    await expectLater(
      importer.importPackage(source, stationIds: stations),
      throwsA(isA<FormatException>()),
    );
    expect(await importer.internalSize(), isNull);
  });

  test('sem espaço livre, não copia nada', () async {
    final source = await writeSource('radios.zip', zipBytes);
    final importer = PackageImporter(
      baseDirOverride: baseDir,
      freeBytesProvider: () async => 1024,
    );
    await expectLater(
      importer.importPackage(source, stationIds: stations),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'message',
          contains('Espaço insuficiente'),
        ),
      ),
    );
    expect(await importer.internalSize(), isNull);
  });

  test('cancelar no meio mantém o pacote anterior intacto', () async {
    final importer = PackageImporter(
      baseDirOverride: baseDir,
      freeBytesProvider: () async => 10 * 1024 * 1024 * 1024,
    );
    final first = await writeSource('radios.zip', zipBytes);
    await importer.importPackage(first, stationIds: stations);
    final bigBytes = buildStoredZip({
      'flash-fm/Grande - Faixa.mp3': List.filled(2 * 1024 * 1024, 5),
    });
    final second = await writeSource('novo.zip', bigBytes);
    await expectLater(
      importer.importPackage(
        second,
        stationIds: stations,
        isCancelled: () => true,
      ),
      throwsA(isA<FormatException>()),
    );
    expect(await importer.internalSize(), 2048 + 1024);
    expect(
      await Directory(p.join(baseDir.path, 'musicas.importando')).exists(),
      isFalse,
    );
  });

  test('importa de fonte por offset, sem arquivo local', () async {
    // Mesmo caminho do documento do seletor do sistema: leitura
    // aleatória por offset, sem caminho no aparelho.
    final tarBytes = buildTar({
      'flash-fm/Artista - Musica.mp3': List.filled(3000, 3),
    });
    final importer = PackageImporter(
      baseDirOverride: baseDir,
      freeBytesProvider: () async => 10 * 1024 * 1024 * 1024,
    );
    final internal = await importer.importPackageSource(
      _MemorySource(Uint8List.fromList(tarBytes)),
      stationIds: stations,
    );
    final track = File(
      p.join(internal.path, 'flash-fm', 'Artista - Musica.mp3'),
    );
    expect(await track.length(), 3000);
  });

  test('remover apaga as músicas de dentro do app', () async {
    final importer = PackageImporter(
      baseDirOverride: baseDir,
      freeBytesProvider: () async => 10 * 1024 * 1024 * 1024,
    );
    final source = await writeSource('radios.zip', zipBytes);
    await importer.importPackage(source, stationIds: stations);
    await importer.removeInternal();
    expect(await importer.internalSize(), isNull);
  });

  test('música de 0 byte recusa o pacote e mantém o anterior',
      () async {
    final importer = PackageImporter(
      baseDirOverride: baseDir,
      freeBytesProvider: () async => 10 * 1024 * 1024 * 1024,
    );
    final good = await writeSource('bom.zip', zipBytes);
    await importer.importPackage(good, stationIds: stations);
    final broken = await writeSource(
      'quebrado.tar',
      buildTar({
        'flash-fm/Vazia - Faixa.mp3': const [],
        'vcrr/Outra - Faixa.mp3': List.filled(1024, 9),
      }),
    );
    await expectLater(
      importer.importPackage(broken, stationIds: stations),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'message',
          contains('0 byte'),
        ),
      ),
    );
    // Biblioteca boa continua valendo.
    expect(await importer.internalSize(), 2048 + 1024);
  });

  test('dedupe por caminho normalizado e lixo do macOS fora',
      () async {
    final importer = PackageImporter(
      baseDirOverride: baseDir,
      freeBytesProvider: () async => 10 * 1024 * 1024 * 1024,
    );
    final source = await writeSource(
      'dup.tar',
      buildTar({
        'flash-fm/Artista - Musica.mp3': List.filled(100, 1),
        // Mesma música, só muda maiúsculas: entra uma vez.
        'FLASH-FM/artista - musica.mp3': List.filled(200, 2),
        '__MACOSX/flash-fm/._Artista - Musica.mp3':
            List.filled(50, 3),
        'flash-fm/._Outra.mp3': List.filled(50, 4),
        'vcrr/Outra - Faixa.mp3': List.filled(300, 5),
      }),
    );
    final internal = await importer.importPackage(
      source,
      stationIds: stations,
    );
    expect(await importer.internalSize(), 100 + 300);
    final kept = File(
      p.join(internal.path, 'flash-fm', 'Artista - Musica.mp3'),
    );
    expect(await kept.length(), 100); // a primeira vence
  });

  test('limpa temp/backup antes de checar o espaço', () async {
    final importer = PackageImporter(
      baseDirOverride: baseDir,
      freeBytesProvider: () async => 10 * 1024 * 1024 * 1024,
    );
    final good = await writeSource('bom.zip', zipBytes);
    await importer.importPackage(good, stationIds: stations);
    // Resto órfão ocupando espaço.
    for (final name in ['musicas.importando', 'musicas.anterior']) {
      final junk = File(p.join(baseDir.path, name, 'lixo.bin'));
      await junk.create(recursive: true);
      await junk.writeAsBytes(List.filled(4096, 0));
    }
    var cleanAtCheck = false;
    final checking = PackageImporter(
      baseDirOverride: baseDir,
      freeBytesProvider: () async {
        cleanAtCheck =
            !Directory(p.join(baseDir.path, 'musicas.importando'))
                    .existsSync() &&
                !Directory(p.join(baseDir.path, 'musicas.anterior'))
                    .existsSync();
        return 10 * 1024 * 1024 * 1024;
      },
    );
    await checking.importPackage(good, stationIds: stations);
    expect(cleanAtCheck, isTrue);
  });

  test('segundo import concorrente é recusado; clean é no-op',
      () async {
    final importer = PackageImporter(
      baseDirOverride: baseDir,
      freeBytesProvider: () async => 10 * 1024 * 1024 * 1024,
    );
    final tarBytes = buildTar({
      'flash-fm/Artista - Musica.mp3': List.filled(3000, 3),
    });
    final gate = Completer<void>();
    final slow = _GatedSource(
      Uint8List.fromList(tarBytes),
      gate.future,
    );
    final first = importer.importPackageSource(
      slow,
      stationIds: stations,
    );
    // Trava ocupada: outro import e remoção são recusados,
    // limpeza não apaga a extração em curso (no-op).
    await expectLater(
      importer.importPackageSource(
        _MemorySource(Uint8List.fromList(tarBytes)),
        stationIds: stations,
      ),
      throwsA(isA<FormatException>()),
    );
    await expectLater(
      importer.removeInternal(),
      throwsA(isA<FormatException>()),
    );
    await importer.cleanStaleTemp();
    gate.complete();
    final internal = await first;
    expect(
      await File(
        p.join(internal.path, 'flash-fm', 'Artista - Musica.mp3'),
      ).length(),
      3000,
    );
    // Trava liberada no fim: remover volta a funcionar.
    await importer.removeInternal();
    expect(await importer.internalSize(), isNull);
  });

  test('ENOSPC é reconhecido pelo errno 28', () {
    const error = FileSystemException(
      'write failed',
      '/tmp/x',
      OSError('No space left on device', 28),
    );
    expect(isNoSpaceLeft(error), isTrue);
    expect(isNoSpaceLeft(const FormatException('x')), isFalse);
  });
}

class _MemorySource implements PackageSource {
  _MemorySource(this.bytes);

  final Uint8List bytes;

  @override
  String get displayName => 'gta6-radio-data.tar';

  @override
  Future<int> length() async => bytes.length;

  @override
  Future<Uint8List> readAt(int offset, int count) async {
    if (offset >= bytes.length) return Uint8List(0);
    final end = offset + count > bytes.length ? bytes.length : offset + count;
    return Uint8List.sublistView(bytes, offset, end);
  }

  @override
  Future<void> close() async {}
}

/// Fonte que segura a primeira leitura até o teste liberar:
/// mantém a importação "em curso" de forma determinística.
class _GatedSource extends _MemorySource {
  _GatedSource(super.bytes, this.gate);

  final Future<void> gate;
  bool _waited = false;

  @override
  Future<Uint8List> readAt(int offset, int count) async {
    if (!_waited) {
      _waited = true;
      await gate;
    }
    return super.readAt(offset, count);
  }
}

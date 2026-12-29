import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:gta6_radio/data/zip_stored_reader.dart';

import 'temp_cleanup.dart';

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

/// ZIP stored mínimo em memória, com CRC32 de verdade.
Uint8List buildStoredZip(Map<String, List<int>> files) {
  final out = BytesBuilder();
  final central = BytesBuilder();
  for (final entry in files.entries) {
    final name = utf8.encode(entry.key);
    final localOffset = out.length;
    final local = ByteData(30);
    local.setUint32(0, 0x04034b50, Endian.little);
    local.setUint16(4, 20, Endian.little);
    local.setUint16(8, 0, Endian.little); // stored
    local.setUint32(14, crc32Of(entry.value), Endian.little);
    local.setUint32(18, entry.value.length, Endian.little);
    local.setUint32(22, entry.value.length, Endian.little);
    local.setUint16(26, name.length, Endian.little);
    out.add(local.buffer.asUint8List());
    out.add(name);
    out.add(entry.value);

    final header = ByteData(46);
    header.setUint32(0, 0x02014b50, Endian.little);
    header.setUint16(10, 0, Endian.little); // stored
    header.setUint32(16, crc32Of(entry.value), Endian.little);
    header.setUint32(20, entry.value.length, Endian.little);
    header.setUint32(24, entry.value.length, Endian.little);
    header.setUint16(28, name.length, Endian.little);
    header.setUint32(42, localOffset, Endian.little);
    central.add(header.buffer.asUint8List());
    central.add(name);
  }
  final centralBytes = central.toBytes();
  final centralOffset = out.length;
  out.add(centralBytes);
  final eocd = ByteData(22);
  eocd.setUint32(0, 0x06054b50, Endian.little);
  eocd.setUint16(8, files.length, Endian.little);
  eocd.setUint16(10, files.length, Endian.little);
  eocd.setUint32(12, centralBytes.length, Endian.little);
  eocd.setUint32(16, centralOffset, Endian.little);
  out.add(eocd.buffer.asUint8List());
  return out.toBytes();
}

void main() {
  group('ZipStoredReader', () {
    late Directory tempDir;
    final readers = <ZipStoredReader>[];

    // Reader mantém o arquivo aberto: registrar para fechar
    // no tearDown, senão o Windows recusa apagar a pasta.
    ZipStoredReader readerFor(File file) {
      final reader = ZipStoredReader(file);
      readers.add(reader);
      return reader;
    }

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('gta6_radio_test');
    });

    tearDown(() async {
      for (final reader in readers) {
        await reader.close();
      }
      readers.clear();
      await deleteTempDir(tempDir);
    });

    test('lista entradas e extrai uma música sem extrair o pacote', () async {
      final songA = List<int>.generate(1000, (i) => i % 251);
      final songB = List<int>.generate(500, (i) => 255 - (i % 251));
      final zipFile = File('${tempDir.path}/radios.zip');
      await zipFile.writeAsBytes(
        buildStoredZip({
          'flash-fm/Artista - A.mp3': songA,
          'emotion-98-3/Artista - B.mp3': songB,
        }),
      );

      final reader = readerFor(zipFile);
      final entries = await reader.entries();
      expect(entries.map((e) => e.name), [
        'flash-fm/Artista - A.mp3',
        'emotion-98-3/Artista - B.mp3',
      ]);

      final extracted = await reader.extractEntry(
        entries.first,
        File('${tempDir.path}/tocando.mp3'),
      );
      expect(await extracted.readAsBytes(), songA);
    });

    test('nome com acento (UTF-8) não vira lixo', () async {
      final zipFile = File('${tempDir.path}/radios.zip');
      await zipFile.writeAsBytes(
        buildStoredZip({'flash-fm/Artista - Música Açaí.mp3': [1, 2, 3]}),
      );
      final entries = await readerFor(zipFile).entries();
      expect(entries.single.name, 'flash-fm/Artista - Música Açaí.mp3');
    });

    test('recusa entrada comprimida com erro claro', () async {
      final zipFile = File('${tempDir.path}/radios.zip');
      final bytes = buildStoredZip({'flash-fm/A.mp3': [1, 2, 3]});
      final data = ByteData.sublistView(bytes);
      final centralStart = bytes.length - 22 - 46 - 'flash-fm/A.mp3'.length;
      data.setUint16(centralStart + 10, 8, Endian.little);
      await zipFile.writeAsBytes(bytes);

      final reader = readerFor(zipFile);
      final entries = await reader.entries();
      expect(
        () => reader.extractEntry(
          entries.first,
          File('${tempDir.path}/x.mp3'),
        ),
        throwsFormatException,
      );
    });

    test('CRC errado na extração é erro, não música corrompida',
        () async {
      final song = List<int>.generate(5000, (i) => i % 251);
      final bytes = buildStoredZip({'flash-fm/A.mp3': song});
      // Corrompe um byte dos dados sem mexer no índice.
      bytes[30 + 'flash-fm/A.mp3'.length + 100] ^= 0xFF;
      final zipFile = File('${tempDir.path}/radios.zip');
      await zipFile.writeAsBytes(bytes);
      final reader = readerFor(zipFile);
      final entries = await reader.entries();
      final destination = File('${tempDir.path}/x.mp3');
      await expectLater(
        reader.extractEntry(entries.first, destination),
        throwsFormatException,
      );
      // Extração corrompida não fica para trás.
      expect(await destination.exists(), isFalse);
    });

    test('assinatura central errada não vira lista parcial',
        () async {
      final bytes = buildStoredZip({
        'flash-fm/A.mp3': [1, 2, 3],
        'vcrr/B.mp3': [4, 5, 6],
      });
      final data = ByteData.sublistView(bytes);
      final centralSize = data.getUint32(
        bytes.length - 22 + 12,
        Endian.little,
      );
      final centralStart = bytes.length - 22 - centralSize;
      final secondCentral =
          centralStart + 46 + 'flash-fm/A.mp3'.length;
      data.setUint32(secondCentral, 0xDEADBEEF, Endian.little);
      final zipFile = File('${tempDir.path}/radios.zip');
      await zipFile.writeAsBytes(bytes);
      await expectLater(
        readerFor(zipFile).entries(),
        throwsFormatException,
      );
    });

    test('totalEntries maior que o parseado é erro', () async {
      // Nomes longos para a coerência (46 bytes/entrada) não
      // ser quem barra: quem barra é parseadas != total.
      final longName = 'flash-fm/${'A' * 60}.mp3';
      final bytes = buildStoredZip({
        longName: [1, 2, 3],
        'vcrr/${'B' * 60}.mp3': [4, 5, 6],
      });
      final data = ByteData.sublistView(bytes);
      data.setUint16(bytes.length - 22 + 8, 3, Endian.little);
      data.setUint16(bytes.length - 22 + 10, 3, Endian.little);
      final zipFile = File('${tempDir.path}/radios.zip');
      await zipFile.writeAsBytes(bytes);
      await expectLater(
        readerFor(zipFile).entries(),
        throwsFormatException,
      );
    });

    test('EOCD com commentLength mentiroso é recusado', () async {
      final bytes = buildStoredZip({
        'flash-fm/A.mp3': [1, 2, 3],
      });
      final data = ByteData.sublistView(bytes);
      // Declara comentário de 5 bytes que não existe.
      data.setUint16(bytes.length - 22 + 20, 5, Endian.little);
      final zipFile = File('${tempDir.path}/radios.zip');
      await zipFile.writeAsBytes(bytes);
      await expectLater(
        readerFor(zipFile).entries(),
        throwsFormatException,
      );
    });

    test('EOCD com comentário de verdade continua válido',
        () async {
      final base = buildStoredZip({
        'flash-fm/A.mp3': [1, 2, 3],
      });
      final comment = utf8.encode('oi');
      final bytes = Uint8List.fromList([...base, ...comment]);
      final data = ByteData.sublistView(bytes);
      data.setUint16(
        base.length - 22 + 20,
        comment.length,
        Endian.little,
      );
      final zipFile = File('${tempDir.path}/radios.zip');
      await zipFile.writeAsBytes(bytes);
      final entries = await readerFor(zipFile).entries();
      expect(entries.single.name, 'flash-fm/A.mp3');
    });

    test('diretório central gigante é recusado sem ler tudo',
        () async {
      final bytes = buildStoredZip({
        'flash-fm/A.mp3': [1, 2, 3],
      });
      final data = ByteData.sublistView(bytes);
      data.setUint32(
        bytes.length - 22 + 12,
        100 * 1024 * 1024,
        Endian.little,
      );
      final zipFile = File('${tempDir.path}/radios.zip');
      await zipFile.writeAsBytes(bytes);
      await expectLater(
        readerFor(zipFile).entries(),
        throwsFormatException,
      );
    });

    test('extra ZIP64 truncado vira FormatException', () async {
      final base = buildStoredZip({
        'flash-fm/A.mp3': [1, 2, 3],
      });
      // Insere extra ZIP64 curto demais antes do EOCD e marca
      // o tamanho comprimido como sentinela ZIP64.
      final extra = ByteData(8)
        ..setUint16(0, 0x0001, Endian.little)
        ..setUint16(2, 4, Endian.little); // só 4 dos 8 bytes
      final bytes = Uint8List.fromList([
        ...base.sublist(0, base.length - 22),
        ...extra.buffer.asUint8List(),
        ...base.sublist(base.length - 22),
      ]);
      final data = ByteData.sublistView(bytes);
      final centralStart =
          bytes.length - 22 - 8 - 46 - 'flash-fm/A.mp3'.length;
      data.setUint32(centralStart + 20, 0xFFFFFFFF, Endian.little);
      data.setUint16(centralStart + 30, 8, Endian.little);
      final eocdStart = bytes.length - 22;
      final centralSize = data.getUint32(eocdStart + 12, Endian.little);
      data.setUint32(eocdStart + 12, centralSize + 8, Endian.little);
      final zipFile = File('${tempDir.path}/radios.zip');
      await zipFile.writeAsBytes(bytes);
      await expectLater(
        readerFor(zipFile).entries(),
        throwsFormatException,
      );
    });
  });
}

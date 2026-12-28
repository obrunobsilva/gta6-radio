import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:gta6_radio/data/zip_stored_reader.dart';

/// Monta um ZIP stored mínimo em memória (sem compressão, sem CRC real:
/// o leitor não valida CRC, igual ao uso no app).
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
    local.setUint32(18, entry.value.length, Endian.little);
    local.setUint32(22, entry.value.length, Endian.little);
    local.setUint16(26, name.length, Endian.little);
    out.add(local.buffer.asUint8List());
    out.add(name);
    out.add(entry.value);

    final header = ByteData(46);
    header.setUint32(0, 0x02014b50, Endian.little);
    header.setUint16(10, 0, Endian.little); // stored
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

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('gta6_radio_test');
    });

    tearDown(() async {
      await tempDir.delete(recursive: true);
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

      final reader = ZipStoredReader(zipFile);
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
      final entries = await ZipStoredReader(zipFile).entries();
      expect(entries.single.name, 'flash-fm/Artista - Música Açaí.mp3');
    });

    test('recusa entrada comprimida com erro claro', () async {
      final zipFile = File('${tempDir.path}/radios.zip');
      final bytes = buildStoredZip({'flash-fm/A.mp3': [1, 2, 3]});
      // Marca o método como deflate (8) no cabeçalho central.
      final data = ByteData.sublistView(bytes);
      final centralStart = bytes.length - 22 - 46 - 'flash-fm/A.mp3'.length;
      data.setUint16(centralStart + 10, 8, Endian.little);
      await zipFile.writeAsBytes(bytes);

      final reader = ZipStoredReader(zipFile);
      final entries = await reader.entries();
      expect(
        () => reader.extractEntry(
          entries.first,
          File('${tempDir.path}/x.mp3'),
        ),
        throwsFormatException,
      );
    });
  });
}

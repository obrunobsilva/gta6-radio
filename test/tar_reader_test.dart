import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:gta6_radio/data/tar_reader.dart';

import 'temp_cleanup.dart';

/// Cabeçalho TAR ustar de 512 bytes com checksum válido.
Uint8List tarHeader(String name, int size, int type) {
  final header = Uint8List(512);
  void put(int start, String text) {
    final bytes = utf8.encode(text);
    header.setRange(start, start + bytes.length, bytes);
  }

  put(0, name);
  put(124, size.toRadixString(8).padLeft(11, '0'));
  header[156] = type;
  put(257, 'ustar');
  for (var i = 148; i < 156; i++) {
    header[i] = 0x20;
  }
  var sum = 0;
  for (final byte in header) {
    sum += byte;
  }
  put(148, sum.toRadixString(8).padLeft(6, '0'));
  return header;
}

List<int> buildTar(Map<String, List<int>> files) {
  final out = BytesBuilder();
  for (final entry in files.entries) {
    out
      ..add(tarHeader(entry.key, entry.value.length, 0x30))
      ..add(entry.value);
    final padding = (512 - entry.value.length % 512) % 512;
    out.add(Uint8List(padding));
  }
  out.add(Uint8List(1024));
  return out.toBytes();
}

void main() {
  late Directory tempDir;
  final readers = <TarReader>[];

  // Reader mantém o arquivo aberto: registrar para fechar
  // no tearDown, senão o Windows recusa apagar a pasta.
  TarReader readerFor(File file) {
    final reader = TarReader(file);
    readers.add(reader);
    return reader;
  }

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('gta6_tar_test');
  });

  tearDown(() async {
    for (final reader in readers) {
      await reader.close();
    }
    readers.clear();
    await deleteTempDir(tempDir);
  });

  Future<File> writeTar(List<int> bytes) async {
    final file = File('${tempDir.path}/pacote.tar');
    await file.writeAsBytes(bytes);
    return file;
  }

  test('lista e extrai entrada válida', () async {
    final file = await writeTar(
      buildTar({
        'flash-fm/A.mp3': List.filled(1000, 7),
      }),
    );
    final reader = readerFor(file);
    final entries = await reader.entries();
    expect(entries.single.name, 'flash-fm/A.mp3');
    final extracted = await reader.extractEntry(
      entries.single,
      File('${tempDir.path}/x.mp3'),
    );
    expect(await extracted.length(), 1000);
    await reader.close();
  });

  test('checksum de cabeçalho errado é erro', () async {
    final bytes = Uint8List.fromList(
      buildTar({
        'flash-fm/A.mp3': [1, 2, 3],
        'vcrr/B.mp3': [4, 5, 6],
      }),
    );
    // Corrompe o nome no segundo cabeçalho (offset 1024):
    // o checksum dele deixa de conferir.
    bytes[1024] ^= 0xFF;
    final file = await writeTar(bytes);
    await expectLater(
      readerFor(file).entries(),
      throwsFormatException,
    );
  });

  test('resíduo não-zero depois dos blocos de fim é truncado',
      () async {
    final bytes = [
      ...buildTar({
        'flash-fm/A.mp3': [1, 2, 3],
      }),
      ...utf8.encode('lixo'),
    ];
    final file = await writeTar(bytes);
    await expectLater(
      readerFor(file).entries(),
      throwsFormatException,
    );
  });

  test('padding zero extra no fim continua válido', () async {
    final bytes = [
      ...buildTar({
        'flash-fm/A.mp3': [1, 2, 3],
      }),
      ...Uint8List(10240),
    ];
    final file = await writeTar(bytes);
    final entries = await readerFor(file).entries();
    expect(entries.single.name, 'flash-fm/A.mp3');
  });

  test('resíduo parcial não-zero sem blocos de fim é erro',
      () async {
    final full = buildTar({
      'flash-fm/A.mp3': List.filled(100, 1),
    });
    // Corta os blocos de fim e deixa só 10 bytes de lixo
    // depois do padding da entrada.
    final bytes = [
      ...full.sublist(0, 1024),
      ...utf8.encode('0123456789'),
    ];
    final file = await writeTar(bytes);
    await expectLater(
      readerFor(file).entries(),
      throwsFormatException,
    );
  });

  test('nome longo GNU acima de 1 MB é recusado', () async {
    final out = BytesBuilder()
      ..add(tarHeader('./@LongLink', 1024 * 1024 + 1, 0x4C))
      ..add(Uint8List(1024 * 1024 + 1));
    const padding = (512 - (1024 * 1024 + 1) % 512) % 512;
    out
      ..add(Uint8List(padding))
      ..add(tarHeader('flash-fm/A.mp3', 3, 0x30))
      ..add([1, 2, 3])
      ..add(Uint8List(509))
      ..add(Uint8List(1024));
    final file = await writeTar(out.toBytes());
    await expectLater(
      readerFor(file).entries(),
      throwsFormatException,
    );
  });

  test('cabeçalho pax acima de 1 MB é recusado', () async {
    final out = BytesBuilder()
      ..add(tarHeader('pax_header', 1024 * 1024 + 1, 0x78))
      ..add(Uint8List(1024 * 1024 + 1));
    const padding = (512 - (1024 * 1024 + 1) % 512) % 512;
    out
      ..add(Uint8List(padding))
      ..add(Uint8List(1024));
    final file = await writeTar(out.toBytes());
    await expectLater(
      readerFor(file).entries(),
      throwsFormatException,
    );
  });
}

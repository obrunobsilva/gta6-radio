import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:gta6_radio/data/music_library.dart';
import 'package:gta6_radio/domain/models/app_settings.dart';
import 'package:path/path.dart' as p;

import 'temp_cleanup.dart';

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
    header[156] = 0x30;
    put(257, 'ustar');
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
  const stations = {'flash-fm', 'vcrr'};
  final libraries = <MusicLibrary>[];

  // Biblioteca de pacote mantém o arquivo aberto: registrar
  // para fechar no tearDown, senão o Windows recusa apagar
  // a pasta temporária.
  MusicLibrary trackLibrary(MusicLibrary library) {
    libraries.add(library);
    return library;
  }

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('gta6_lib_test');
  });

  tearDown(() async {
    for (final library in libraries) {
      await library.close();
    }
    libraries.clear();
    await deleteTempDir(tempDir);
  });

  Future<void> writeTrack(String relative, int size) async {
    final file = File(p.join(tempDir.path, relative));
    await file.create(recursive: true);
    await file.writeAsBytes(List.filled(size, 1));
  }

  MusicLibrary folderLibrary() => trackLibrary(
        MusicLibrary(
          settings: AppSettings(
            sourceType: MusicSourceType.folder,
            sourcePath: tempDir.path,
          ),
          stationIds: stations,
        ),
      );

  test('scan de pasta: dedupe, lixo do macOS e 0 byte fora',
      () async {
    await writeTrack('flash-fm/Artista - Musica.mp3', 100);
    // Mesma música mudando maiúsculas da pasta/arquivo.
    await writeTrack('FLASH-FM/artista - musica.mp3', 200);
    await writeTrack('__MACOSX/flash-fm/._Artista - Musica.mp3', 50);
    await writeTrack('flash-fm/._Outra.mp3', 50);
    await writeTrack('flash-fm/Vazia.mp3', 0);
    await writeTrack('vcrr/Outra - Faixa.mp3', 300);

    final library = folderLibrary();
    await library.scan();
    expect(library.totalTracks, 2);
    expect(library.tracksOf('flash-fm'), hasLength(1));
    expect(library.tracksOf('vcrr'), hasLength(1));
    await library.close();
  });

  test('pasta sem música válida é erro, não biblioteca vazia',
      () async {
    await writeTrack('flash-fm/Vazia.mp3', 0);
    await expectLater(
      folderLibrary().scan(),
      throwsFormatException,
    );
  });

  test('scan de pacote: dedupe, lixo e 0 byte fora', () async {
    final packageFile = File(p.join(tempDir.path, 'pacote.tar'));
    await packageFile.writeAsBytes(
      buildTar({
        'flash-fm/Artista - Musica.mp3': List.filled(100, 1),
        'FLASH-FM/artista - musica.mp3': List.filled(200, 2),
        '__MACOSX/flash-fm/._Artista - Musica.mp3': List.filled(50, 3),
        'flash-fm/._Outra.mp3': List.filled(50, 4),
        'flash-fm/Vazia.mp3': const [],
        'vcrr/Outra - Faixa.mp3': List.filled(300, 5),
      }),
    );
    final library = trackLibrary(
      MusicLibrary(
        settings: AppSettings(
          sourceType: MusicSourceType.zipFile,
          sourcePath: packageFile.path,
        ),
        stationIds: stations,
      ),
    );
    await library.scan();
    expect(library.totalTracks, 2);

    // Rescan fecha a fonte anterior e varre de novo sem vazar
    // handle nem duplicar faixas.
    await library.scan();
    expect(library.totalTracks, 2);

    // Depois de fechar, a faixa do pacote não resolve mais.
    final track = library.tracksOf('flash-fm').single;
    await library.close();
    await expectLater(
      library.playablePath(track),
      throwsFormatException,
    );
  });
}

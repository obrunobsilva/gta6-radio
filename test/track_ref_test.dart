import 'package:flutter_test/flutter_test.dart';
import 'package:gta6_radio/domain/models/track_ref.dart';

void main() {
  test('separa artista e música do título', () {
    const track = TrackRef(
      stationId: 'flash-fm',
      title: 'Gorillaz ft. Shaun Ryder - Dare',
      source: TrackSource.file,
      location: 'flash-fm/dare.mp3',
    );
    expect(track.artist, 'Gorillaz ft. Shaun Ryder');
    expect(track.song, 'Dare');
  });

  group('prettyTrackTitle', () {
    test('número que é nome da banda fica', () {
      expect(
        prettyTrackTitle('flash-fm/3 Doors Down - Kryptonite.mp3'),
        '3 Doors Down - Kryptonite',
      );
      expect(
        prettyTrackTitle('flash-fm/1 - Artista - Musica.mp3'),
        '1 - Artista - Musica',
      );
    });

    test('numeração com zero à esquerda sai', () {
      expect(
        prettyTrackTitle('flash-fm/01 - Artista - Musica.mp3'),
        'Artista - Musica',
      );
      expect(
        prettyTrackTitle('flash-fm/01. Artista - Musica.mp3'),
        'Artista - Musica',
      );
      expect(
        prettyTrackTitle('flash-fm/001) Artista - Musica.mp3'),
        'Artista - Musica',
      );
    });

    test('título vazio cai para o arquivo sem extensão', () {
      expect(prettyTrackTitle('flash-fm/_.mp3'), '_');
      expect(prettyTrackTitle('flash-fm/01 - .mp3'), '01 -');
    });
  });

  test('sem separador, título inteiro é a música', () {
    const track = TrackRef(
      stationId: 'flash-fm',
      title: 'Dare',
      source: TrackSource.file,
      location: 'flash-fm/dare.mp3',
    );
    expect(track.artist, '');
    expect(track.song, 'Dare');
  });
}

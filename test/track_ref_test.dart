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

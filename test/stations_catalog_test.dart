import 'package:flutter_test/flutter_test.dart';
import 'package:gta6_radio/data/stations_catalog.dart';
import 'package:gta6_radio/domain/models/track_ref.dart';

void main() {
  group('Catálogo de estações', () {
    test('tem todas as estações pedidas, sem id repetido', () {
      final ids = kStations.map((s) => s.id).toList();
      expect(ids.toSet().length, ids.length);
      for (final expected in [
        'flash-fm',
        'emotion-98-3',
        'dirty-south-classics',
        'gloriana-blues',
        'kaleidoscope-fm',
        'radio-la-ola',
        'stockyard-fm',
        'the-vault',
        'vcrr',
        'worldwide-fm',
        'symphony-fm',
      ]) {
        expect(ids, contains(expected), reason: 'faltou $expected');
      }
      expect(kStations.length, 22);
    });

    test('id é slug válido para nome de pasta', () {
      final slug = RegExp(r'^[a-z0-9]+(-[a-z0-9]+)*$');
      for (final station in kStations) {
        expect(slug.hasMatch(station.id), isTrue, reason: station.id);
      }
    });

    test('stationById encontra e retorna null para desconhecida', () {
      expect(stationById('flash-fm')?.name, 'Flash FM');
      expect(stationById('nao-existe'), isNull);
      // Id de estação removida não resolve no catálogo.
      expect(stationById('the-wipe'), isNull);
      expect(stationById('wktt'), isNull);
      expect(stationById('dj-stevie-j'), isNull);
      expect(stationById('bodega-the-dj'), isNull);
    });
  });

  group('prettyTrackTitle', () {
    test('limpa numeração, extensão e underscores', () {
      expect(
        prettyTrackTitle('flash-fm/01 - Artista - Musica.mp3'),
        'Artista - Musica',
      );
      expect(prettyTrackTitle('Artista_-_Musica.flac'), 'Artista - Musica');
    });
  });
}

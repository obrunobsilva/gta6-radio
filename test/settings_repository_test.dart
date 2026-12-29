import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gta6_radio/data/settings_repository.dart';
import 'package:gta6_radio/domain/models/app_settings.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('padrão é Padrão com ganhos zerados, coerente', () async {
    SharedPreferences.setMockInitialValues({});
    final settings = await SettingsRepository().load();
    expect(settings.eqPreset, 'Padrão');
    expect(settings.eqGainsDb, [0, 0, 0, 0, 0]);
    expect(settings.eqCustomGainsDb, [0, 0, 0, 0, 0]);
  });

  test('Manual antigo vira Personalizado sem perder os ganhos', () async {
    SharedPreferences.setMockInitialValues({
      'eq_preset': 'Manual',
      'eq_gains_db': ['4.0', '2.0', '0.0', '1.0', '3.0'],
    });
    final settings = await SettingsRepository().load();
    expect(settings.eqPreset, kEqCustomPreset);
    expect(settings.eqGainsDb, [4, 2, 0, 1, 3]);
    expect(settings.eqCustomGainsDb, [4, 2, 0, 1, 3]);
  });

  test('Personalizada antiga vira Personalizado sem perder ganhos',
      () async {
    SharedPreferences.setMockInitialValues({
      'eq_preset': 'Personalizada',
      'eq_gains_db': ['1.0', '0.0', '2.0', '0.0', '1.0'],
      'eq_custom_gains_db': ['1.0', '0.0', '2.0', '0.0', '1.0'],
    });
    final settings = await SettingsRepository().load();
    expect(settings.eqPreset, kEqCustomPreset);
    expect(settings.eqCustomGainsDb, [1, 0, 2, 0, 1]);
  });

  test('Plano antigo migra para Padrão sem perder nada', () async {
    SharedPreferences.setMockInitialValues({
      'eq_preset': 'Plano',
      'eq_gains_db': ['0.0', '0.0', '0.0', '0.0', '0.0'],
    });
    final settings = await SettingsRepository().load();
    expect(settings.eqPreset, 'Padrão');
    expect(settings.eqGainsDb, [0, 0, 0, 0, 0]);
  });

  test('preset salvo antigo ganha a curva normalizada', () async {
    SharedPreferences.setMockInitialValues({
      'eq_preset': 'Carro',
      // Reforços antigos, sem normalização de volume.
      'eq_gains_db': ['5.0', '3.0', '-1.0', '3.0', '5.0'],
    });
    final settings = await SettingsRepository().load();
    expect(settings.eqPreset, 'Carro');
    expect(settings.eqGainsDb, kEqPresets['Carro']);
  });

  test('presets têm 5 bandas dentro da faixa dos controles', () {
    for (final entry in kEqPresets.entries) {
      expect(
        entry.value,
        hasLength(kEqBandLabels.length),
        reason: entry.key,
      );
      for (final gain in entry.value) {
        expect(
          gain,
          inInclusiveRange(kEqMinDb, kEqMaxDb),
          reason: entry.key,
        );
      }
    }
    expect(kEqPresets['Padrão'], [0, 0, 0, 0, 0]);
    // Loudness percebido parelho entre presets: média
    // ponderada pelas bandas que mais pesam no ouvido
    // (médios e presença), não média aritmética — esta
    // cavava cortes profundos e o volume descia ao trocar
    // de preset.
    const weights = [0.08, 0.22, 0.30, 0.30, 0.10];
    double loudness(List<double> gains) {
      var total = 0.0;
      for (var i = 0; i < gains.length; i++) {
        total += gains[i] * weights[i];
      }
      return total;
    }

    final levels = [
      for (final entry in kEqPresets.entries) loudness(entry.value),
    ];
    for (final entry in kEqPresets.entries) {
      // Nenhum preset abaixo do Padrão (0): reforço que
      // abaixa o volume foi o relato Carro no celular.
      expect(
        loudness(entry.value),
        inInclusiveRange(0, kEqMaxLoudnessDb),
        reason: entry.key,
      );
      // Sem corte de médio: era ele, somado ao limitador
      // acordado pelo grave, que derrubava o percebido.
      for (final gain in entry.value) {
        expect(gain, greaterThanOrEqualTo(-0.5), reason: entry.key);
      }
      expect(entry.value[2], greaterThanOrEqualTo(0), reason: entry.key);
    }
    final spread =
        levels.reduce((a, b) => a > b ? a : b) -
        levels.reduce((a, b) => a < b ? a : b);
    expect(spread, lessThanOrEqualTo(kEqMaxLoudnessDb));
    // Trocar entre os extremos também não derruba o volume.
    final drop = loudness(kEqPresets['Carro']!) -
        loudness(kEqPresets['Jazz']!);
    expect(drop.abs(), lessThanOrEqualTo(0.5));
  });

  test('nenhum preset passa do teto de headroom', () {
    // Músicas normalizadas com pico em -1,5 dB: reforço de
    // +1,5 dB consumia toda a folga e, com a sobreposição
    // dos filtros vizinhos, o pico acordava o limitador do
    // aparelho, que segurava o corpo — medido no vídeo do
    // celular: graves +2,3 dB e médios/presença -1,5 dB ao
    // ir do Padrão para o Carro. Teto de +1 dB deixa margem.
    expect(
      kEqPresets.keys,
      ['Padrão', 'Carro', 'Pop', 'Rock', 'Jazz', 'Clássica'],
    );
    for (final entry in kEqPresets.entries) {
      for (final gain in entry.value) {
        expect(
          gain,
          lessThanOrEqualTo(kEqMaxBoostDb),
          reason: entry.key,
        );
      }
    }
    expect(kEqMaxBoostDb, lessThanOrEqualTo(1));
  });

  test('compensação de headroom do Personalizado', () {
    // Dentro do teto, a curva passa intacta (presets).
    expect(
      eqGainsWithHeadroom(kEqPresets['Rock']!),
      kEqPresets['Rock'],
    );
    // Acima do teto, o reforço é cortado banda a banda e
    // os cortes ficam: descer a curva inteira pelo excesso
    // derrubava o volume ao subir uma banda só.
    expect(
      eqGainsWithHeadroom([10, 5, 0, -5, 2]),
      [1, 1, 0, -5, 1],
    );
    // Reforço igual em tudo não vira volume: desce até o
    // teto de loudness percebido, não só o de banda.
    expect(
      eqGainsWithHeadroom([5, 5, 5, 5, 5]),
      everyElement(closeTo(0.45, 0.001)),
    );
    expect(eqGainsWithHeadroom([]), isEmpty);
  });

  test('desenho dos presets clássicos', () {
    // Carro reforça graves sem cavar os médios.
    expect(kEqPresets['Carro']![0], greaterThan(0));
    expect(kEqPresets['Carro']![2], greaterThanOrEqualTo(0));
    // Pop tem o médio como pico.
    final pop = kEqPresets['Pop']!;
    expect(pop[2], pop.reduce((a, b) => a > b ? a : b));
    // Rock e Jazz reforçam as pontas e recuam os médios.
    for (final name in ['Rock', 'Jazz']) {
      final gains = kEqPresets[name]!;
      expect(gains[0], greaterThan(gains[2]), reason: name);
      expect(gains[4], greaterThan(gains[2]), reason: name);
    }
    // Clássica recua os médios e mantém presença/agudos.
    final classica = kEqPresets['Clássica']!;
    expect(classica[3], greaterThan(classica[2]));
    expect(classica[4], greaterThan(classica[2]));
  });

  test('nenhuma transição de preset salta o volume', () {
    // Todas as trocas entre presets prontos: o loudness
    // percebido aplicado difere no máximo o teto, para
    // voltar ao Padrão (ou ir a qualquer outro) não dar
    // aquela baixada maior que o reforço justificava.
    final applied = {
      for (final entry in kEqPresets.entries)
        entry.key: eqLoudnessDb(eqGainsWithHeadroom(entry.value)),
    };
    for (final from in applied.entries) {
      for (final to in applied.entries) {
        expect(
          (to.value - from.value).abs(),
          lessThanOrEqualTo(kEqMaxLoudnessDb),
          reason: '${from.key} -> ${to.key}',
        );
      }
    }
    // Personalizado extremo também entra compensado: nem
    // tudo no talo, nem V fundo, saltam além do teto ao
    // entrar/sair dele para qualquer preset.
    final customs = <List<double>>[
      [10.0, 10, 10, 10, 10],
      [1.5, 1.5, 1.5, 1.5, 1.5],
      // Grave no talo a partir do Carro e médio no talo:
      // o reforço corta no teto sem derrubar o resto.
      [4.0, 0.5, -0.5, 0.5, 1],
      [0.0, 0, 10, 0, 0],
    ];
    for (final custom in customs) {
      final level = eqLoudnessDb(eqGainsWithHeadroom(custom));
      expect(level, lessThanOrEqualTo(kEqMaxLoudnessDb + 0.001));
      for (final preset in applied.entries) {
        expect(
          (preset.value - level).abs(),
          lessThanOrEqualTo(kEqMaxLoudnessDb + 0.001),
          reason: 'Personalizado -> ${preset.key}',
        );
      }
    }
  });

  test('preset removido salvo cai para o Padrão', () async {
    for (final removed in kEqRemovedPresets) {
      SharedPreferences.setMockInitialValues({
        'eq_preset': removed,
        'eq_gains_db': ['5.0', '3.0', '0.0', '3.0', '5.0'],
        'eq_custom_gains_db': ['1.0', '0.0', '0.0', '0.0', '1.0'],
      });
      final settings = await SettingsRepository().load();
      expect(settings.eqPreset, 'Padrão', reason: removed);
      expect(settings.eqGainsDb, [0, 0, 0, 0, 0], reason: removed);
      // O Personalizado guardado não se perde na migração.
      expect(
        settings.eqCustomGainsDb,
        [1, 0, 0, 0, 1],
        reason: removed,
      );
    }
    // Nenhum removido continua na lista de presets.
    for (final removed in kEqRemovedPresets) {
      expect(kEqPresets.containsKey(removed), isFalse);
    }
  });

  test('mexer no Personalizado parte do preset que está tocando', () {
    const settings = AppSettings(
      eqPreset: 'Carro',
      eqGainsDb: [3, 1, 0, 1, 2],
      eqCustomGainsDb: [0, 0, 0, 0, 0],
    );

    final adjusted = settingsWithCustomEqBand(settings, 0, 4);

    expect(adjusted.eqPreset, kEqCustomPreset);
    expect(adjusted.eqGainsDb, [4, 1, 0, 1, 2]);
    expect(adjusted.eqCustomGainsDb, [4, 1, 0, 1, 2]);
    // Abrir a tela, sem mexer, não altera as configurações.
    expect(settings.eqPreset, 'Carro');
    expect(settings.eqGainsDb, [3, 1, 0, 1, 2]);
  });

  test('personalizado salvo sobrevive à troca de preset', () async {
    final repo = SettingsRepository();
    SharedPreferences.setMockInitialValues({});
    await repo.save(
      const AppSettings(
        eqPreset: 'Carro',
        eqGainsDb: [3, 1, 0, 1, 2],
        eqCustomGainsDb: [4, 2, 0, 1, 3],
      ),
    );
    final settings = await repo.load();
    expect(settings.eqPreset, 'Carro');
    expect(settings.eqCustomGainsDb, [4, 2, 0, 1, 3]);
  });

  test('tipo errado numa chave não derruba o load', () async {
    SharedPreferences.setMockInitialValues({
      'source_type': 42,
      'source_path': true,
      'eq_preset': 123,
      'eq_gains_db': 'não é lista',
      'disabled_stations': 'flash-fm',
      'last_station_id': 7,
      'tuning_noise_enabled': 'sim',
    });
    final settings = await SettingsRepository().load();
    expect(settings.sourceType, MusicSourceType.zipFile);
    expect(settings.sourcePath, '');
    expect(settings.eqPreset, 'Padrão');
    expect(settings.eqGainsDb, [0, 0, 0, 0, 0]);
    expect(settings.disabledStationIds, isEmpty);
    expect(settings.lastStationId, isNull);
    expect(settings.tuningNoiseEnabled, isTrue);
  });

  test('ganhos NaN/infinito salvos viram 0, resto clamp', () async {
    SharedPreferences.setMockInitialValues({
      'eq_preset': 'Personalizado',
      'eq_gains_db': ['NaN', 'Infinity', '-Infinity', '20', '-20'],
    });
    final settings = await SettingsRepository().load();
    expect(settings.eqGainsDb, [0, 0, 0, 10, -10]);
    expect(settings.eqCustomGainsDb, [0, 0, 0, 10, -10]);
  });

  test('headroom ignora NaN e banda custom valida/clampa', () {
    expect(
      eqGainsWithHeadroom([double.nan, 5, 0, 0, 0]),
      [0, 1, 0, 0, 0],
    );
    const settings = AppSettings(eqGainsDb: [0, 0, 0, 0, 0]);
    // Banda fora da lista ou valor não finito: não mexe.
    expect(settingsWithCustomEqBand(settings, 5, 3), same(settings));
    expect(settingsWithCustomEqBand(settings, -1, 3), same(settings));
    expect(
      settingsWithCustomEqBand(settings, 0, double.nan),
      same(settings),
    );
    // Valor fora da faixa clamp em ±10 dB.
    expect(
      settingsWithCustomEqBand(settings, 0, 99).eqGainsDb.first,
      10,
    );
    expect(
      settingsWithCustomEqBand(settings, 0, -99).eqGainsDb.first,
      -10,
    );
  });

  test('saves concorrentes serializam, último vence inteiro',
      () async {
    SharedPreferences.setMockInitialValues({});
    final first = SettingsRepository().save(
      const AppSettings(eqPreset: 'Carro', tuningNoiseEnabled: false),
    );
    final second = SettingsRepository().save(
      const AppSettings(eqPreset: 'Rock', tuningNoiseEnabled: true),
    );
    await Future.wait([first, second]);
    final settings = await SettingsRepository().load();
    expect(settings.eqPreset, 'Rock');
    expect(settings.tuningNoiseEnabled, isTrue);
  });

  test('sourcePath internal é derivado, não o absoluto salvo',
      () async {
    const channel = MethodChannel('plugins.flutter.io/path_provider');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'getApplicationSupportDirectory') {
        return '/suporte';
      }
      return null;
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(channel, null);
    });
    SharedPreferences.setMockInitialValues({
      'source_type': 'internal',
      'source_path': '/caminho/velho/pacote/musicas',
    });
    final settings = await SettingsRepository().load();
    expect(settings.sourceType, MusicSourceType.internal);
    expect(
      settings.sourcePath,
      p.join('/suporte', 'pacote', 'musicas'),
    );
  });
}

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gta6_radio/data/settings_repository.dart';
import 'package:gta6_radio/domain/models/app_settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('padrão é Padrão com ganhos zerados, coerente', () async {
    SharedPreferences.setMockInitialValues({});
    final settings = await SettingsRepository().load();
    expect(settings.eqPreset, 'Padrão');
    expect(settings.eqGainsDb, [0, 0, 0, 0, 0]);
    expect(settings.eqCustomGainsDb, [0, 0, 0, 0, 0]);
    // Ganho de volume já vem ligado.
    expect(settings.volumeGainEnabled, isTrue);
  });

  test('chiado acompanha o ganho sem passar do teto da música', () {
    // Player próprio, fora da cadeia da música: precisa de
    // reforço próprio, um pouco abaixo do teto dela para
    // não ficar estridente.
    expect(kTuningNoiseVolumeGainDb, greaterThan(0));
    expect(kTuningNoiseVolumeGainDb, lessThan(kVolumeGainDb));
    // Teto da música: +6 dB bombeava no emulador e +3 dB
    // ainda ficou ruim no celular real em música densa;
    // acima de +1,5 dB o LoudnessEnhancer vive no
    // limitador e comprime o corpo da música.
    expect(kVolumeGainDb, lessThanOrEqualTo(1.5));
  });

  test('ganho de volume desligado persiste', () async {
    final repo = SettingsRepository();
    SharedPreferences.setMockInitialValues({});
    await repo.save(const AppSettings(volumeGainEnabled: false));
    final settings = await repo.load();
    expect(settings.volumeGainEnabled, isFalse);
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
    // de preset (Carro -> Dance, por exemplo).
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
      expect(
        loudness(entry.value),
        inInclusiveRange(-0.1, 0.6),
        reason: entry.key,
      );
      // Nenhum corte fundo: era ele que derrubava o volume.
      for (final gain in entry.value) {
        expect(gain, greaterThanOrEqualTo(-3), reason: entry.key);
      }
    }
    final spread =
        levels.reduce((a, b) => a > b ? a : b) -
        levels.reduce((a, b) => a < b ? a : b);
    expect(spread, lessThanOrEqualTo(0.6));
    // Trocar entre presets principais não derruba o volume.
    final drop = loudness(kEqPresets['Carro']!) -
        loudness(kEqPresets['Celular']!);
    expect(drop.abs(), lessThanOrEqualTo(0.2));
  });

  test('nenhum preset passa do teto de headroom', () {
    // Músicas normalizadas com pico em -1,5 dB: reforço
    // acima de +1,5 dB empurra o pico para o limitador do
    // aparelho e o preset toca mais baixo/abafado que o
    // Padrão em música densa. Vale para os presets que
    // ficaram (só os principais).
    expect(kEqPresets, hasLength(7));
    for (final entry in kEqPresets.entries) {
      for (final gain in entry.value) {
        expect(
          gain,
          lessThanOrEqualTo(kEqMaxBoostDb),
          reason: entry.key,
        );
      }
    }
    expect(kEqMaxBoostDb, lessThanOrEqualTo(1.5));
  });

  test('compensação de headroom do Personalizado', () {
    // Dentro do teto, a curva passa intacta (presets).
    expect(
      eqGainsWithHeadroom(kEqPresets['Graves fortes']!),
      kEqPresets['Graves fortes'],
    );
    // Acima do teto, a curva inteira desce pelo excesso e
    // o desenho (diferença entre bandas) fica intacto.
    expect(
      eqGainsWithHeadroom([10, 5, 0, -5, 2]),
      [1.5, -3.5, -8.5, -13.5, -6.5],
    );
    // Reforço igual em tudo não vira volume: desce ao teto.
    expect(
      eqGainsWithHeadroom([5, 5, 5, 5, 5]),
      [1.5, 1.5, 1.5, 1.5, 1.5],
    );
    expect(eqGainsWithHeadroom([]), isEmpty);
  });

  test('desenho dos presets principais', () {
    // Heavy Metal: médio é o pico, sem os +9 dB crus da
    // referência do Android.
    final metal = kEqPresets['Heavy Metal']!;
    expect(metal[2], metal.reduce((a, b) => a > b ? a : b));
    expect(metal[2], lessThanOrEqualTo(2));
    // Celular corta graves (alto-falante pequeno) e reforça
    // presença; Voz clara idem, com médio/presença no topo.
    expect(kEqPresets['Celular']![0], lessThan(0));
    expect(kEqPresets['Celular']![3], greaterThan(0));
    expect(kEqPresets['Voz clara']![0], lessThan(0));
    expect(
      kEqPresets['Voz clara']![3],
      greaterThan(kEqPresets['Voz clara']![0]),
    );
    // Graves fortes tem a prateleira de graves mais alta em
    // relação aos médios.
    final graves = kEqPresets['Graves fortes']!;
    expect(graves[0] - graves[2], greaterThan(1.5));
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

  test('ganho de volume com presets restantes sem excesso', () {
    // Com o ganho ligado, o reforço da banda mais alta de
    // cada preset soma no máximo +3 dB sobre a folga de
    // pico das músicas — longe do cenário que bombeava
    // (+3 dB de ganho com preset de +2 dB, e antes +6 dB).
    for (final entry in kEqPresets.entries) {
      final maxBoost =
          entry.value.reduce((a, b) => a > b ? a : b);
      expect(
        maxBoost + kVolumeGainDb,
        lessThanOrEqualTo(3),
        reason: entry.key,
      );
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
      'volume_gain_enabled': 'não',
    });
    final settings = await SettingsRepository().load();
    expect(settings.sourceType, MusicSourceType.zipFile);
    expect(settings.sourcePath, '');
    expect(settings.eqPreset, 'Padrão');
    expect(settings.eqGainsDb, [0, 0, 0, 0, 0]);
    expect(settings.disabledStationIds, isEmpty);
    expect(settings.lastStationId, isNull);
    expect(settings.tuningNoiseEnabled, isTrue);
    expect(settings.volumeGainEnabled, isTrue);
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
      [-3.5, 1.5, -3.5, -3.5, -3.5],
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
      const AppSettings(eqPreset: 'Celular', tuningNoiseEnabled: true),
    );
    await Future.wait([first, second]);
    final settings = await SettingsRepository().load();
    expect(settings.eqPreset, 'Celular');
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
    expect(settings.sourcePath, '/suporte/pacote/musicas');
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:gta6_radio/data/settings_repository.dart';
import 'package:gta6_radio/domain/models/app_settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('padrão é Plano com ganhos zerados, coerente', () async {
    SharedPreferences.setMockInitialValues({});
    final settings = await SettingsRepository().load();
    expect(settings.eqPreset, 'Plano');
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
    expect(kEqPresets['Plano'], [0, 0, 0, 0, 0]);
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
}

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

  test('Manual antigo vira Personalizada sem perder os ganhos', () async {
    SharedPreferences.setMockInitialValues({
      'eq_preset': 'Manual',
      'eq_gains_db': ['4.0', '2.0', '0.0', '1.0', '3.0'],
    });
    final settings = await SettingsRepository().load();
    expect(settings.eqPreset, kEqCustomPreset);
    expect(settings.eqGainsDb, [4, 2, 0, 1, 3]);
    expect(settings.eqCustomGainsDb, [4, 2, 0, 1, 3]);
  });

  test('personalizada salva sobrevive à troca de preset', () async {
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

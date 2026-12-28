import 'package:shared_preferences/shared_preferences.dart';

import '../domain/models/app_settings.dart';
import 'stations_catalog.dart';

/// Persistência das configurações (shared_preferences).
class SettingsRepository {
  static const _kSourceType = 'source_type';
  static const _kSourcePath = 'source_path';
  static const _kDisabled = 'disabled_stations';
  static const _kVolume = 'volume';
  static const _kNoise = 'tuning_noise';
  static const _kRemember = 'remember_last_station';
  static const _kLastStation = 'last_station_id';
  static const _kEqPreset = 'eq_preset';
  static const _kEqGains = 'eq_gains_db';

  Future<AppSettings> load() async {
    final prefs = await SharedPreferences.getInstance();
    final gains = prefs.getStringList(_kEqGains);
    return AppSettings(
      sourceType: prefs.getString(_kSourceType) == 'folder'
          ? MusicSourceType.folder
          : MusicSourceType.zipFile,
      sourcePath: prefs.getString(_kSourcePath) ?? '',
      // Sanea ids de estações que saíram do catálogo (ex.: talk removidas):
      // id velho não pode travar a fileira nem a tela de configurações.
      disabledStationIds: (prefs.getStringList(_kDisabled) ?? const [])
          .where((id) => stationById(id) != null)
          .toSet(),
      // Clamp: valor fora de 0..1 quebraria o Slider (assertion).
      volume: (prefs.getDouble(_kVolume) ?? 1.0).clamp(0.0, 1.0),
      tuningNoise: prefs.getBool(_kNoise) ?? true,
      rememberLastStation: prefs.getBool(_kRemember) ?? true,
      // Última estação removida do catálogo vira null: o controller
      // sintoniza a primeira visível com músicas.
      lastStationId: stationById(prefs.getString(_kLastStation) ?? '')?.id,
      eqPreset: prefs.getString(_kEqPreset) ?? 'Carro',
      eqGainsDb: gains == null || gains.length != 5
          ? const [0, 0, 0, 0, 0]
          : gains
              .map((g) => (double.tryParse(g) ?? 0).clamp(-10.0, 10.0))
              .toList(),
    );
  }

  Future<void> save(AppSettings settings) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _kSourceType,
      settings.sourceType == MusicSourceType.folder ? 'folder' : 'zip',
    );
    await prefs.setString(_kSourcePath, settings.sourcePath);
    await prefs.setStringList(
      _kDisabled,
      settings.disabledStationIds.toList(),
    );
    await prefs.setDouble(_kVolume, settings.volume);
    await prefs.setBool(_kNoise, settings.tuningNoise);
    await prefs.setBool(_kRemember, settings.rememberLastStation);
    if (settings.lastStationId != null) {
      await prefs.setString(_kLastStation, settings.lastStationId!);
    } else {
      await prefs.remove(_kLastStation);
    }
    await prefs.setString(_kEqPreset, settings.eqPreset);
    await prefs.setStringList(
      _kEqGains,
      settings.eqGainsDb.map((g) => g.toString()).toList(),
    );
  }
}

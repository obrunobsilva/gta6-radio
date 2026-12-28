import 'package:shared_preferences/shared_preferences.dart';

import '../domain/models/app_settings.dart';
import 'stations_catalog.dart';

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
      sourceType: switch (prefs.getString(_kSourceType)) {
        'folder' => MusicSourceType.folder,
        'internal' => MusicSourceType.internal,
        _ => MusicSourceType.zipFile,
      },
      sourcePath: prefs.getString(_kSourcePath) ?? '',
      // Id de estação fora do catálogo não pode travar fileira/settings.
      disabledStationIds: (prefs.getStringList(_kDisabled) ?? const [])
          .where((id) => stationById(id) != null)
          .toSet(),
      // Clamp: valor fora de 0..1 quebraria o Slider (assertion).
      volume: (prefs.getDouble(_kVolume) ?? 1.0).clamp(0.0, 1.0),
      tuningNoise: prefs.getBool(_kNoise) ?? true,
      rememberLastStation: prefs.getBool(_kRemember) ?? true,
      // Última estação fora do catálogo vira null (controller sintoniza
      // a primeira visível com músicas).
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
      switch (settings.sourceType) {
        MusicSourceType.folder => 'folder',
        MusicSourceType.internal => 'internal',
        MusicSourceType.zipFile => 'zip',
      },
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

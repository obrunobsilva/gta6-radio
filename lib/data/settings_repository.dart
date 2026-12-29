import 'package:shared_preferences/shared_preferences.dart';

import '../domain/models/app_settings.dart';
import 'stations_catalog.dart';

class SettingsRepository {
  static const _kSourceType = 'source_type';
  static const _kSourcePath = 'source_path';
  static const _kDisabled = 'disabled_stations';
  static const _kLastStation = 'last_station_id';
  static const _kEqPreset = 'eq_preset';
  static const _kEqGains = 'eq_gains_db';
  static const _kEqCustomGains = 'eq_custom_gains_db';
  static const _kTuningNoise = 'tuning_noise_enabled';
  static const _kVolumeGain = 'volume_gain_enabled';

  Future<AppSettings> load() async {
    final prefs = await SharedPreferences.getInstance();
    List<double> parseGains(List<String>? raw) =>
        raw == null || raw.length != 5
            ? const [0, 0, 0, 0, 0]
            : raw
                .map(
                  (g) => (double.tryParse(g) ?? 0)
                      .clamp(kEqMinDb, kEqMaxDb)
                      .toDouble(),
                )
                .toList();
    final gains = parseGains(prefs.getStringList(_kEqGains));
    // 'Manual' era o nome antigo do ajuste à mão; preset desconhecido
    // com ganhos salvos também vira Personalizado, sem perder nada.
    final storedPreset = prefs.getString(_kEqPreset);
    final preset = switch (storedPreset) {
      null => 'Padrão',
      // 'Plano' era o nome antigo do preset zerado.
      'Plano' => 'Padrão',
      // Nomes antigos do ajuste à mão migram sem perder ganhos.
      'Manual' || 'Personalizada' => kEqCustomPreset,
      final p when kEqPresets.containsKey(p) || p == kEqCustomPreset => p,
      _ => kEqCustomPreset,
    };
    final customRaw = prefs.getStringList(_kEqCustomGains);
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
      // Última estação fora do catálogo vira null (controller sintoniza
      // a primeira visível com músicas).
      lastStationId: stationById(prefs.getString(_kLastStation) ?? '')?.id,
      eqPreset: preset,
      // Preset pronto manda nos ganhos: assim a normalização
      // de volume das curvas vale também para quem já tinha
      // um preset salvo com os reforços antigos. Ajuste à
      // mão (Personalizado) mantém os ganhos salvos.
      eqGainsDb: kEqPresets[preset] ?? gains,
      // Sem personalizada salva ainda, a última à mão é a atual.
      eqCustomGainsDb:
          customRaw == null && preset == kEqCustomPreset
              ? gains
              : parseGains(customRaw),
      tuningNoiseEnabled: prefs.getBool(_kTuningNoise) ?? true,
      // Sem valor salvo (instalação antiga): ligado.
      volumeGainEnabled: prefs.getBool(_kVolumeGain) ?? true,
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
    await prefs.setStringList(
      _kEqCustomGains,
      settings.eqCustomGainsDb.map((g) => g.toString()).toList(),
    );
    await prefs.setBool(_kTuningNoise, settings.tuningNoiseEnabled);
    await prefs.setBool(_kVolumeGain, settings.volumeGainEnabled);
  }
}

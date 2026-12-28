/// Fonte das músicas. [internal] é a cópia importada para dentro do
/// app (recomendada); ZIP/pasta externos seguem como alternativa.
enum MusicSourceType { folder, zipFile, internal }

/// Configurações persistidas. Aleatório e começar no meio da música
/// não são opções: são a identidade do app, sem desligar.
class AppSettings {
  const AppSettings({
    this.sourceType = MusicSourceType.zipFile,
    this.sourcePath = '',
    this.disabledStationIds = const <String>{},
    this.volume = 1.0,
    this.tuningNoise = true,
    this.rememberLastStation = true,
    this.lastStationId,
    this.eqPreset = 'Carro',
    this.eqGainsDb = const <double>[0, 0, 0, 0, 0],
  });

  final MusicSourceType sourceType;

  final String sourcePath;

  final Set<String> disabledStationIds;

  final double volume;

  final bool tuningNoise;

  final bool rememberLastStation;

  final String? lastStationId;

  final String eqPreset;

  final List<double> eqGainsDb;

  AppSettings copyWith({
    MusicSourceType? sourceType,
    String? sourcePath,
    Set<String>? disabledStationIds,
    double? volume,
    bool? tuningNoise,
    bool? rememberLastStation,
    String? lastStationId,
    String? eqPreset,
    List<double>? eqGainsDb,
  }) {
    return AppSettings(
      sourceType: sourceType ?? this.sourceType,
      sourcePath: sourcePath ?? this.sourcePath,
      disabledStationIds: disabledStationIds ?? this.disabledStationIds,
      volume: volume ?? this.volume,
      tuningNoise: tuningNoise ?? this.tuningNoise,
      rememberLastStation: rememberLastStation ?? this.rememberLastStation,
      lastStationId: lastStationId ?? this.lastStationId,
      eqPreset: eqPreset ?? this.eqPreset,
      eqGainsDb: eqGainsDb ?? this.eqGainsDb,
    );
  }
}

const Map<String, List<double>> kEqPresets = {
  'Carro': [3, 1, 0, 1, 2],
  'Graves fortes': [6, 3, 0, -1, 1],
  'Voz clara': [-2, 0, 4, 3, 1],
  'Plano': [0, 0, 0, 0, 0],
};

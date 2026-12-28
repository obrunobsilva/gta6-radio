/// Fonte das músicas. [internal] é a cópia importada para dentro do
/// app (recomendada); ZIP/pasta externos seguem como alternativa.
enum MusicSourceType { folder, zipFile, internal }

/// Configurações persistidas. Aleatório, começar no meio da música e
/// abrir na última estação não são opções: são a identidade do app,
/// sem desligar. Volume é do dispositivo, não do app.
class AppSettings {
  const AppSettings({
    this.sourceType = MusicSourceType.zipFile,
    this.sourcePath = '',
    this.disabledStationIds = const <String>{},
    this.tuningNoise = true,
    this.lastStationId,
    this.eqPreset = 'Carro',
    this.eqGainsDb = const <double>[0, 0, 0, 0, 0],
  });

  final MusicSourceType sourceType;

  final String sourcePath;

  final Set<String> disabledStationIds;

  final bool tuningNoise;

  final String? lastStationId;

  final String eqPreset;

  final List<double> eqGainsDb;

  AppSettings copyWith({
    MusicSourceType? sourceType,
    String? sourcePath,
    Set<String>? disabledStationIds,
    bool? tuningNoise,
    String? lastStationId,
    String? eqPreset,
    List<double>? eqGainsDb,
  }) {
    return AppSettings(
      sourceType: sourceType ?? this.sourceType,
      sourcePath: sourcePath ?? this.sourcePath,
      disabledStationIds: disabledStationIds ?? this.disabledStationIds,
      tuningNoise: tuningNoise ?? this.tuningNoise,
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

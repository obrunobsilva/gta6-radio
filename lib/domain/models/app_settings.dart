/// De onde as músicas são lidas.
enum MusicSourceType { folder, zipFile }

/// Configurações persistidas do app.
///
/// Repare no que NÃO está aqui, de propósito: aleatório e "começar no meio
/// da música" não são opções. São a identidade do app — rádio de verdade
/// não deixa você escolher a música nem o ponto.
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

  /// Caminho da pasta ou do arquivo ZIP do pacote de músicas.
  final String sourcePath;

  /// Estações desligadas da fileira (settings > Estações).
  final Set<String> disabledStationIds;

  final double volume;

  /// Chiado curto de sintonia ao trocar de estação.
  final bool tuningNoise;

  /// Abrir já na última estação ouvida.
  final bool rememberLastStation;

  final String? lastStationId;

  /// Preset do equalizador ("Carro", "Graves fortes", "Voz clara", "Manual").
  final String eqPreset;

  /// Ganhos (dB) das 5 faixas do equalizador: graves..agudos.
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

/// Presets do equalizador (5 faixas, em dB).
const Map<String, List<double>> kEqPresets = {
  'Carro': [3, 1, 0, 1, 2],
  'Graves fortes': [6, 3, 0, -1, 1],
  'Voz clara': [-2, 0, 4, 3, 1],
  'Plano': [0, 0, 0, 0, 0],
};

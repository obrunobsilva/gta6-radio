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
    this.lastStationId,
    this.eqPreset = 'Plano',
    this.eqGainsDb = const <double>[0, 0, 0, 0, 0],
    this.eqCustomGainsDb = const <double>[0, 0, 0, 0, 0],
    this.tuningNoiseEnabled = true,
  });

  final MusicSourceType sourceType;

  final String sourcePath;

  final Set<String> disabledStationIds;

  final String? lastStationId;

  final String eqPreset;

  final List<double> eqGainsDb;

  /// Última equalização feita à mão (preset Personalizado). Fica
  /// guardada à parte, mas só volta a tocar quando o usuário
  /// mexer nos sliders; abrir a tela não troca o som atual.
  final List<double> eqCustomGainsDb;

  /// Chiado de sintonia ao arrastar/trocar de estação. Ligado por
  /// padrão; desligado, a troca é direta, sem cortar a música no
  /// arrasto.
  final bool tuningNoiseEnabled;

  AppSettings copyWith({
    MusicSourceType? sourceType,
    String? sourcePath,
    Set<String>? disabledStationIds,
    String? lastStationId,
    String? eqPreset,
    List<double>? eqGainsDb,
    List<double>? eqCustomGainsDb,
    bool? tuningNoiseEnabled,
  }) {
    return AppSettings(
      sourceType: sourceType ?? this.sourceType,
      sourcePath: sourcePath ?? this.sourcePath,
      disabledStationIds: disabledStationIds ?? this.disabledStationIds,
      lastStationId: lastStationId ?? this.lastStationId,
      eqPreset: eqPreset ?? this.eqPreset,
      eqGainsDb: eqGainsDb ?? this.eqGainsDb,
      eqCustomGainsDb: eqCustomGainsDb ?? this.eqCustomGainsDb,
      tuningNoiseEnabled: tuningNoiseEnabled ?? this.tuningNoiseEnabled,
    );
  }
}

/// Nome do preset que guarda a última equalização feita à mão.
const String kEqCustomPreset = 'Personalizado';

/// Ajuste manual a partir da equalização que está tocando.
/// Abrir o Personalizado não chama isto: os sliders apenas
/// mostram [AppSettings.eqGainsDb]. Ao mexer numa banda, o
/// resultado vira o Personalizado salvo e aplicado.
AppSettings settingsWithCustomEqBand(
  AppSettings settings,
  int band,
  double value,
) {
  final gains = List<double>.of(settings.eqGainsDb);
  gains[band] = value;
  return settings.copyWith(
    eqPreset: kEqCustomPreset,
    eqGainsDb: List<double>.of(gains),
    eqCustomGainsDb: gains,
  );
}

/// Faixa dos controles, em dB. ±10 cobre o uso em carro sem
/// distorcer; passos de 1 dB na tela.
const double kEqMinDb = -10;
const double kEqMaxDb = 10;

/// Bandas do equalizador de 5 faixas do Android (centros típicos
/// do efeito Equalizer do sistema), na ordem dos controles.
const List<String> kEqBandLabels = [
  'Graves\n60 Hz',
  'Graves-médios\n230 Hz',
  'Médios\n910 Hz',
  'Médios-agudos\n3,6 kHz',
  'Agudos\n14 kHz',
];

/// Presets prontos, ganhos em dB por banda (60 Hz → 14 kHz).
///
/// Os de estilo seguem os presets padrão do equalizador de
/// 5 bandas do Android (Normal, Classical, Dance, Folk,
/// Heavy Metal, Hip Hop, Jazz, Pop, Rock), com dois ajustes
/// para não exagerar: o médio do Heavy Metal desce de +9
/// para +5 dB e o Pop é suavizado. Funk deriva de Hip Hop +
/// Dance, com grave mais presente. Carro, Celular e Fone de
/// ouvido cobrem onde o app toca: alto-falante de porta,
/// alto-falante pequeno do celular (sem grave de 60 Hz para
/// reproduzir, presença reforçada) e fone (sorriso leve).
const Map<String, List<double>> kEqPresets = {
  'Plano': [0, 0, 0, 0, 0],
  'Normal': [3, 0, 0, 0, 3],
  'Carro': [3, 1, 0, 1, 2],
  'Celular': [-3, 0, 2, 3, 1],
  'Fone de ouvido': [2, 0, -1, 1, 2],
  'Graves fortes': [5, 3, 0, 0, 1],
  'Voz clara': [-2, -1, 3, 2, 0],
  'Pop': [-1, 2, 4, 1, -1],
  'Rock': [5, 3, -1, 3, 5],
  'Hip Hop': [5, 3, 0, 1, 3],
  'Funk': [6, 3, -1, 2, 3],
  'Dance': [6, 0, 2, 4, 1],
  'Jazz': [4, 2, -2, 2, 5],
  'Clássica': [5, 3, -2, 4, 4],
  'Folk': [3, 0, 0, 2, -1],
  'Heavy Metal': [4, 1, 5, 3, 0],
};

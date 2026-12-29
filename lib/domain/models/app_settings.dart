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
    this.eqPreset = 'Padrão',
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
/// Os de estilo seguem as curvas dos presets padrão do
/// equalizador de 5 bandas do Android (Normal, Classical,
/// Dance, Folk, Heavy Metal, Hip Hop, Jazz, Pop, Rock), com
/// dois ajustes para não exagerar: o médio do Heavy Metal
/// desce e o Pop é suavizado. Funk deriva de Hip Hop +
/// Dance. Carro, Celular e Fone de ouvido cobrem onde o app
/// toca.
///
/// Todas as curvas são normalizadas para média perto de
/// 0 dB: sem isso, os presets antigos eram quase só reforço
/// (+3 a +5 dB em várias bandas) e o Padrão, zerado, soava
/// estupidamente baixo em comparação — trocar de preset
/// mudava o volume geral, não só o timbre. Normalizado, o
/// preset muda a cor do som e o volume fica onde estava.
const Map<String, List<double>> kEqPresets = {
  'Padrão': [0, 0, 0, 0, 0],
  'Normal': [2, -1, -1, -1, 2],
  'Carro': [2, 0, -1, 0, 1],
  'Celular': [-4, -1, 1, 2, 0],
  'Fone de ouvido': [1, -1, -2, 0, 1],
  'Graves fortes': [3, 1, -2, -2, -1],
  'Voz clara': [-2, -1, 3, 2, 0],
  'Pop': [-2, 1, 3, 0, -2],
  'Rock': [2, 0, -4, 0, 2],
  'Hip Hop': [3, 1, -2, -1, 1],
  'Funk': [3, 0, -4, -1, 0],
  'Dance': [3, -3, -1, 1, -2],
  'Jazz': [2, 0, -4, 0, 3],
  'Clássica': [2, 0, -5, 1, 1],
  'Folk': [2, -1, -1, 1, -2],
  'Heavy Metal': [1, -2, 2, 0, -3],
};

/// Fonte das músicas. [internal] é a cópia importada para dentro do
/// app (recomendada); ZIP/pasta externos seguem como alternativa.
enum MusicSourceType { folder, zipFile, internal }

/// Configurações persistidas. Aleatório, começar no meio da música e
/// abrir na última estação não são opções: são a identidade do app,
/// sem desligar. O volume continua sendo do dispositivo; o
/// ganho extra opcional só reforça a saída do app.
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
    this.volumeGainEnabled = true,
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

  /// Ganho extra de volume no máximo seguro, ligado por
  /// padrão. Desligado, a saída fica no volume padrão das
  /// músicas, sem reforço nenhum.
  final bool volumeGainEnabled;

  AppSettings copyWith({
    MusicSourceType? sourceType,
    String? sourcePath,
    Set<String>? disabledStationIds,
    String? lastStationId,
    String? eqPreset,
    List<double>? eqGainsDb,
    List<double>? eqCustomGainsDb,
    bool? tuningNoiseEnabled,
    bool? volumeGainEnabled,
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
      volumeGainEnabled: volumeGainEnabled ?? this.volumeGainEnabled,
    );
  }
}

/// Teto do ganho extra, em dB. O LoudnessEnhancer do Android
/// não é ganho cru: ele levanta e comprime/limita o que
/// passaria do teto. Com +6 dB, as músicas normalizadas
/// (-14 LUFS, pico em -1,5 dB) viviam encostadas no
/// limitador e a compressão bombeava com o grave, virando
/// falhinha audível no meio da música. No celular real,
/// +3 dB ainda ficou ruim em música densa (metal): ligado
/// piorava, desligado melhorava na hora, e a medição da
/// gravação mostrou o pico travado no mesmo teto com o
/// corpo da música comprimido. +1,5 dB mantém um reforço
/// claro para a multimídia/soundbar sem viver no limitador.
const double kVolumeGainDb = 1.5;

/// Ganho do chiado quando o switch está ligado. O chiado toca
/// num player próprio, fora da cadeia de efeitos da música:
/// sem reforço próprio, o ganho da música deixava ele para
/// trás e ele sumia na troca. Um pouco abaixo do teto da
/// música para acompanhar sem ficar estridente, porque o
/// chiado é ruído contínuo com energia nos agudos.
const double kTuningNoiseVolumeGainDb = 1;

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
  // Banda fora da lista ou valor não finito (NaN/infinito de
  // slider/estado corrompido) não mexe em nada, em vez de
  // estourar RangeError ou envenenar os ganhos salvos.
  if (band < 0 || band >= settings.eqGainsDb.length) return settings;
  if (!value.isFinite) return settings;
  // Ganhos atuais também são saneados: nenhum NaN/infinito
  // antigo sobrevive ao ajuste, e tudo fica em ±10 dB.
  final gains = [
    for (final gain in settings.eqGainsDb)
      gain.isFinite ? gain.clamp(kEqMinDb, kEqMaxDb).toDouble() : 0.0,
  ];
  gains[band] = value.clamp(kEqMinDb, kEqMaxDb).toDouble();
  return settings.copyWith(
    eqPreset: kEqCustomPreset,
    eqGainsDb: List<double>.of(gains),
    eqCustomGainsDb: gains,
  );
}

/// Faixa dos controles, em dB. ±10 cobre o uso em carro sem
/// distorcer; passos de 0,5 dB na tela.
const double kEqMinDb = -10;
const double kEqMaxDb = 10;

/// Teto de reforço de qualquer banda, em dB. As músicas são
/// normalizadas a -14 LUFS com pico em -1,5 dB: reforço acima
/// de +1,5 dB empurra o pico para além da folga e o
/// limitador/headroom do aparelho segura o corpo da música —
/// o preset de reforço tocava mais baixo e abafado que o
/// Padrão no celular (medido em gravação: Normal/Carro com
/// RMS abaixo do Padrão e pico travado no mesmo teto).
const double kEqMaxBoostDb = 1.5;

/// Compensação de headroom: se alguma banda passa do teto, a
/// curva inteira desce pelo excesso antes de aplicar. O
/// desenho (diferença entre bandas) fica intacto, só o nível
/// absoluto cai — é o gain staging padrão de equalizador.
/// Vale sobretudo para o Personalizado, onde o usuário pode
/// pedir +10 dB numa banda; os presets prontos já nascem
/// dentro do teto e passam sem compensação.
List<double> eqGainsWithHeadroom(List<double> gainsDb) {
  if (gainsDb.isEmpty) return const [];
  // NaN/infinito não entra na conta nem sai para o efeito:
  // vira 0 dB, senão o máximo e a curva inteira viram NaN.
  final gains = [
    for (final gain in gainsDb) gain.isFinite ? gain : 0.0,
  ];
  var maxGain = gains.first;
  for (final gain in gains) {
    if (gain > maxGain) maxGain = gain;
  }
  final excess = maxGain - kEqMaxBoostDb;
  if (excess <= 0) return gains;
  return [for (final gain in gains) gain - excess];
}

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
/// Padrão (Flat), Normal, Pop, Rock, Hip Hop, Dance, Jazz,
/// Clássica, Folk e Heavy Metal seguem o desenho dos presets
/// de referência do equalizador de 5 bandas do Android. A
/// referência é quase só reforço (Dance, por exemplo, é
/// [6, 0, 2, 4, 1]); aplicar o desenho cru faz o Padrão
/// soar baixo, e só subtrair a média aritmética cava cortes
/// profundos nos médios (Dance virava [3, -3, -1, 1, -2] e
/// o volume percebido descia ao trocar para ele). Por isso
/// o desenho é comprimido para 55% ao redor de +0,5 dB:
/// mantém a forma da referência, sem corte fundo, e o
/// loudness percebido fica parelho entre os presets. No
/// Heavy Metal o médio da referência (+9 dB) é limitado a
/// +5 dB antes da compressão, para não estourar.
///
/// Carro, Celular, Fone de ouvido, Graves fortes e Voz
/// clara são do app (não existem na referência), desenhados
/// no mesmo critério de loudness. Funk deriva da média de
/// Hip Hop e Dance já adaptados.
///
/// Revisão de headroom: nenhum preset passa de
/// [kEqMaxBoostDb] em banda nenhuma. Antes, Carro, Pop, Hip
/// Hop e Jazz reforçavam +2 dB, Dance +2,5 dB, Funk +3 dB e
/// Graves fortes +3,5 dB — acima da folga de pico das
/// músicas (-1,5 dB), então em música densa o limitador do
/// aparelho segurava o corpo e o preset soava mais baixo/
/// abafado que o Padrão. O reforço que passava do teto foi
/// aparado só na banda ofensora (não a curva inteira, que
/// derrubaria o loudness): o caráter fica — Graves fortes
/// continua com a prateleira de graves mais alta em relação
/// aos médios — e o loudness percebido segue parelho. Em
/// Celular, Voz clara, Graves fortes e Hip Hop reforçavam
/// bandas vizinhas juntas e a soma na sobreposição dos
/// filtros passava do teto; a banda vizinha desceu 0,5 dB.
const Map<String, List<double>> kEqPresets = {
  'Padrão': [0, 0, 0, 0, 0],
  'Normal': [1.5, 0, 0, 0, 1.5],
  'Carro': [1.5, 0.5, -0.5, 0.5, 1],
  'Celular': [-3, 0, 0.5, 1.5, 0],
  'Fone de ouvido': [1.5, 0, -0.5, 0.5, 1.5],
  'Graves fortes': [1.5, 1, -0.5, -0.5, -0.5],
  'Voz clara': [-2.5, -1, 1, 1.5, -0.5],
  'Pop': [-1, 0.5, 1.5, 0, -1.5],
  'Rock': [1.5, 0.5, -1.5, 0.5, 1.5],
  'Hip Hop': [1.5, 0.5, -1, 0, 1],
  'Funk': [1.5, 0, -0.5, 0.5, 0],
  'Dance': [1.5, -1, 0, 1.5, -0.5],
  'Jazz': [1.5, 0.5, -2, 0.5, 1.5],
  'Clássica': [1.5, 0.5, -2, 1, 1],
  'Folk': [1.5, 0, 0, 1, -0.5],
  'Heavy Metal': [1, -1, 1.5, 0, -1.5],
};

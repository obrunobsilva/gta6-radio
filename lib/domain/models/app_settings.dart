/// Fonte das músicas. [internal] é a cópia importada para dentro do
/// app (recomendada); ZIP/pasta externos seguem como alternativa.
enum MusicSourceType { folder, zipFile, internal }

/// Configurações persistidas. Aleatório, começar no meio da música e
/// abrir na última estação não são opções: são a identidade do app,
/// sem desligar. O volume é do dispositivo e o som é o
/// natural das músicas, sem ganho extra.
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
/// normalizadas a -14 LUFS com pico em -1,5 dB. O teto já
/// foi +1,5 dB (toda a folga), mas os filtros das bandas
/// vizinhas se sobrepõem e somam na transição, então o
/// pico real passava da folga e o limitador do aparelho
/// segurava o corpo da música: no celular, sair do Padrão
/// para o Carro ABAIXAVA o volume, porque o reforço de
/// 60 Hz quase não sai no alto-falante pequeno, mas domina
/// o pico que dispara o limitador. +1 dB deixa margem para
/// a sobreposição sem acordar o limitador.
const double kEqMaxBoostDb = 1;

/// Teto do loudness percebido de uma curva, em dB ponderados
/// (médios/presença pesam mais no ouvido). Sem isto, o
/// Personalizado com tudo reforçado tocava bem mais alto que
/// os presets e voltar ao Padrão derrubava o volume muito
/// além do desenho da curva.
const double kEqMaxLoudnessDb = 0.45;
const List<double> _kEqLoudnessWeights = [
  0.08,
  0.22,
  0.30,
  0.30,
  0.10,
];

/// Loudness percebido aproximado da curva, em dB ponderados.
double eqLoudnessDb(List<double> gainsDb) {
  if (gainsDb.length != _kEqLoudnessWeights.length) return 0;
  var total = 0.0;
  for (var i = 0; i < gainsDb.length; i++) {
    final gain = gainsDb[i].isFinite ? gainsDb[i] : 0.0;
    total += gain * _kEqLoudnessWeights[i];
  }
  return total;
}

/// Compensação de headroom e loudness, sobretudo para o
/// Personalizado, onde o usuário pode pedir +10 dB: reforço
/// acima do teto é cortado banda a banda (descer a curva
/// inteira pelo excesso derrubava o volume todo ao subir
/// uma banda só), e se mesmo assim a curva soaria alta
/// demais, ela desce pelo excesso de loudness. Os presets
/// prontos já nascem dentro dos tetos e passam sem
/// compensação, então trocar de preset muda o timbre, não
/// o volume.
List<double> eqGainsWithHeadroom(List<double> gainsDb) {
  if (gainsDb.isEmpty) return const [];
  // NaN/infinito não entra na conta nem sai para o efeito:
  // vira 0 dB, senão o máximo e a curva inteira viram NaN.
  var gains = [
    for (final gain in gainsDb)
      gain.isFinite
          ? gain.clamp(kEqMinDb, kEqMaxBoostDb).toDouble()
          : 0.0,
  ];
  final loudnessExcess = eqLoudnessDb(gains) - kEqMaxLoudnessDb;
  if (loudnessExcess > 0) {
    gains = [for (final gain in gains) gain - loudnessExcess];
  }
  return gains;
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
/// Conjunto clássico de multimídia: Padrão, Carro, Pop,
/// Rock, Jazz e Clássica, além do Personalizado. Presets de
/// aparelho e os demais de gênero saíram — quem tinha um
/// deles salvo cai para o Padrão no load (ver
/// [kEqRemovedPresets]), sem perder o Personalizado.
///
/// Desenhos dos presets clássicos de renome, fora do padrão
/// Android: Rock e Pop mapeados dos valores publicados do
/// VLC/VideoLAN (equalizer_presets.h, 10 bandas); Jazz e
/// Clássica no desenho dos presets do iTunes/iPod (Apple) —
/// Clássica em V, Jazz o mesmo V mais suave, com menos
/// presença e graves-médios mais cheios; Carro é a
/// compensação tipo loudness das multimídias Sony/Pioneer
/// (pontas reforçadas, médios recuados).
///
/// Tudo comprimido para as 5 bandas sem cortar os médios:
/// o V dos desenhos clássicos vira reforço relativo das
/// pontas, com o médio em 0 — cortar o médio (-0,5/-1 dB)
/// derrubava o loudness percebido no alto-falante do
/// celular, onde é o médio/presença que se ouve, e o
/// preset de reforço tocava mais baixo que o Padrão.
/// Nenhum preset passa de [kEqMaxBoostDb] e o loudness
/// percebido de todos fica entre +0,2 e +0,39 dB acima do
/// Padrão: trocar de preset muda o timbre, nunca abaixa.
const Map<String, List<double>> kEqPresets = {
  'Padrão': [0, 0, 0, 0, 0],
  'Carro': [1, 0.5, 0, 0.5, 0.5],
  'Pop': [0, 0.5, 1, 0, -0.5],
  'Rock': [1, 0, 0, 0.5, 1],
  'Jazz': [0.5, 0.5, 0, 0, 0.5],
  'Clássica': [0.5, 0, 0, 0.5, 1],
};

/// Presets que existiram e foram removidos. Quem tinha um
/// deles salvo volta para o Padrão (ganhos zerados) em vez
/// de virar Personalizado com a curva antiga.
const Set<String> kEqRemovedPresets = {
  'Normal',
  'Celular',
  'Fone de ouvido',
  'Graves fortes',
  'Voz clara',
  'Heavy Metal',
  'Hip Hop',
  'Funk',
  'Dance',
  'Folk',
};

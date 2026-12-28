import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';

import '../core/utils/shuffle_bag.dart';
import '../core/utils/tune_point.dart';
import '../data/music_library.dart';
import '../data/settings_repository.dart';
import '../data/stations_catalog.dart';
import '../domain/models/app_settings.dart';
import '../domain/models/station.dart';
import '../domain/models/track_ref.dart';
import 'equalizer_service.dart';
import 'radio_audio_handler.dart';
import 'tuning_noise.dart';

/// Onde a estação estava ao sair dela: ela "continua tocando" e a
/// posição avança pelo tempo fora.
class _StationMemory {
  _StationMemory({
    required this.track,
    required this.position,
    required this.leftAt,
    required this.duration,
  });

  final TrackRef track;
  final Duration position;
  final DateTime leftAt;
  final Duration? duration;
}

/// Sintonia, loop embaralhado, ponto aleatório e memória por estação.
/// Aleatório e entrar no meio da música são fixos, sem opção de desligar.
class RadioController extends ChangeNotifier {
  RadioController({required this.handler, required this.equalizer})
      : player = handler.player;

  final RadioAudioHandler handler;
  final EqualizerService equalizer;
  final TuningNoise _noise = TuningNoise();
  final AudioPlayer player;
  final SettingsRepository _settingsRepo = SettingsRepository();
  final Random _random = Random();

  AppSettings settings = const AppSettings();
  MusicLibrary? library;
  String? errorMessage;
  bool loading = true;

  Station? currentStation;
  TrackRef? currentTrack;
  bool get isPlaying => player.playing;

  final Map<String, ShuffleBag<TrackRef>> _bags = {};
  final Map<String, _StationMemory> _memory = {};
  final List<TrackRef> _history = [];
  StreamSubscription<ProcessingState>? _stateSub;
  StreamSubscription<bool>? _playingSub;

  /// Invalida carregamentos anteriores: sem isso, trocar de estação
  /// rápido fazia a música antiga carregar depois e "roubar" a tela.
  int _generation = 0;

  /// Arrasto da fileira em andamento: música cortada e chiado em
  /// loop desde o início do arrasto, como sintonizar rádio de
  /// verdade. A origem fica guardada para retomar se ele voltar
  /// para a mesma estação.
  bool _dragTuning = false;
  Station? _dragOriginStation;
  TrackRef? _dragOriginTrack;
  bool _dragWasPlaying = false;
  Duration _dragOriginPosition = Duration.zero;
  Duration? _dragOriginDuration;
  DateTime? _dragStartedAt;

  /// Estações da fileira (catálogo menos desligadas). Nunca vazia:
  /// persistência corrompida cai para o catálogo inteiro.
  List<Station> get visibleStations {
    final visible = kStations
        .where((s) => !settings.disabledStationIds.contains(s.id))
        .toList();
    return visible.isEmpty ? List<Station>.of(kStations) : visible;
  }

  int trackCountOf(String stationId) =>
      library?.tracksOf(stationId).length ?? 0;

  Future<void> init() async {
    settings = await _settingsRepo.load();
    // Estação inicial definida já na abertura: a moldura de seleção
    // aparece de cara, mesmo antes/sem pacote de músicas.
    currentStation = _initialStation();
    await equalizer.init(settings.eqGainsDb);
    await _noise.init();

    handler.onSkipNext = next;
    handler.onSkipPrevious = previous;
    _playingSub = player.playingStream.listen((_) => notifyListeners());
    _stateSub = player.processingStateStream.listen((state) {
      if (state == ProcessingState.completed && !_dragTuning) {
        // Fim da música: próxima do loop, do começo. Durante o
        // arrasto quem decide é o assento da fileira.
        unawaited(_advance(fromStart: true));
      }
    });

    await rescan(autoTune: true);
    loading = false;
    notifyListeners();
  }

  /// (Re)varre o pacote; [autoTune] sintoniza ao abrir o app.
  Future<void> rescan({bool autoTune = false}) async {
    errorMessage = null;
    library = MusicLibrary(
      settings: settings,
      stationIds: kStations.map((s) => s.id).toSet(),
    );
    try {
      await library!.scan();
    } catch (e) {
      errorMessage = _friendlyError(e);
      // Sem pacote válido a fileira continua com uma estação
      // selecionada (moldura visível), não fica órfã.
      if (currentStation == null ||
          !visibleStations.any((s) => s.id == currentStation!.id)) {
        currentStation = _initialStation();
      }
      notifyListeners();
      return;
    }
    _bags.clear();
    _memory.clear();
    if (autoTune) {
      final wanted = stationById(settings.lastStationId ?? '');
      final wantedVisible = wanted != null &&
          visibleStations.any((s) => s.id == wanted.id) &&
          trackCountOf(wanted.id) > 0;
      final target = wantedVisible
          ? wanted
          : visibleStations.firstWhere(
              (s) => trackCountOf(s.id) > 0,
              orElse: () => visibleStations.first,
            );
      await tune(target);
    }
    notifyListeners();
  }

  /// Última estação (se estiver visível) ou a primeira.
  Station _initialStation() {
    final wanted = stationById(settings.lastStationId ?? '');
    if (wanted != null && visibleStations.any((s) => s.id == wanted.id)) {
      return wanted;
    }
    return visibleStations.first;
  }

  ShuffleBag<TrackRef> _bagFor(String stationId) {
    return _bags.putIfAbsent(
      stationId,
      () => ShuffleBag<TrackRef>(
        library?.tracksOf(stationId) ?? const [],
        random: _random,
      ),
    );
  }

  void _rememberCurrent() {
    final station = currentStation;
    final track = currentTrack;
    // Sintonia interrompida deixa música da estação antiga na tela:
    // não gravar essa música como memória da estação nova.
    if (station == null || track == null || track.stationId != station.id) {
      return;
    }
    _memory[station.id] = _StationMemory(
      track: track,
      position: player.position,
      leftAt: DateTime.now(),
      duration: player.duration,
    );
  }

  /// Começou a arrastar a fileira (ou tocar numa vizinha): corta a
  /// música e o chiado entra na hora, em loop, até a estação
  /// assentar. Sem chiado disponível, não corta nada — a troca
  /// acontece no assento, como antes.
  void beginStationDrag() {
    if (_dragTuning ||
        currentStation == null ||
        currentTrack == null ||
        !_noise.available) {
      return;
    }
    _dragTuning = true;
    _dragOriginStation = currentStation;
    _dragOriginTrack = currentTrack;
    // Chiado tocando = música estava entrando (sintonia anterior
    // interrompida pelo arrasto), não pausa do usuário.
    _dragWasPlaying = player.playing || _noise.looping;
    _dragOriginPosition = player.position;
    _dragOriginDuration = player.duration;
    _dragStartedAt = DateTime.now();
    // Invalida carregamento em curso: quem manda agora é o arrasto.
    _generation++;
    _rememberCurrent();
    unawaited(_noise.startLoop());
    unawaited(player.pause());
  }

  /// A fileira assentou em [station]: a música dela entra junto
  /// com a resolução do chiado. Voltou para a estação de origem,
  /// retoma a música dela de onde ela "estaria tocando".
  Future<void> endStationDrag(Station station) async {
    if (!_dragTuning) {
      await tune(station);
      return;
    }
    final originStation = _dragOriginStation;
    final originTrack = _dragOriginTrack;
    final wasPlaying = _dragWasPlaying;
    final originPosition = _dragOriginPosition;
    final originDuration = _dragOriginDuration;
    final startedAt = _dragStartedAt;
    _clearDrag();
    final backToOrigin = originStation != null &&
        station.id == originStation.id &&
        currentStation?.id == originStation.id &&
        currentTrack != null &&
        currentTrack == originTrack &&
        currentTrack!.stationId == station.id;
    if (!backToOrigin) {
      // force: se o arrasto interrompeu uma sintonia, a estação
      // atual pode ser a assentada mas a música ainda ser da antiga.
      await tune(station, noiseAlreadyRunning: true, force: true);
      return;
    }
    if (wasPlaying && startedAt != null) {
      final advanced = advancedPosition(
        positionWhenLeft: originPosition,
        elapsed: DateTime.now().difference(startedAt),
        duration: originDuration,
      );
      if (advanced == null) {
        // Passou do fim durante o arrasto: próxima do loop.
        await _advance(fromStart: false, withNoise: true);
        return;
      }
      if (advanced > originPosition) await player.seek(advanced);
      await _noise.waitResolution();
      unawaited(player.play());
    } else {
      await _noise.waitResolution();
    }
    _noise.stopAfterOverlap();
    notifyListeners();
  }

  /// Arrasto interrompido sem assento (girar a tela, sair da tela):
  /// volta para a estação de origem.
  Future<void> cancelStationDrag() async {
    final origin = _dragOriginStation;
    if (!_dragTuning || origin == null) return;
    await endStationDrag(origin);
  }

  void _clearDrag() {
    _dragTuning = false;
    _dragOriginStation = null;
    _dragOriginTrack = null;
    _dragWasPlaying = false;
    _dragOriginPosition = Duration.zero;
    _dragOriginDuration = null;
    _dragStartedAt = null;
  }

  /// Sintoniza: entra em ponto aleatório ou continua de onde a
  /// estação "estava tocando". [noiseAlreadyRunning]: o chiado do
  /// arrasto já está tocando e a música entra na resolução dele.
  Future<void> tune(
    Station station, {
    bool noiseAlreadyRunning = false,
    bool force = false,
  }) async {
    if (!force && currentStation?.id == station.id && currentTrack != null) {
      return;
    }
    // Sintonia de fora durante um arrasto assume o controle.
    if (_dragTuning && !noiseAlreadyRunning) _clearDrag();
    // Chiado só em troca de verdade: já havia estação tocando e a
    // nova tem músicas (na abertura e ao trocar o pacote, não).
    final withNoise = noiseAlreadyRunning ||
        (currentStation != null &&
            currentTrack != null &&
            currentStation!.id != station.id &&
            trackCountOf(station.id) > 0);
    if (!withNoise && _noise.looping) unawaited(_noise.stop());
    // Vindo do arrasto, a origem já foi lembrada no início dele —
    // lembrar de novo apagaria o tempo de arrasto da memória.
    if (!noiseAlreadyRunning) _rememberCurrent();
    currentStation = station;
    settings = settings.copyWith(lastStationId: station.id);
    unawaited(_settingsRepo.save(settings));

    final memory = _memory[station.id];
    if (memory != null) {
      final elapsed = DateTime.now().difference(memory.leftAt);
      final advanced = advancedPosition(
        positionWhenLeft: memory.position,
        elapsed: elapsed,
        duration: memory.duration,
      );
      if (advanced != null) {
        await _playTrack(
          memory.track,
          startAt: advanced,
          withNoise: withNoise,
        );
        return;
      }
      // Passou do fim fora dela: próxima do loop, em ponto aleatório.
    }
    await _advance(fromStart: false, withNoise: withNoise);
  }

  /// Próxima do loop, do começo (pular é ação do usuário; ponto
  /// aleatório é só na sintonia).
  Future<void> next() async {
    if (_dragTuning) return;
    await _advance(fromStart: true);
  }

  /// Anterior do histórico da estação atual, do começo.
  Future<void> previous() async {
    if (_dragTuning) return;
    final station = currentStation;
    if (station == null) return;
    while (_history.isNotEmpty &&
        (_history.last == currentTrack ||
            _history.last.stationId != station.id)) {
      _history.removeLast();
    }
    if (_history.isEmpty) {
      await player.seek(Duration.zero);
      return;
    }
    final track = _history.removeLast();
    await _playTrack(track, startAt: Duration.zero);
  }

  Future<void> _advance({required bool fromStart, bool withNoise = false}) async {
    final station = currentStation;
    if (station == null) return;
    final track = _bagFor(station.id).next();
    if (track == null) {
      _generation++;
      currentTrack = null;
      unawaited(_noise.stop());
      await player.stop();
      notifyListeners();
      return;
    }
    await _playTrack(
      track,
      startAt: fromStart ? Duration.zero : null,
      withNoise: withNoise,
    );
  }

  /// Toca [track]. [startAt] null = ponto aleatório no meio da música.
  Future<void> _playTrack(
    TrackRef track, {
    Duration? startAt,
    bool withNoise = false,
  }) async {
    final station = currentStation;
    if (station == null || library == null) return;
    final generation = ++_generation;
    bool stale() =>
        generation != _generation || currentStation?.id != station.id;
    // Com chiado: a estação antiga corta e a música nova carrega
    // em paralelo, com o chiado em loop por cima — vindo do
    // arrasto ele já está tocando; senão começa aqui. Loop cobre
    // carregamento demorado sem buraco de silêncio.
    final noiseOn = withNoise && _noise.available;
    if (noiseOn && !_noise.looping) {
      unawaited(_noise.startLoop());
      await player.pause();
    }
    try {
      final path = await library!.playablePath(track);
      if (stale()) return;
      final duration = await player.setFilePath(path);
      if (stale()) return;
      final start = startAt ?? randomTunePoint(duration ?? Duration.zero);
      if (start > Duration.zero) await player.seek(start);
      if (stale()) return;
      currentTrack = track;
      if (_history.isEmpty || _history.last != track) {
        _history.add(track);
        if (_history.length > 50) _history.removeAt(0);
      }
      handler.showNowPlaying(
        stationId: station.id,
        stationName: station.name,
        trackTitle: track.title,
        duration: duration,
      );
      errorMessage = null;
      notifyListeners();
      // Música entra junto com a resolução do chiado, com overlap
      // curto: o chiado só para depois que ela já começou.
      if (noiseOn) await _noise.waitResolution();
      if (stale()) return;
      // Não aguardar play(): no just_audio o Future só completa ao
      // pausar/terminar; aguardar travaria troca de estação e próxima.
      unawaited(player.play());
      if (noiseOn) _noise.stopAfterOverlap();
    } catch (e) {
      if (stale()) return;
      if (noiseOn) unawaited(_noise.stop());
      errorMessage = _friendlyError(e);
      notifyListeners();
    }
  }

  static String _friendlyError(Object e) {
    final text = e.toString();
    for (final prefix in ['FormatException: ', 'FileSystemException: ']) {
      if (text.startsWith(prefix)) return text.substring(prefix.length);
    }
    return text;
  }

  Future<void> togglePlay() async {
    if (_dragTuning) return;
    if (player.playing) {
      await player.pause();
    } else {
      if (currentTrack == null && currentStation != null) {
        await _advance(fromStart: false);
      } else {
        unawaited(player.play());
      }
    }
    notifyListeners();
  }

  /// Aplica configurações. [persist] false (slider em movimento)
  /// aplica ao vivo sem gravar a cada tick.
  Future<void> updateSettings(
    AppSettings next, {
    bool rescanLibrary = false,
    bool persist = true,
  }) async {
    final sourceChanged = next.sourcePath != settings.sourcePath ||
        next.sourceType != settings.sourceType;
    settings = next;
    if (persist) await _settingsRepo.save(settings);
    await equalizer.applyGains(settings.eqGainsDb);
    notifyListeners();
    if (rescanLibrary || sourceChanged) {
      await rescan();
      if (errorMessage != null) return;
      // Pacote trocou: re-sintoniza a estação atual ou a primeira
      // visível com músicas.
      final current = currentStation;
      final keepCurrent = current != null &&
          visibleStations.any((s) => s.id == current.id) &&
          trackCountOf(current.id) > 0;
      final target = keepCurrent
          ? current
          : visibleStations.firstWhere(
              (s) => trackCountOf(s.id) > 0,
              orElse: () => visibleStations.first,
            );
      currentStation = null;
      currentTrack = null;
      _history.clear();
      await tune(target);
    }
  }

  @override
  void dispose() {
    unawaited(_noise.dispose());
    _stateSub?.cancel();
    _playingSub?.cancel();
    super.dispose();
  }
}

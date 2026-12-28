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
      if (state == ProcessingState.completed) {
        // Fim da música: próxima do loop, do começo.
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
    if (station == null || track == null) return;
    _memory[station.id] = _StationMemory(
      track: track,
      position: player.position,
      leftAt: DateTime.now(),
      duration: player.duration,
    );
  }

  /// Sintoniza: entra em ponto aleatório ou continua de onde a
  /// estação "estava tocando".
  Future<void> tune(Station station) async {
    if (currentStation?.id == station.id && currentTrack != null) return;
    // Chiado só em troca de verdade: já havia estação tocando e a
    // nova tem músicas (na abertura e ao trocar o pacote, não).
    final withNoise = currentStation != null &&
        currentTrack != null &&
        currentStation!.id != station.id &&
        trackCountOf(station.id) > 0;
    _rememberCurrent();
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
        await _playTrack(memory.track,
            startAt: advanced, withNoise: withNoise);
        return;
      }
      // Passou do fim fora dela: próxima do loop, em ponto aleatório.
    }
    await _advance(fromStart: false, withNoise: withNoise);
  }

  /// Próxima do loop, do começo (pular é ação do usuário; ponto
  /// aleatório é só na sintonia).
  Future<void> next() => _advance(fromStart: true);

  /// Anterior do histórico da estação atual, do começo.
  Future<void> previous() async {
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
      await player.stop();
      notifyListeners();
      return;
    }
    await _playTrack(track,
        startAt: fromStart ? Duration.zero : null, withNoise: withNoise);
  }

  /// Toca [track]. [startAt] null = ponto aleatório no meio da música.
  Future<void> _playTrack(TrackRef track,
      {Duration? startAt, bool withNoise = false}) async {
    final station = currentStation;
    if (station == null || library == null) return;
    final generation = ++_generation;
    bool stale() =>
        generation != _generation || currentStation?.id != station.id;
    // Com chiado: a estação antiga corta, o chiado começa na hora e
    // a música nova carrega em paralelo. Se o carregamento demorar
    // mais que um ciclo, o chiado repete até a música estar pronta,
    // para nunca sobrar buraco de silêncio entre chiado e música.
    var loaded = false;
    Future<void>? noiseCycles;
    if (withNoise && _noise.available) {
      await player.pause();
      noiseCycles = () async {
        while (!loaded && !stale()) {
          await _noise.playCycle();
        }
      }();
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
      // Música entra junto com a resolução do chiado.
      loaded = true;
      if (noiseCycles != null) await noiseCycles;
      if (stale()) return;
      // Não aguardar play(): no just_audio o Future só completa ao
      // pausar/terminar; aguardar travaria troca de estação e próxima.
      unawaited(player.play());
    } catch (e) {
      loaded = true;
      if (stale()) return;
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

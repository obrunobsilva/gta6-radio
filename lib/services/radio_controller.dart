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

/// Onde uma estação estava quando você saiu dela.
/// A estação "continua tocando" sem você: ao voltar, a posição
/// avança pelo tempo que passou.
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

/// Cérebro da rádio: sintonia, loop embaralhado, ponto aleatório,
/// memória por estação e persistência. A tela só mostra e aperta botão.
///
/// Identidade do app (sem opção de desligar): aleatório sempre,
/// entrar no meio da música sempre. Você não escolhe música nem ponto.
class RadioController extends ChangeNotifier {
  RadioController({required this.handler, required this.equalizer})
      : player = handler.player;

  final RadioAudioHandler handler;
  final EqualizerService equalizer;
  final AudioPlayer player;
  final SettingsRepository _settingsRepo = SettingsRepository();
  final TuningNoise _noise = TuningNoise();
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
  bool _advancing = false;

  /// Estações visíveis na fileira (catálogo menos as desligadas).
  List<Station> get visibleStations => kStations
      .where((s) => !settings.disabledStationIds.contains(s.id))
      .toList();

  int trackCountOf(String stationId) =>
      library?.tracksOf(stationId).length ?? 0;

  Future<void> init() async {
    settings = await _settingsRepo.load();
    await player.setVolume(settings.volume);
    await equalizer.init(settings.eqGainsDb);

    handler.onSkipNext = next;
    handler.onSkipPrevious = previous;
    _playingSub = player.playingStream.listen((_) => notifyListeners());
    _stateSub = player.processingStateStream.listen((state) {
      if (state == ProcessingState.completed) {
        // Música acabou: a rádio segue para a próxima do loop,
        // do começo, como rádio de verdade.
        unawaited(_advance(fromStart: true));
      }
    });

    await rescan(autoTune: true);
    loading = false;
    notifyListeners();
  }

  /// (Re)varre o pacote de músicas. [autoTune] sintoniza a última
  /// estação (ou a primeira com músicas) ao abrir o app.
  Future<void> rescan({bool autoTune = false}) async {
    errorMessage = null;
    library = MusicLibrary(
      settings: settings,
      stationIds: kStations.map((s) => s.id).toSet(),
    );
    try {
      await library!.scan();
    } catch (e) {
      errorMessage = e.toString().replaceFirst('FormatException: ', '');
      notifyListeners();
      return;
    }
    _bags.clear();
    _memory.clear();
    if (autoTune) {
      final wanted = settings.rememberLastStation
          ? stationById(settings.lastStationId ?? '')
          : null;
      final target = (wanted != null && trackCountOf(wanted.id) > 0)
          ? wanted
          : visibleStations.firstWhere(
              (s) => trackCountOf(s.id) > 0,
              orElse: () => visibleStations.first,
            );
      await tune(target, playNoise: false);
    }
    notifyListeners();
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

  /// Sintoniza uma estação: entra no meio de uma música, em ponto
  /// aleatório — ou continua de onde ela "estava tocando" sem você.
  Future<void> tune(Station station, {bool playNoise = true}) async {
    if (currentStation?.id == station.id && currentTrack != null) return;
    _rememberCurrent();
    currentStation = station;
    settings = settings.copyWith(lastStationId: station.id);
    unawaited(_settingsRepo.save(settings));

    if (playNoise && settings.tuningNoise) {
      unawaited(_noise.play());
    }

    final memory = _memory[station.id];
    if (memory != null) {
      final elapsed = DateTime.now().difference(memory.leftAt);
      final advanced = advancedPosition(
        positionWhenLeft: memory.position,
        elapsed: elapsed,
        duration: memory.duration,
      );
      if (advanced != null) {
        await _playTrack(memory.track, startAt: advanced);
        return;
      }
      // Passou do fim enquanto você estava fora: próxima do loop,
      // entrando no meio, como sintonia nova.
    }
    await _advance(fromStart: false);
  }

  /// Próxima música do loop embaralhado da estação atual.
  /// Botão "próxima" entra no meio também? Não: pular é ação sua,
  /// então a próxima começa do começo, como apertar next no carro.
  Future<void> next() => _advance(fromStart: true);

  /// Volta para a música anterior do histórico (do começo).
  Future<void> previous() async {
    if (_history.length < 2) {
      await player.seek(Duration.zero);
      return;
    }
    _history.removeLast(); // a atual
    final track = _history.last;
    await _playTrack(track, startAt: Duration.zero);
  }

  Future<void> _advance({required bool fromStart}) async {
    final station = currentStation;
    if (station == null || _advancing) return;
    _advancing = true;
    try {
      final track = _bagFor(station.id).next();
      if (track == null) {
        currentTrack = null;
        await player.stop();
        notifyListeners();
        return;
      }
      await _playTrack(track, startAt: fromStart ? Duration.zero : null);
    } finally {
      _advancing = false;
    }
  }

  /// Toca [track]. [startAt] null = ponto aleatório no meio da música.
  Future<void> _playTrack(TrackRef track, {Duration? startAt}) async {
    final station = currentStation;
    if (station == null || library == null) return;
    try {
      final path = await library!.playablePath(track);
      final duration = await player.setFilePath(path);
      final start = startAt ?? randomTunePoint(duration ?? Duration.zero);
      if (start > Duration.zero) await player.seek(start);
      currentTrack = track;
      if (_history.isEmpty || _history.last != track) {
        _history.add(track);
        if (_history.length > 50) _history.removeAt(0);
      }
      handler.showNowPlaying(
        stationName: station.name,
        trackTitle: track.title,
        duration: duration,
      );
      errorMessage = null;
      notifyListeners();
      await player.play();
    } catch (e) {
      errorMessage = e.toString().replaceFirst('FormatException: ', '');
      notifyListeners();
    }
  }

  Future<void> togglePlay() async {
    if (player.playing) {
      await player.pause();
    } else {
      if (currentTrack == null && currentStation != null) {
        await _advance(fromStart: false);
      } else {
        await player.play();
      }
    }
    notifyListeners();
  }

  /// Aplica e persiste novas configurações.
  Future<void> updateSettings(AppSettings next, {bool rescanLibrary = false}) async {
    final sourceChanged = next.sourcePath != settings.sourcePath ||
        next.sourceType != settings.sourceType;
    settings = next;
    await _settingsRepo.save(settings);
    await player.setVolume(settings.volume);
    await equalizer.applyGains(settings.eqGainsDb);
    notifyListeners();
    if (rescanLibrary || sourceChanged) {
      await rescan();
      // Se a estação atual sumiu da fileira ou ficou sem músicas,
      // sintoniza a primeira visível com músicas.
      final current = currentStation;
      if (current == null ||
          settings.disabledStationIds.contains(current.id)) {
        final fallback = visibleStations.firstWhere(
          (s) => trackCountOf(s.id) > 0,
          orElse: () => visibleStations.first,
        );
        currentStation = null;
        currentTrack = null;
        await tune(fallback, playNoise: false);
      }
    }
  }

  @override
  void dispose() {
    _stateSub?.cancel();
    _playingSub?.cancel();
    unawaited(_noise.dispose());
    super.dispose();
  }
}

void unawaited(Future<void> future) {}

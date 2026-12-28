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

  /// Token de geração: cada sintonia/play novo invalida carregamentos
  /// anteriores ainda em andamento. Sem isso, trocar de estação rápido
  /// fazia a música antiga terminar de carregar depois e "roubar" a tela.
  int _generation = 0;

  /// Estações visíveis na fileira (catálogo menos as desligadas).
  /// Nunca vazia: se tudo estiver desligado (persistência corrompida),
  /// mostra o catálogo inteiro em vez de quebrar a tela.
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
      errorMessage = _friendlyError(e);
      notifyListeners();
      return;
    }
    _bags.clear();
    _memory.clear();
    if (autoTune) {
      final wanted = settings.rememberLastStation
          ? stationById(settings.lastStationId ?? '')
          : null;
      // A última estação só vale se ela ainda estiver na fileira.
      final wantedVisible = wanted != null &&
          visibleStations.any((s) => s.id == wanted.id) &&
          trackCountOf(wanted.id) > 0;
      final target = wantedVisible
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
  /// Histórico de outra estação não entra: "anterior" é da estação atual.
  Future<void> previous() async {
    final station = currentStation;
    if (station == null) return;
    // Remove a atual e qualquer entrada de outra estação no topo.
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

  Future<void> _advance({required bool fromStart}) async {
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
    await _playTrack(track, startAt: fromStart ? Duration.zero : null);
  }

  /// Toca [track]. [startAt] null = ponto aleatório no meio da música.
  Future<void> _playTrack(TrackRef track, {Duration? startAt}) async {
    final station = currentStation;
    if (station == null || library == null) return;
    final generation = ++_generation;
    bool stale() =>
        generation != _generation || currentStation?.id != station.id;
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
      // NÃO aguardar play(): no just_audio esse Future só completa
      // quando a música pausa/termina. Aguardar aqui travava a troca
      // de estação e o botão próxima durante a música inteira.
      unawaited(player.play());
    } catch (e) {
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

  /// Aplica novas configurações. [persist] false é para sliders em
  /// movimento: aplica ao vivo (volume/EQ) sem gravar no disco a cada
  /// tick — quem chama persiste no onChangeEnd.
  Future<void> updateSettings(
    AppSettings next, {
    bool rescanLibrary = false,
    bool persist = true,
  }) async {
    final sourceChanged = next.sourcePath != settings.sourcePath ||
        next.sourceType != settings.sourceType;
    settings = next;
    if (persist) await _settingsRepo.save(settings);
    await player.setVolume(settings.volume.clamp(0.0, 1.0));
    await equalizer.applyGains(settings.eqGainsDb);
    notifyListeners();
    if (rescanLibrary || sourceChanged) {
      await rescan();
      if (errorMessage != null) return;
      // Pacote novo: a música atual veio do pacote antigo. Re-sintoniza
      // a estação atual (se ainda visível e com músicas) ou cai para a
      // primeira visível com músicas.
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
      await tune(target, playNoise: false);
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

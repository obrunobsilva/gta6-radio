import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';

import '../core/utils/shuffle_bag.dart';
import '../core/utils/tune_point.dart';
import '../data/music_library.dart';
import '../data/package_importer.dart';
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

/// Pré-carga da estação provável durante o arrasto.
class _Preload {
  _Preload({
    required this.stationId,
    required this.track,
    required this.fromBag,
    required this.ready,
  });

  final String stationId;
  final TrackRef track;

  /// Veio do saco (peek): consumir no assento.
  final bool fromBag;

  /// True quando carregada e posicionada, pronta para play().
  final Future<bool> ready;
  Duration? duration;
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
  StreamSubscription<int?>? _indexSub;
  StreamSubscription<Duration?>? _durationSub;
  StreamSubscription<PlaybackEvent>? _eventSub;

  /// Invalida carregamentos anteriores: sem isso, trocar de estação
  /// rápido fazia a música antiga carregar depois e "roubar" a tela.
  int _generation = 0;

  /// Falhas seguidas ao tocar: zera a cada música que entra.
  int _consecutivePlayErrors = 0;

  /// Arrasto da fileira em andamento: música cortada e chiado em
  /// loop desde o início do arrasto, como sintonizar rádio de
  /// verdade. A origem fica guardada para retomar se ele voltar
  /// para a mesma estação.
  bool _dragTuning = false;

  /// Faixa da estação provável já carregada no player (pausada)
  /// durante o arrasto: no assento é só play(), sem esperar
  /// setFilePath + seek com o chiado tocando.
  _Preload? _preload;
  int _preloadGeneration = 0;

  /// Fila gapless: a próxima música da estação já entra
  /// enfileirada no player (ConcatenatingAudioSource), então a
  /// transição no fim da faixa é imediata, sem o delay de
  /// carregar a próxima só depois que a atual termina — como
  /// numa rádio de verdade.
  Timer? _queueNextTimer;
  ConcatenatingAudioSource? _queue;
  List<TrackRef> _queueTracks = [];
  TrackRef? _queuedNext;
  int _queueGeneration = 0;

  /// Carregamento direto em curso: erro do player nesse período
  /// já é tratado pelo catch de _playTrack, não pelo listener.
  bool _loadingTrack = false;
  int _loadingGeneration = 0;

  /// Efeitos (EQ + ganho) já aplicados com a primeira faixa
  /// preparada. Aplicar na abertura, antes de qualquer fonte
  /// carregar, falhava (parâmetros do efeito só chegam com a
  /// sessão de áudio ativa) e a nova tentativa caía ~2s depois,
  /// no meio da primeira música: era a falha de áudio ao abrir.
  bool _effectsApplied = false;

  /// Fade de entrada/saída no play/pause: retomar cortando seco
  /// fazia clique/falha quando o efeito reengatava na sessão.
  int _fadeGeneration = 0;

  /// Pausa pedida pelo usuário (tela ou sistema): sintonia,
  /// assento, próxima/anterior e fim de faixa não dão autoplay
  /// por cima dela. Só o play do usuário limpa. Abertura começa
  /// falsa, então o autoTune toca como sempre.
  bool _userPausedIntent = false;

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

  /// Pacote de músicas carregado (qualquer estação, mesmo
  /// desligada na fileira): é o que liga o título do topo.
  bool get hasMusicPackage => (library?.totalTracks ?? 0) > 0;

  Future<void> init() async {
    settings = await _settingsRepo.load();
    // Estação inicial definida já na abertura: a moldura de seleção
    // aparece de cara, mesmo antes/sem pacote de músicas.
    currentStation = _initialStation();
    // Chiado inicializa em paralelo: efeito de áudio lento ou
    // travado na abertura (EQ/ganho) não pode atrasar nem
    // impedir o chiado de ficar pronto.
    final noiseInit = _noise.init(
      volumeGainEnabled: settings.volumeGainEnabled,
    );
    // EQ/ganho NÃO aplicam aqui: sem fonte carregada os
    // parâmetros do efeito ainda não existem, a aplicação
    // falhava e o retry entrava no meio da primeira música.
    // Quem aplica é o primeiro _playTrack, com a faixa já
    // preparada e antes do play().
    await noiseInit;

    handler.onSkipNext = next;
    handler.onSkipPrevious = previous;
    handler.onPlayRequest = playWithFade;
    handler.onPauseRequest = pauseWithFade;
    _playingSub = player.playingStream.listen((_) => notifyListeners());
    _stateSub = player.processingStateStream.listen((state) {
      if (state == ProcessingState.completed &&
          !_dragTuning &&
          !_loadingTrack &&
          !_userPausedIntent) {
        // Fim da música: próxima do loop, do começo. Durante o
        // arrasto quem decide é o assento da fileira.
        unawaited(_advance(fromStart: true));
      }
    });

    _indexSub = player.currentIndexStream.listen(_onQueueIndex);
    _durationSub = player.durationStream.listen((duration) {
      // Duração da faixa que acabou de entrar pela fila gapless
      // (na promoção ela ainda pode ser a da faixa anterior).
      final station = currentStation;
      final track = currentTrack;
      if (_dragTuning || _loadingTrack) return;
      if (station == null || track == null || duration == null) return;
      if (track.stationId != station.id) return;
      handler.showNowPlaying(
        stationId: station.id,
        stationName: station.name,
        trackTitle: track.title,
        duration: duration,
      );
    });
    _eventSub = player.playbackEventStream.listen(
      (_) {},
      onError: _onPlayerError,
    );

    // Resto de importação interrompida sai antes da varredura:
    // sem isso a pasta temporária órfã ficava para sempre e uma
    // troca interrompida no meio não se recuperava na abertura.
    try {
      await PackageImporter().cleanStaleTemp();
    } catch (_) {
      // Best-effort: resto órfão não impede a rádio de abrir.
    }
    await rescan(autoTune: true);
    loading = false;
    notifyListeners();
  }

  /// Libera a tela de carregamento se o init falhar no meio:
  /// erro na abertura não pode prender o app no loading.
  void finishLoading() {
    loading = false;
    notifyListeners();
  }

  /// (Re)varre o pacote; [autoTune] sintoniza ao abrir o app.
  Future<void> rescan({bool autoTune = false}) async {
    _queueNextTimer?.cancel();
    // Carregamento em curso é da biblioteca antiga: invalida
    // para ele não pousar depois da varredura nova.
    _generation++;
    if (_dragTuning) {
      _clearDrag();
      unawaited(_noise.stop());
    }
    _preload = null;
    _preloadGeneration++;
    _clearQueue();
    errorMessage = null;
    // Fecha a fonte da biblioteca anterior: sem isso cada rescan
    // vazava um descritor de arquivo do pacote externo.
    await library?.close();
    library = MusicLibrary(
      settings: settings,
      stationIds: kStations.map((s) => s.id).toSet(),
    );
    try {
      await library!.scan();
    } catch (e) {
      errorMessage = _friendlyError(e);
      // Scan falhou: fila já foi limpa, então faixa atual e
      // player param junto — senão a música antiga seguia
      // tocando fora da fila e o fim dela caía no vazio.
      library = null;
      currentTrack = null;
      _bags.clear();
      _memory.clear();
      _history.clear();
      unawaited(_noise.stop());
      unawaited(player.stop());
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
    _history.clear();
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
  /// música e o chiado contínuo entra na hora, até a estação
  /// assentar. Sem chiado disponível, não corta nada — a troca
  /// acontece no assento, como antes.
  void beginStationDrag() {
    // Chiado desligado: arrasto não corta a música; a troca
    // acontece direto no assento, via tune().
    if (!settings.tuningNoiseEnabled ||
        _dragTuning ||
        currentStation == null ||
        currentTrack == null) {
      return;
    }
    if (!_noise.available) {
      // Chiado não inicializou na abertura: não corta a música
      // neste arrasto, mas tenta inicializar de novo para o
      // próximo — sem isso ele ficava morto até reabrir o app.
      unawaited(_noise.init());
      return;
    }
    // Timer do gapless não pode enfileirar no meio do arrasto:
    // ele pegaria a estação antiga (ou a nova, ainda sem
    // assento) e a fila ficava de outra estação.
    _queueNextTimer?.cancel();
    _dragTuning = true;
    _cancelFade();
    _dragOriginStation = currentStation;
    _dragOriginTrack = currentTrack;
    // Chiado tocando = música estava entrando (sintonia anterior
    // interrompida pelo arrasto), não pausa do usuário.
    _dragWasPlaying =
        !_userPausedIntent && (player.playing || _noise.looping);
    _dragOriginPosition = player.position;
    _dragOriginDuration = player.duration;
    _dragStartedAt = DateTime.now();
    _preload = null;
    _preloadGeneration++;
    // Invalida carregamento em curso: quem manda agora é o arrasto.
    _generation++;
    _rememberCurrent();
    unawaited(_noise.startLoop());
    unawaited(player.pause());
  }

  /// Pré-carrega a faixa de [station] (provável destino do
  /// arrasto/toque) pausada e já posicionada. Cruzar para outra
  /// estação troca a pré-carga; voltar para a origem pré-carrega
  /// a música dela. Sem consumir o saco: só no assento.
  void preloadStation(Station station) {
    if (!_dragTuning || library == null) return;
    if (_preload?.stationId == station.id) return;
    final selection = _selectFor(station);
    if (selection == null) {
      _preload = null;
      _preloadGeneration++;
      return;
    }
    final (track, startAt, fromBag) = selection;
    final generation = ++_preloadGeneration;
    late final _Preload preload;
    preload = _Preload(
      stationId: station.id,
      track: track,
      fromBag: fromBag,
      ready: _loadPreload(
        track,
        startAt: startAt,
        generation: generation,
        onDuration: (d) => preload.duration = d,
      ),
    );
    _preload = preload;
  }

  Future<bool> _loadPreload(
    TrackRef track, {
    required Duration? startAt,
    required int generation,
    required void Function(Duration?) onDuration,
  }) async {
    bool stale() => generation != _preloadGeneration;
    try {
      // Tetos: extração/fonte travadas viram falha da
      // pré-carga, não chiado em loop esperando para sempre.
      final path = await library!
          .playablePath(track)
          .timeout(const Duration(seconds: 15));
      if (stale()) return false;
      // Fila de uma faixa: no assento dá para enfileirar a
      // próxima atrás dela e a transição seguinte já é gapless.
      final queue = ConcatenatingAudioSource(
        children: [AudioSource.file(path)],
      );
      _queue = queue;
      _queueTracks = [track];
      _queuedNext = null;
      _queueGeneration++;
      final duration = await player
          .setAudioSource(queue, initialPosition: startAt)
          .timeout(const Duration(seconds: 10));
      onDuration(duration);
      if (stale()) return false;
      var position = startAt ?? Duration.zero;
      if (startAt == null) {
        // Ponto aleatório precisa da duração: seek ainda no
        // arrasto, não no assento.
        position = randomTunePoint(duration ?? Duration.zero);
        if (position > Duration.zero) {
          await player
              .seek(position)
              .timeout(const Duration(seconds: 10));
        }
      }
      // Pronta de verdade só com buffer depois do seek: dar
      // play() com o buffer ainda enchendo gerava pipocadinhas
      // nos primeiros segundos, até o buffer estabilizar.
      await _waitBuffered(position, duration: duration, stale: stale);
      return !stale();
    } catch (_) {
      // Pré-carga falhou: o assento cai para o carregamento normal.
      return false;
    }
  }

  /// Espera a pré-carga com teto: travada, ela é invalidada e
  /// o assento/sintonia cai para o carregamento normal, sem
  /// chiado ou loading presos esperando.
  Future<bool> _awaitPreload(_Preload preload) async {
    try {
      return await preload.ready.timeout(
        const Duration(seconds: 10),
      );
    } catch (_) {
      if (_preload == preload) {
        _preload = null;
        _preloadGeneration++;
      }
      return false;
    }
  }

  /// Efeitos (EQ + ganho) na primeira faixa preparada, antes
  /// do play dela. Falhou, a próxima sintonia tenta de novo —
  /// inclusive pelo caminho da pré-carga, que antes pulava
  /// esta etapa e o efeito nunca entrava.
  Future<void> _applyEffectsIfNeeded() async {
    if (_effectsApplied) return;
    try {
      // Sem retry em segundo plano (ver EqualizerService):
      // nada de efeito reaplicando no meio da música.
      _effectsApplied = await equalizer
          .init(
            settings.eqGainsDb,
            volumeGainEnabled: settings.volumeGainEnabled,
          )
          .timeout(const Duration(seconds: 2));
    } catch (_) {
      // Efeito lento não trava a sintonia.
      _effectsApplied = false;
    }
  }

  /// Faixa e ponto de entrada de [station], como a sintonia
  /// escolheria, sem consumir o saco. Null sem músicas.
  (TrackRef, Duration?, bool)? _selectFor(Station station) {
    if (station.id == _dragOriginStation?.id &&
        _dragOriginTrack != null &&
        _dragStartedAt != null) {
      final advanced = advancedPosition(
        positionWhenLeft: _dragOriginPosition,
        elapsed: DateTime.now().difference(_dragStartedAt!),
        duration: _dragOriginDuration,
      );
      if (advanced != null) return (_dragOriginTrack!, advanced, false);
      // Passou do fim durante o arrasto: próxima do loop.
    } else {
      final memory = _memory[station.id];
      if (memory != null) {
        final advanced = advancedPosition(
          positionWhenLeft: memory.position,
          elapsed: DateTime.now().difference(memory.leftAt),
          duration: memory.duration,
        );
        if (advanced != null) return (memory.track, advanced, false);
      }
    }
    final track = _bagFor(station.id).peek();
    if (track == null) return null;
    return (track, null, true);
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
    final wasPlaying = _dragWasPlaying && !_userPausedIntent;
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
    final preload = _preload;
    if (preload != null &&
        preload.stationId == station.id &&
        preload.track == originTrack) {
      // Origem pré-carregada ao cruzar de volta: só play().
      final generation = _generation;
      if (await _awaitPreload(preload)) {
        if (generation != _generation) return;
        _preload = null;
        _consecutivePlayErrors = 0;
        errorMessage = null;
        await _applyEffectsIfNeeded();
        if (generation != _generation) return;
        if (wasPlaying) await _entryPlay();
        unawaited(_noise.resolve());
        notifyListeners();
        _scheduleQueueNext();
        return;
      }
      // Pré-carga da origem não ficou pronta: a fonte do
      // player pode ter sido trocada por ela, então retomar
      // com seek/play aqui tocaria a faixa errada (ou nada).
      // Recarrega a origem pela sintonia normal.
      await tune(station, noiseAlreadyRunning: true, force: true);
      return;
    } else if (preload != null) {
      // Pré-carga de outra estação trocou a fonte do player:
      // recarregar a origem pela sintonia normal.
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
      if (advanced > originPosition) {
        await player.seek(advanced);
        await _waitBuffered(
          advanced,
          duration: originDuration,
          stale: () => _dragTuning,
        );
      }
      await _entryPlay();
    }
    // Chiado resolve junto com a música que (re)entra, sem buraco.
    unawaited(_noise.resolve());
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
    if (!force &&
        currentStation?.id == station.id &&
        currentTrack != null &&
        currentTrack!.stationId == station.id) {
      return;
    }
    // Capturada no início: outra sintonia/arrasto/rescan no
    // meio da espera da pré-carga invalida esta, que aborta
    // em vez de pousar por cima da mais nova.
    final generation = ++_generation;
    // Sintonia de fora durante um arrasto assume o controle.
    if (_dragTuning && !noiseAlreadyRunning) _clearDrag();
    // Chiado só em troca de verdade: já havia estação tocando e a
    // nova tem músicas (na abertura e ao trocar o pacote, não).
    final withNoise = settings.tuningNoiseEnabled &&
        (noiseAlreadyRunning ||
            (currentStation != null &&
                currentTrack != null &&
                currentStation!.id != station.id &&
                trackCountOf(station.id) > 0));
    if (!withNoise && _noise.looping) unawaited(_noise.stop());
    // Vindo do arrasto, a origem já foi lembrada no início dele —
    // lembrar de novo apagaria o tempo de arrasto da memória.
    if (!noiseAlreadyRunning) _rememberCurrent();
    currentStation = station;
    settings = settings.copyWith(lastStationId: station.id);
    unawaited(_settingsRepo.save(settings));

    _cancelFade();
    // Pré-carga do arrasto pronta: assentou, play() imediato com
    // o chiado resolvendo por cima, sem carregar nada agora.
    final preload = _preload;
    if (preload != null && preload.stationId == station.id) {
      final ready = await _awaitPreload(preload);
      if (generation != _generation ||
          currentStation?.id != station.id) {
        return;
      }
      if (ready) {
        _preload = null;
        if (preload.fromBag) _bagFor(station.id).next();
        currentTrack = preload.track;
        if (_history.isEmpty || _history.last != preload.track) {
          _history.add(preload.track);
          if (_history.length > 50) _history.removeAt(0);
        }
        handler.showNowPlaying(
          stationId: station.id,
          stationName: station.name,
          trackTitle: preload.track.title,
          duration: preload.duration,
        );
        errorMessage = null;
        _consecutivePlayErrors = 0;
        await _applyEffectsIfNeeded();
        if (generation != _generation ||
            currentStation?.id != station.id) {
          return;
        }
        await _entryPlay();
        if (withNoise) unawaited(_noise.resolve());
        notifyListeners();
        _scheduleQueueNext();
        return;
      }
      _preload = null;
    } else if (preload != null) {
      // Pré-carga de outra estação: invalidar para não trocar a
      // fonte do player depois da sintonia.
      _preload = null;
      _preloadGeneration++;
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
    // Próxima já enfileirada: pula direto nela, sem carregar
    // nada — a promoção acontece no listener de índice.
    if (_queuedNext != null && _queue != null) {
      _cancelFade();
      await player.seekToNext();
      // Pausado pelo usuário: pula de faixa, mas não autoplaya.
      if (!_userPausedIntent) {
        unawaited(player.play());
        // Fade interrompido não pode deixar o volume preso
        // abaixo do cheio nem pular de uma vez (clique).
        if (player.volume < 0.99) _rampVolumeToFull();
      }
      return;
    }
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

  void _clearQueue() {
    _queueNextTimer?.cancel();
    _queue = null;
    _queueTracks = [];
    _queuedNext = null;
    _queueGeneration++;
  }

  /// Enfileira a próxima música da estação atual atrás da que
  /// está tocando. Ela vem do saco via peek (só é consumida
  /// quando entra de verdade), então memória, aleatório e loop
  /// continuam valendo igual.
  Future<void> _queueNextTrack({int attempts = 0}) async {
    final station = currentStation;
    final queue = _queue;
    if (station == null || queue == null || library == null) return;
    if (_dragTuning || _queuedNext != null || attempts > 3) return;
    // A fila tem dona: enfileirar faixa de outra estação atrás
    // dela fazia a promoção trocar a tela para a estação errada.
    final queueOwnerId =
        _queueTracks.isEmpty ? station.id : _queueTracks.last.stationId;
    if (queueOwnerId != station.id) return;
    var candidate = _bagFor(station.id).peek();
    if (candidate == null || candidate.stationId != station.id) {
      return;
    }
    if (candidate == currentTrack && trackCountOf(station.id) > 1) {
      // A memória trouxe a faixa que o saco daria de novo: pula
      // ela para não tocar a mesma música duas vezes seguidas.
      _bagFor(station.id).next();
      candidate = _bagFor(station.id).peek();
      if (candidate == null || candidate.stationId != station.id) {
        return;
      }
    }
    final nextCandidate = candidate;
    final generation = _queueGeneration;
    bool stale() =>
        generation != _queueGeneration ||
        _queue != queue ||
        _queuedNext != null ||
        _dragTuning ||
        currentStation?.id != station.id ||
        nextCandidate.stationId != station.id;
    try {
      final path = await library!
          .playablePath(nextCandidate)
          .timeout(const Duration(seconds: 15));
      if (stale()) return;
      await queue.add(AudioSource.file(path));
      if (stale()) {
        // Entrou na fila mas a sintonia/arrasto mudou no meio:
        // tira de volta se a fila ainda é a atual, senão a
        // promoção cairia numa faixa fora da lista.
        if (_queue == queue && queue.length > _queueTracks.length) {
          try {
            await queue.removeAt(queue.length - 1);
          } catch (_) {}
        }
        return;
      }
      _queueTracks.add(nextCandidate);
      _queuedNext = nextCandidate;
    } catch (_) {
      // Próxima ilegível: descarta do saco e enfileira a seguinte.
      if (stale()) return;
      _bagFor(station.id).next();
      unawaited(_queueNextTrack(attempts: attempts + 1));
    }
  }

  /// O player avançou sozinho para a faixa enfileirada (fim da
  /// anterior, sem buraco) ou via seekToNext do botão pular.
  void _onQueueIndex(int? index) {
    if (index == null || _dragTuning) return;
    if (index < 0 || index >= _queueTracks.length) return;
    final track = _queueTracks[index];
    if (track != _queuedNext) return;
    final station = currentStation;
    if (station == null || track.stationId != station.id) return;
    // Era peek: agora consome do saco.
    _bagFor(station.id).next();
    _queuedNext = null;
    _consecutivePlayErrors = 0;
    errorMessage = null;
    // Fim de faixa com pausa pedida no meio do fade não pode
    // autoplayar a enfileirada por cima da intenção.
    if (_userPausedIntent && player.playing) {
      unawaited(player.pause());
    }
    currentTrack = track;
    if (_history.isEmpty || _history.last != track) {
      _history.add(track);
      if (_history.length > 50) _history.removeAt(0);
    }
    handler.showNowPlaying(
      stationId: station.id,
      stationName: station.name,
      trackTitle: track.title,
      duration: player.duration,
    );
    notifyListeners();
    unawaited(_trimQueue(index));
  }

  /// Tira as faixas já tocadas da frente da fila e enfileira a
  /// próxima atrás da atual.
  Future<void> _trimQueue(int index) async {
    final queue = _queue;
    final tracks = _queueTracks;
    final generation = _queueGeneration;
    if (queue == null) return;
    for (var i = 0; i < index; i++) {
      try {
        await queue.removeAt(0);
      } catch (_) {
        break;
      }
      // Fila trocou durante o await: a lista global já é de
      // outra sintonia, não pode perder a faixa da frente.
      if (_queue != queue ||
          !identical(_queueTracks, tracks) ||
          generation != _queueGeneration) {
        return;
      }
      if (tracks.isNotEmpty) tracks.removeAt(0);
    }
    if (_queue == queue && generation == _queueGeneration) {
      _scheduleQueueNext();
    }
  }

  /// Erro do player fora de carregamento direto: normalmente a
  /// faixa enfileirada corrompida ao ser preparada. Descarta ela
  /// e enfileira outra; se a rádio parou, avança o loop.
  void _onPlayerError(Object error) {
    if (_dragTuning || _loadingTrack) return;
    final station = currentStation;
    if (station == null || currentTrack == null) return;
    _consecutivePlayErrors++;
    if (_consecutivePlayErrors > 3) {
      errorMessage = _friendlyError(error);
      // Sem fila: enfileirada corrompida não fica esperando
      // para estourar de novo no fim da faixa atual.
      _clearQueue();
      notifyListeners();
      return;
    }
    final queue = _queue;
    final discarded = _queuedNext;
    // Também pausado: a enfileirada corrompida sai agora, não
    // só quando o usuário der play e ela estourar na entrada.
    if (discarded != null && queue != null) {
      _queuedNext = null;
      _bagFor(station.id).next();
      final tracks = _queueTracks;
      final generation = _queueGeneration;
      unawaited(() async {
        try {
          await queue.removeAt(queue.length - 1);
        } catch (_) {}
        // Fila trocou durante o await: lista global é de outra
        // sintonia e não pode perder a última faixa dela.
        if (_queue != queue ||
            !identical(_queueTracks, tracks) ||
            generation != _queueGeneration) {
          return;
        }
        if (tracks.isNotEmpty && tracks.last == discarded) {
          tracks.removeLast();
        }
        await _queueNextTrack();
      }());
      return;
    }
    unawaited(_advance(fromStart: true));
  }

  Future<void> _advance({
    required bool fromStart,
    bool withNoise = false,
  }) async {
    final station = currentStation;
    if (station == null) return;
    var track = _bagFor(station.id).next();
    if (track != null &&
        track == currentTrack &&
        trackCountOf(station.id) > 1) {
      // Memória/pré-carga trouxe a faixa que o saco daria de
      // novo: pula ela, igual ao enfileiramento gapless.
      track = _bagFor(station.id).next();
    }
    if (track == null) {
      _generation++;
      _clearQueue();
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
    // Carregamento direto assume o player: pré-carga pendente
    // não pode trocar a fonte depois.
    _preload = null;
    _preloadGeneration++;
    final generation = ++_generation;
    bool stale() =>
        generation != _generation || currentStation?.id != station.id;
    // Com chiado: a estação antiga corta e a música nova carrega
    // em paralelo, com o chiado contínuo por cima — vindo do
    // arrasto ele já está tocando; senão começa aqui. Loop cobre
    // carregamento demorado sem buraco de silêncio.
    final noiseOn =
        withNoise && settings.tuningNoiseEnabled && _noise.available;
    if (withNoise && settings.tuningNoiseEnabled && !_noise.available) {
      // Recupera para a próxima troca, sem atrasar esta.
      unawaited(_noise.init());
    }
    if (noiseOn && !_noise.looping) {
      unawaited(_noise.startLoop());
      await player.pause();
    } else if (!noiseOn && player.playing) {
      // Trocar a fonte e dar seek com a música antiga ainda
      // audível estalava no começo da nova: abaixa rápido,
      // troca em silêncio e a entrada sobe com fade curto.
      await _fadeVolumeToZero();
      if (stale()) return;
    }
    _loadingTrack = true;
    _loadingGeneration = generation;
    try {
      // Tetos: extração/fonte travadas viram falha de faixa
      // (pula para a próxima), sem chiado/loading presos.
      final path = await library!
          .playablePath(track)
          .timeout(const Duration(seconds: 15));
      if (stale()) return;
      // Ponto conhecido entra na própria fonte, sem seek
      // separado aguardado depois do carregamento. A fonte é
      // uma fila: a próxima música entra atrás desta e a
      // transição no fim da faixa não tem buraco.
      final queue = ConcatenatingAudioSource(
        children: [AudioSource.file(path)],
      );
      _queue = queue;
      _queueTracks = [track];
      _queuedNext = null;
      _queueGeneration++;
      final duration = await player
          .setAudioSource(queue, initialPosition: startAt)
          .timeout(const Duration(seconds: 10));
      if (stale()) return;
      var position = startAt ?? Duration.zero;
      if (startAt == null) {
        position = randomTunePoint(duration ?? Duration.zero);
        if (position > Duration.zero) {
          await player
              .seek(position)
              .timeout(const Duration(seconds: 10));
        }
      }
      if (stale()) return;
      // Abertura igual à troca de estação, que toca limpa:
      // play só com buffer depois do seek. Na abertura o
      // buffer ainda está aquecendo (player novo, seek pro
      // meio da música) e tocar com ele enchendo pipocava
      // por um tempo, até estabilizar. Primeira faixa
      // espera buffer maior; nas trocas o chiado cobre.
      final firstPlay = !_effectsApplied;
      await _waitBuffered(
        position,
        duration: duration,
        stale: stale,
        ahead: firstPlay
            ? const Duration(seconds: 3)
            : const Duration(seconds: 1),
        timeout: firstPlay
            ? const Duration(seconds: 2)
            : const Duration(milliseconds: 700),
      );
      if (stale()) return;
      _consecutivePlayErrors = 0;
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
      if (stale()) return;
      // Primeira faixa: efeitos aplicam agora, com a fonte já
      // preparada (sessão de áudio ativa, parâmetros existem)
      // e antes do play — nada de retry no meio da música.
      if (firstPlay) {
        await _applyEffectsIfNeeded();
        if (stale()) return;
      }
      // Não aguardar play(): no just_audio o Future só completa ao
      // pausar/terminar; aguardar travaria troca de estação e próxima.
      // O chiado resolve junto, por cima do começo da música.
      // Entrada sempre com o mesmo fade curto da troca de
      // estação: play seco logo depois de trocar a
      // fonte/seek/efeitos reengatarem estalava no começo
      // da faixa; o fade mascara sem atrasar a entrada.
      await _entryPlay();
      if (noiseOn) unawaited(_noise.resolve());
      notifyListeners();
      // Próxima enfileirada só depois da entrada, abertura
      // incluída: queue.add preparando outra fonte bem no
      // começo da faixa competia com o buffer dela.
      _scheduleQueueNext();
    } catch (e) {
      if (stale()) return;
      if (noiseOn) unawaited(_noise.stop());
      // Música corrompida/ilegível não silencia a rádio: pula
      // para a próxima do loop. Limite de pulos seguidos para
      // pacote inteiro quebrado não virar loop infinito.
      _consecutivePlayErrors++;
      if (_consecutivePlayErrors <= 3 &&
          trackCountOf(station.id) > 1) {
        unawaited(_advance(fromStart: true));
        return;
      }
      errorMessage = _friendlyError(e);
      // Faixa na tela de outra estação não pode ficar como se
      // fosse desta: sem ela, o play tenta sintonizar de novo.
      if (currentTrack?.stationId != station.id) {
        currentTrack = null;
      }
      _clearQueue();
      notifyListeners();
    } finally {
      if (_loadingGeneration == generation) _loadingTrack = false;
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
    // Durante arrasto/carregamento a música ainda não entrou:
    // o toque alterna a intenção, e quem entra depois obedece.
    // Intenção manda: no meio do fade de pausa o player ainda
    // consta tocando, mas o toque seguinte é play.
    final wantsPause = !_userPausedIntent &&
        (player.playing ||
            _loadingTrack ||
            (_dragTuning && _dragWasPlaying));
    if (wantsPause) {
      await pauseWithFade();
    } else {
      await playWithFade();
    }
    notifyListeners();
  }

  /// Play do usuário/sistema com fade de entrada: retomar seco
  /// fazia a mesma falha da abertura, quando a sessão de áudio
  /// e os efeitos reengatam.
  Future<void> playWithFade() async {
    _userPausedIntent = false;
    if (_dragTuning) {
      // Assento entra tocando; o chiado continua até lá.
      _dragWasPlaying = true;
      notifyListeners();
      return;
    }
    if (_loadingTrack) {
      // A entrada da faixa em carregamento dá o play.
      notifyListeners();
      return;
    }
    if (currentTrack == null && currentStation != null) {
      await _advance(fromStart: false);
    } else if (player.processingState == ProcessingState.completed &&
        currentStation != null) {
      // Faixa terminou pausada no fim: play avança o loop em
      // vez de tentar retomar uma fonte já concluída.
      await _advance(fromStart: true);
    } else {
      _playWithFadeIn();
    }
    notifyListeners();
  }

  /// Pause do usuário/sistema com fade curto de saída, sem
  /// clique; volume restaurado com a música já pausada.
  Future<void> pauseWithFade() async {
    // Registra antes do fade: fim de faixa/assento/entrada no
    // meio dele já enxergam a pausa pedida.
    _userPausedIntent = true;
    if (_dragTuning) _dragWasPlaying = false;
    if (_dragTuning || _loadingTrack) {
      // Música ainda não entrou: só a intenção vale, sem fade
      // mexendo no volume da entrada que vem depois.
      _cancelFade();
      unawaited(player.pause());
      notifyListeners();
      return;
    }
    final generation = ++_fadeGeneration;
    final from = player.volume;
    const steps = 12;
    for (var step = steps - 1; step >= 0; step--) {
      await player.setVolume(from * step / steps);
      await Future<void>.delayed(const Duration(milliseconds: 10));
      if (generation != _fadeGeneration) return;
    }
    await player.pause();
    await player.setVolume(1);
    notifyListeners();
  }

  void _playWithFadeIn() {
    final generation = ++_fadeGeneration;
    unawaited(() async {
      await player.setVolume(0);
      if (generation != _fadeGeneration) return;
      unawaited(player.play());
      await _rampVolume(generation, milliseconds: 300);
    }());
  }

  /// Entrada de faixa na sintonia/troca: volume zero antes do
  /// play e subida curta (~160 ms) junto com a resolução do
  /// chiado. Play seco depois de trocar a fonte, dar seek no
  /// meio da música e os efeitos reengatarem gerava estalinhos
  /// no começo da faixa (mais audíveis em estação quieta, tipo
  /// Stockyard FM); o fade mascara o engate sem buraco.
  Future<void> _entryPlay({int milliseconds = 160}) async {
    if (_userPausedIntent) {
      // Sintonia/assento com pausa do usuário: faixa entra
      // carregada e posicionada, mas não autoplaya.
      _cancelFade();
      await player.pause();
      await player.setVolume(1);
      return;
    }
    final generation = ++_fadeGeneration;
    await player.setVolume(0);
    if (generation != _fadeGeneration) return;
    unawaited(player.play());
    unawaited(_rampVolume(generation, milliseconds: milliseconds));
  }

  /// Sobe o volume até o cheio em degraus finos: degrau grosso
  /// (0,1 a cada 30 ms) vira zipper audível em música quieta.
  Future<void> _rampVolume(
    int generation, {
    required int milliseconds,
  }) async {
    const stepMs = 10;
    final steps = milliseconds ~/ stepMs;
    final from = player.volume;
    for (var step = 1; step <= steps; step++) {
      await Future<void>.delayed(const Duration(milliseconds: stepMs));
      if (generation != _fadeGeneration) return;
      await player.setVolume(from + (1 - from) * step / steps);
    }
  }

  void _rampVolumeToFull() {
    final generation = ++_fadeGeneration;
    unawaited(_rampVolume(generation, milliseconds: 160));
  }

  /// Abaixa até zero em ~50 ms, antes de trocar a fonte com a
  /// música antiga ainda tocando (sintonia sem chiado).
  Future<void> _fadeVolumeToZero() async {
    final generation = ++_fadeGeneration;
    final from = player.volume;
    const steps = 5;
    for (var step = 1; step <= steps; step++) {
      if (generation != _fadeGeneration) return;
      await player.setVolume(from * (1 - step / steps));
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
  }

  /// Espera o buffer passar do ponto de entrada. Troca de
  /// estação: 1 s de buffer, teto de 700 ms (o chiado
  /// cobre). Abertura: 3 s de buffer, teto de 2 s — o
  /// player ainda está aquecendo e tocar com o buffer
  /// enchendo pipocava até estabilizar.
  Future<void> _waitBuffered(
    Duration position, {
    Duration? duration,
    required bool Function() stale,
    Duration ahead = const Duration(seconds: 1),
    Duration timeout = const Duration(milliseconds: 700),
  }) async {
    var target = position + ahead;
    if (duration != null && target > duration) target = duration;
    final deadline = DateTime.now().add(timeout);
    while (!stale() && DateTime.now().isBefore(deadline)) {
      if (player.bufferedPosition >= target) return;
      if (player.processingState == ProcessingState.ready &&
          player.bufferedPosition > position) {
        return;
      }
      await Future<void>.delayed(const Duration(milliseconds: 40));
    }
  }

  /// Enfileirar a próxima só ~2 s depois da entrada: mexer na
  /// fila (queue.add) e preparar outra fonte bem no começo da
  /// faixa competia com o buffer dela e pipocava. A próxima só
  /// é necessária no fim da música; pular antes disso carrega
  /// direto pelo _advance, sem depender da fila.
  void _scheduleQueueNext({
    Duration delay = const Duration(seconds: 2),
  }) {
    _queueNextTimer?.cancel();
    if (_dragTuning) return;
    _queueNextTimer = Timer(delay, () {
      unawaited(_queueNextTrack());
    });
  }

  /// Cancela fade em curso sem pular o volume de uma vez com a
  /// música tocando (o salto em si era um clique) e sem deixar
  /// o volume preso abaixo do cheio: cancelar no meio de um
  /// fade de entrada com a música tocando matava o ramp e
  /// ninguém restaurava — a música seguia tocando mais baixa
  /// que o natural até a próxima entrada, e o ganho de volume
  /// ligado parecia render muito mais que os +1,5 dB dele na
  /// comparação. Quem assume depois (entrada, pause) troca a
  /// geração e este ramp morre sozinho.
  void _cancelFade() {
    _fadeGeneration++;
    if (player.volume < 0.99) {
      if (player.playing) {
        _rampVolumeToFull();
      } else {
        unawaited(player.setVolume(1));
      }
    }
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
    final eqChanged = !listEquals(next.eqGainsDb, settings.eqGainsDb);
    final gainChanged =
        next.volumeGainEnabled != settings.volumeGainEnabled;
    settings = next;
    if (!settings.tuningNoiseEnabled && _noise.looping) {
      unawaited(_noise.stop());
    }
    if (persist) await _settingsRepo.save(settings);
    // Toggle rápido: ajuste mais novo já assumiu as settings,
    // esta chamada antiga não aplica EQ/ganho por cima dele
    // (o rescan abaixo, se pedido, continua valendo).
    // Só mexe no equalizador quando os ganhos mudam: reaplicar a
    // cada ajuste (chiado, estações) fazia o volume pular.
    if (eqChanged && identical(settings, next)) {
      await equalizer.applyGains(next.eqGainsDb);
    }
    if (gainChanged && identical(settings, next)) {
      await equalizer.applyVolumeGain(next.volumeGainEnabled);
      // O chiado acompanha o mesmo switch, no player dele.
      if (identical(settings, next)) {
        await _noise.setVolumeGainEnabled(
          next.volumeGainEnabled,
        );
      }
    }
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
    _queueNextTimer?.cancel();
    unawaited(_noise.dispose());
    _stateSub?.cancel();
    _playingSub?.cancel();
    _indexSub?.cancel();
    _durationSub?.cancel();
    _eventSub?.cancel();
    super.dispose();
  }
}

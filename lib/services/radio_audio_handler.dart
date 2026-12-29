import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:just_audio/just_audio.dart';

/// Foreground service + notificação de mídia: o player vive aqui,
/// separado da tela, e segue tocando fora do app.
class RadioAudioHandler extends BaseAudioHandler {
  RadioAudioHandler(this.player) {
    // Erro do player é tratado pelo controller; aqui ele não
    // pode virar exceção não tratada nem matar a subscription.
    _eventSub = player.playbackEventStream.listen(
      _broadcastState,
      onError: (_) {},
    );
  }

  final AudioPlayer player;
  StreamSubscription<PlaybackEvent>? _eventSub;

  Future<void> Function()? onSkipNext;
  Future<void> Function()? onSkipPrevious;

  /// Play/pause do sistema passam pelo controller para ter o
  /// mesmo fade da tela (retomar seco fazia falha de áudio).
  Future<void> Function()? onPlayRequest;
  Future<void> Function()? onPauseRequest;

  void _broadcastState(PlaybackEvent event) {
    playbackState.add(
      playbackState.value.copyWith(
        controls: [
          MediaControl.skipToPrevious,
          if (player.playing) MediaControl.pause else MediaControl.play,
          MediaControl.skipToNext,
        ],
        systemActions: const {
          MediaAction.seek,
          MediaAction.skipToNext,
          MediaAction.skipToPrevious,
        },
        androidCompactActionIndices: const [0, 1, 2],
        processingState: const {
          ProcessingState.idle: AudioProcessingState.idle,
          ProcessingState.loading: AudioProcessingState.loading,
          ProcessingState.buffering: AudioProcessingState.buffering,
          ProcessingState.ready: AudioProcessingState.ready,
          ProcessingState.completed: AudioProcessingState.completed,
        }[player.processingState]!,
        playing: player.playing,
        updatePosition: player.position,
        bufferedPosition: player.bufferedPosition,
        speed: player.speed,
      ),
    );
  }

  void showNowPlaying({
    required String stationId,
    required String stationName,
    required String trackTitle,
    Duration? duration,
  }) {
    mediaItem.add(
      MediaItem(
        // Id único por estação+música: título sozinho repete
        // entre estações.
        id: '$stationId/$trackTitle',
        album: stationName,
        title: trackTitle,
        artist: stationName,
        duration: duration,
      ),
    );
  }

  @override
  Future<void> play() async {
    final request = onPlayRequest;
    if (request != null) {
      await request();
      return;
    }
    // Não aguardar: o Future do play() do just_audio só completa
    // quando a música pausa/termina, e o sistema espera retorno rápido.
    unawaited(player.play());
  }

  @override
  Future<void> pause() async {
    final request = onPauseRequest;
    if (request != null) {
      await request();
      return;
    }
    await player.pause();
  }

  @override
  Future<void> seek(Duration position) => player.seek(position);

  @override
  Future<void> skipToNext() async => onSkipNext?.call();

  @override
  Future<void> skipToPrevious() async => onSkipPrevious?.call();

  @override
  Future<void> stop() async {
    await _eventSub?.cancel();
    _eventSub = null;
    await player.stop();
    await super.stop();
  }
}

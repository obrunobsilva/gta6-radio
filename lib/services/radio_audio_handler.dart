import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:just_audio/just_audio.dart';

/// Ponte com o sistema: foreground service + notificação de mídia.
///
/// É o que faz a rádio continuar tocando quando o usuário aperta o
/// botão home/menu da multimídia e sai do app. O player vive aqui,
/// separado da tela; a tela é só a janela.
class RadioAudioHandler extends BaseAudioHandler {
  RadioAudioHandler(this.player) {
    player.playbackEventStream.listen(_broadcastState);
  }

  final AudioPlayer player;

  /// Callbacks ligados pelo RadioController.
  Future<void> Function()? onSkipNext;
  Future<void> Function()? onSkipPrevious;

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

  /// Atualiza o que aparece na notificação (estação + música).
  void showNowPlaying({
    required String stationId,
    required String stationName,
    required String trackTitle,
    Duration? duration,
  }) {
    mediaItem.add(
      MediaItem(
        // Id único por estação+música (título sozinho repete entre estações).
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
    // Não aguardar: o Future do play() do just_audio só completa
    // quando a música pausa/termina, e o sistema espera retorno rápido.
    unawaited(player.play());
  }

  @override
  Future<void> pause() => player.pause();

  @override
  Future<void> seek(Duration position) => player.seek(position);

  @override
  Future<void> skipToNext() async => onSkipNext?.call();

  @override
  Future<void> skipToPrevious() async => onSkipPrevious?.call();

  @override
  Future<void> stop() async {
    await player.stop();
    await super.stop();
  }
}

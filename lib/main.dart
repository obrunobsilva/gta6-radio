import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:permission_handler/permission_handler.dart';

import 'app.dart';
import 'services/equalizer_service.dart';
import 'services/radio_audio_handler.dart';
import 'services/radio_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final equalizer = EqualizerService();
  final player = AudioPlayer(audioPipeline: equalizer.pipeline);

  // Foreground service + notificação de mídia: apertar home/menu na
  // multimídia sai do app, mas a rádio continua tocando. Reabrir volta
  // para a estação que está tocando, sem reiniciar nada — o player
  // vive no handler, separado da tela.
  final handler = await AudioService.init(
    builder: () => RadioAudioHandler(player),
    config: const AudioServiceConfig(
      androidNotificationChannelId: 'com.obrunobsilva.gta6radio.audio',
      androidNotificationChannelName: 'GTA 6 Rádio',
      androidNotificationOngoing: true,
      androidStopForegroundOnPause: false,
    ),
  );

  final controller = RadioController(handler: handler, equalizer: equalizer);
  await controller.init();

  runApp(Gta6RadioApp(controller: controller));

  // Android 13+: sem essa permissão a notificação de mídia não aparece.
  // Pedido depois do runApp para não travar a abertura; se negar, a
  // rádio toca do mesmo jeito, só sem notificação visível.
  unawaited(
    Permission.notification.request().then((_) {}, onError: (_) {}),
  );
}

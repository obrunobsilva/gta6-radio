import 'dart:async';

import 'package:audio_service/audio_service.dart';
// material.dart (não material_ui) p/ compatibilidade com Flutter >= 3.27.
// ignore: deprecated_member_use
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

  // Player no handler (foreground service): home/menu sai do app e a
  // rádio segue tocando; reabrir não reinicia nada.
  final handler = await AudioService.init(
    builder: () => RadioAudioHandler(player),
    config: const AudioServiceConfig(
      androidNotificationChannelId: 'com.obrunobsilva.gta6radio.audio',
      androidNotificationChannelName: 'GTA 6 Rádio',
      // ongoing exige stopForegroundOnPause: true (assert do
      // audio_service); pausado, a notificação pode ser dispensada.
      androidNotificationOngoing: true,
      androidStopForegroundOnPause: true,
    ),
  );

  final controller = RadioController(handler: handler, equalizer: equalizer);
  await controller.init();

  // Tela cheia já na abertura, sem a barra piscar antes.
  await aplicarTelaCheia();

  runApp(Gta6RadioApp(controller: controller));

  // Android 13+: sem a permissão não há notificação de mídia.
  // Pedido após o runApp; negado, a rádio toca sem notificação.
  unawaited(
    Permission.notification.request().then((_) {}, onError: (_) {}),
  );
}

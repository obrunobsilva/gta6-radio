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

  // Tela cheia já na abertura, sem a barra piscar antes.
  await aplicarTelaCheia();

  // UI primeiro, sintonia depois: abrir o app tocando a
  // primeira faixa enquanto a tela ainda infla o primeiro
  // frame competia com o áudio aquecendo e pipocava até
  // estabilizar. A tela de carregamento cobre a espera.
  runApp(Gta6RadioApp(controller: controller));
  unawaited(() async {
    await controller.init();
    // Android 13+: sem a permissão não há notificação de
    // mídia. Pedido só depois da primeira sintonia, para o
    // diálogo não competir com a abertura; negado, a rádio
    // toca sem notificação.
    await Permission.notification.request();
  }());
}

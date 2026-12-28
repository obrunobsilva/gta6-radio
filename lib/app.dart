import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'core/theme/vice_theme.dart';
import 'features/radio/radio_screen.dart';
import 'services/radio_controller.dart';

class Gta6RadioApp extends StatelessWidget {
  const Gta6RadioApp({super.key, required this.controller});

  final RadioController controller;

  @override
  Widget build(BuildContext context) {
    // Multimídia é tela larga: paisagem travada.
    SystemChrome.setPreferredOrientations(const [
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    return MaterialApp(
      title: 'GTA 6 Rádio',
      debugShowCheckedModeBanner: false,
      theme: buildViceTheme(),
      home: RadioScreen(controller: controller),
    );
  }
}

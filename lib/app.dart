// material.dart (não material_ui) p/ compatibilidade com Flutter >= 3.27.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import 'core/theme/vice_theme.dart';
import 'features/radio/radio_screen.dart';
import 'services/radio_controller.dart';

class Gta6RadioApp extends StatelessWidget {
  const Gta6RadioApp({super.key, required this.controller});

  final RadioController controller;

  @override
  Widget build(BuildContext context) {
    // Sem trava de orientação: o layout se adapta ao espaço
    // (multimídia em paisagem; celular girando com o aparelho).
    return MaterialApp(
      title: 'GTA 6 Rádio',
      debugShowCheckedModeBanner: false,
      theme: buildViceTheme(),
      home: RadioScreen(controller: controller),
    );
  }
}

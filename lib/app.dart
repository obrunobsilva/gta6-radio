// material_ui so existe no Flutter novo (3.47+); manter
// material.dart p/ compatibilidade com Flutter >= 3.27.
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
    // Sem trava de orientação: na multimídia fica em paisagem larga,
    // no celular gira junto com o aparelho (vertical ou horizontal)
    // e o layout se adapta ao espaço. Ver core/layout/.
    return MaterialApp(
      title: 'GTA 6 Rádio',
      debugShowCheckedModeBanner: false,
      theme: buildViceTheme(),
      home: RadioScreen(controller: controller),
    );
  }
}

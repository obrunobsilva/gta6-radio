// material.dart (não material_ui) p/ compatibilidade com Flutter >= 3.27.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'core/theme/vice_theme.dart';
import 'features/radio/radio_screen.dart';
import 'services/radio_controller.dart';

/// Tela cheia imersiva: some a barra do sistema (voltar/home/
/// recentes + relógio). Arrastar da borda mostra por instantes e
/// ela se esconde sozinha (immersiveSticky).
Future<void> aplicarTelaCheia() {
  return SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
}

class Gta6RadioApp extends StatefulWidget {
  const Gta6RadioApp({super.key, required this.controller});

  final RadioController controller;

  @override
  State<Gta6RadioApp> createState() => _Gta6RadioAppState();
}

class _Gta6RadioAppState extends State<Gta6RadioApp>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    aplicarTelaCheia();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Voltar do segundo plano (menu da multimídia, seletor de
    // arquivos) costuma trazer a barra de volta: reaplica.
    if (state == AppLifecycleState.resumed) {
      aplicarTelaCheia();
    }
  }

  @override
  Widget build(BuildContext context) {
    // Sem trava de orientação: o layout se adapta ao espaço
    // (multimídia em paisagem; celular girando com o aparelho).
    return MaterialApp(
      title: 'GTA 6 Rádio',
      debugShowCheckedModeBanner: false,
      theme: buildViceTheme(),
      home: RadioScreen(controller: widget.controller),
    );
  }
}

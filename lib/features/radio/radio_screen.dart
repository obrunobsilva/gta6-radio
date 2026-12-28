// material_ui so existe no Flutter novo (3.47+); manter
// material.dart p/ compatibilidade com Flutter >= 3.27.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../core/layout/responsive_layout.dart';
import '../../services/radio_controller.dart';
import 'layouts/radio_layouts.dart';
import 'widgets/vice_background.dart';

/// Tela principal da rádio — funciona na multimídia e no celular.
///
/// O layout se adapta ao espaço (ver `core/layout/responsive_layout.dart`):
/// - multimídia/tela larga: fileira em destaque, controles grandes;
/// - celular em pé: estação grande no centro, controles empilhados;
/// - celular deitado: fileira de um lado, tocando agora + controles
///   do outro.
/// Girar o aparelho troca o layout na hora, sem reiniciar a rádio.
///
/// Sem botão de voltar desenhado: ela É a tela inicial. O botão voltar
/// físico aqui não fecha a música (PopScope).
class RadioScreen extends StatefulWidget {
  const RadioScreen({super.key, required this.controller});

  final RadioController controller;

  @override
  State<RadioScreen> createState() => _RadioScreenState();
}

class _RadioScreenState extends State<RadioScreen> {
  PageController? _pageController;
  RadioLayoutKind? _pageControllerLayout;
  int _page = 0;

  RadioController get controller => widget.controller;

  @override
  void initState() {
    super.initState();
    controller.addListener(_syncPage);
  }

  @override
  void dispose() {
    controller.removeListener(_syncPage);
    _pageController?.dispose();
    super.dispose();
  }

  void _syncPage() {
    final stations = controller.visibleStations;
    final current = controller.currentStation;
    if (current == null || stations.isEmpty) return;
    final index = stations.indexWhere((s) => s.id == current.id);
    if (index < 0 || index == _page) return;
    _page = index;
    if (_pageController?.hasClients ?? false) {
      _pageController!.animateToPage(
        index,
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOut,
      );
    }
  }

  /// PageController da fileira, recriado quando o layout muda porque
  /// a fração de largura do cartão é diferente em cada layout.
  /// A página atual é preservada: girar o celular não troca a estação.
  PageController _controllerFor(RadioLayoutKind kind, int initialPage) {
    if (_pageController != null && _pageControllerLayout == kind) {
      return _pageController!;
    }
    final old = _pageController;
    final created = PageController(
      viewportFraction: stationViewportFraction(kind),
      initialPage: _pageController == null ? initialPage : _page,
    );
    _pageController = created;
    _pageControllerLayout = kind;
    if (old != null) {
      // Não descartar no meio do build: espera o frame terminar.
      WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
    }
    return created;
  }

  void _onPageChanged(int index) {
    final stations = controller.visibleStations;
    // A fileira pode encolher (estações desligadas nas configurações)
    // com a página antiga além do fim: ignora índice inválido.
    if (index < 0 || index >= stations.length) return;
    _page = index;
    controller.tune(stations[index]);
  }

  void _onStationTap(int index) {
    _pageController?.animateToPage(
      index,
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      // Botão voltar físico na tela principal: não fecha a música.
      canPop: false,
      child: Scaffold(
        body: ViceBackground(
          child: SafeArea(
            child: AnimatedBuilder(
              animation: controller,
              builder: (context, _) => _buildContent(context),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildContent(BuildContext context) {
    if (controller.loading) {
      return const Center(child: CircularProgressIndicator());
    }
    final stations = controller.visibleStations;
    final current = controller.currentStation;
    final initialIndex =
        current == null ? 0 : stations.indexWhere((s) => s.id == current.id);
    final initialPage = initialIndex < 0 ? 0 : initialIndex;
    if (_pageController == null) _page = initialPage;

    return LayoutBuilder(
      builder: (context, constraints) {
        final kind = radioLayoutForSize(constraints.biggest);
        final pageController = _controllerFor(kind, initialPage);
        return switch (kind) {
          RadioLayoutKind.wide => WideRadioLayout(
              controller: controller,
              pageController: pageController,
              onPageChanged: _onPageChanged,
              onStationTap: _onStationTap,
            ),
          RadioLayoutKind.portraitPhone => PortraitRadioLayout(
              controller: controller,
              pageController: pageController,
              onPageChanged: _onPageChanged,
              onStationTap: _onStationTap,
            ),
          RadioLayoutKind.landscapePhone => LandscapePhoneRadioLayout(
              controller: controller,
              pageController: pageController,
              onPageChanged: _onPageChanged,
              onStationTap: _onStationTap,
            ),
        };
      },
    );
  }
}

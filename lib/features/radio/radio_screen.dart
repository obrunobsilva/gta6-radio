// material.dart (não material_ui) p/ compatibilidade com Flutter >= 3.27.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../core/layout/responsive_layout.dart';
import '../../core/utils/circular_index.dart';
import '../../domain/models/station.dart';
import '../../services/radio_controller.dart';
import 'layouts/radio_layouts.dart';
import 'widgets/vice_background.dart';

/// Tela principal. Layout adaptativo (ver `core/layout/`); girar o
/// aparelho não reinicia a rádio. Sem voltar desenhado (é a inicial)
/// e o voltar físico não fecha a música (PopScope).
class RadioScreen extends StatefulWidget {
  const RadioScreen({super.key, required this.controller});

  final RadioController controller;

  @override
  State<RadioScreen> createState() => _RadioScreenState();
}

class _RadioScreenState extends State<RadioScreen> {
  PageController? _pageController;
  RadioLayoutKind? _pageControllerLayout;

  /// Página virtual da fileira circular (ver `circular_index.dart`):
  /// a estação real é `_page % visibleStations.length`.
  int _page = 0;

  /// Assinatura das estações visíveis: mudou (ligou/desligou nas
  /// configurações), a página virtual é reancorada na estação atual.
  String? _stationsSignature;

  /// Reancorar não sintoniza de novo: ignora o onPageChanged do salto.
  bool _reanchoring = false;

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
    if (index < 0) return;
    // Caminho curto na fileira circular: da primeira pra última
    // é um passo pra esquerda, não a volta inteira.
    final target = nearestCircularPage(
      currentVirtual: _page,
      targetReal: index,
      length: stations.length,
    );
    if (target == _page) return;
    _page = target;
    if (_pageController?.hasClients ?? false) {
      _pageController!.animateToPage(
        target,
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOut,
      );
    }
  }

  /// Recriado quando o layout muda (fração do cartão difere),
  /// preservando a página: girar não troca a estação.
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

  void _onPageChanged(int virtualPage) {
    if (_reanchoring) return;
    final stations = controller.visibleStations;
    if (stations.isEmpty) return;
    _page = virtualPage;
    final real = circularRealIndex(virtualPage, stations.length);
    controller.tune(stations[real]);
  }

  void _onStationTap(int virtualPage) {
    _pageController?.animateToPage(
      virtualPage,
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeOut,
    );
  }

  /// Estações ligadas/desligadas mudam o tamanho da fileira e a
  /// página virtual passaria a apontar pra outra estação: salta
  /// (sem animar nem sintonizar) pra página da estação atual.
  void _reanchorIfStationsChanged(
    List<Station> stations,
    int currentIndex,
  ) {
    final signature = stations.map((s) => s.id).join(',');
    if (_stationsSignature == signature) return;
    final firstBuild = _stationsSignature == null;
    _stationsSignature = signature;
    if (firstBuild || _pageController == null) return;
    final length = stations.length;
    final real = currentIndex >= 0
        ? currentIndex
        : circularRealIndex(_page, length);
    _page = circularBasePage(length) + real;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !(_pageController?.hasClients ?? false)) return;
      _reanchoring = true;
      _pageController!.jumpToPage(_page);
      _reanchoring = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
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
    // Começa longe das bordas da fileira circular, na última
    // estação lembrada: arrastar pra esquerda já mostra a última.
    final initialPage = circularBasePage(stations.length) +
        (initialIndex < 0 ? 0 : initialIndex);
    if (_pageController == null) _page = initialPage;
    _reanchorIfStationsChanged(stations, initialIndex);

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

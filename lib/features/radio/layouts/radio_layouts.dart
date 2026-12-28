// material.dart (não material_ui) p/ compatibilidade com Flutter >= 3.27.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../services/radio_controller.dart';
import '../widgets/radio_chrome.dart';

/// Layouts da tela principal. Mesmas peças e mesmo controller;
/// só mudam posição/tamanho. Girar não reinicia a rádio.

typedef _LayoutArgs = ({
  RadioController controller,
  PageController pageController,
  ValueChanged<int> onPageChanged,
  ValueChanged<int> onStationTap,
});

StationCarousel _carousel(_LayoutArgs args) => StationCarousel(
      controller: args.controller,
      pageController: args.pageController,
      onPageChanged: args.onPageChanged,
      onStationTap: args.onStationTap,
    );

/// Tela larga: fileira em destaque, controles grandes p/ dirigir.
class WideRadioLayout extends StatelessWidget {
  const WideRadioLayout({
    super.key,
    required this.controller,
    required this.pageController,
    required this.onPageChanged,
    required this.onStationTap,
  });

  final RadioController controller;
  final PageController pageController;
  final ValueChanged<int> onPageChanged;
  final ValueChanged<int> onStationTap;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        RadioHeader(controller: controller),
        RadioErrorBanner(controller: controller),
        Expanded(
          child: _carousel(
            (
              controller: controller,
              pageController: pageController,
              onPageChanged: onPageChanged,
              onStationTap: onStationTap,
            ),
          ),
        ),
        NowPlaying(controller: controller),
        const SizedBox(height: 10),
        PlaybackControls(controller: controller),
        const SizedBox(height: 18),
      ],
    );
  }
}

/// Celular em pé: estação grande no centro, controles empilhados.
class PortraitRadioLayout extends StatelessWidget {
  const PortraitRadioLayout({
    super.key,
    required this.controller,
    required this.pageController,
    required this.onPageChanged,
    required this.onStationTap,
  });

  final RadioController controller;
  final PageController pageController;
  final ValueChanged<int> onPageChanged;
  final ValueChanged<int> onStationTap;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        RadioHeader(controller: controller, compact: true),
        RadioErrorBanner(controller: controller),
        Expanded(
          child: _carousel(
            (
              controller: controller,
              pageController: pageController,
              onPageChanged: onPageChanged,
              onStationTap: onStationTap,
            ),
          ),
        ),
        NowPlaying(
          controller: controller,
          stationFontSize: 30,
          trackFontSize: 18,
        ),
        const SizedBox(height: 16),
        PlaybackControls(
          controller: controller,
          playSize: 72,
          skipSize: 56,
          spacing: 24,
        ),
        const SizedBox(height: 28),
      ],
    );
  }
}

/// Celular deitado: fileira de um lado, tocando agora + controles do
/// outro (altura curta não comporta empilhar).
class LandscapePhoneRadioLayout extends StatelessWidget {
  const LandscapePhoneRadioLayout({
    super.key,
    required this.controller,
    required this.pageController,
    required this.onPageChanged,
    required this.onStationTap,
  });

  final RadioController controller;
  final PageController pageController;
  final ValueChanged<int> onPageChanged;
  final ValueChanged<int> onStationTap;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        RadioHeader(controller: controller, compact: true),
        RadioErrorBanner(controller: controller),
        Expanded(
          child: Row(
            children: [
              Expanded(
                flex: 6,
                child: _carousel(
                  (
                    controller: controller,
                    pageController: pageController,
                    onPageChanged: onPageChanged,
                    onStationTap: onStationTap,
                  ),
                ),
              ),
              Expanded(
                flex: 5,
                // Rola em vez de estourar com altura curta/fonte grande.
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    return SingleChildScrollView(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          minHeight: constraints.maxHeight,
                        ),
                        child: Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              NowPlaying(
                                controller: controller,
                                stationFontSize: 28,
                                trackFontSize: 17,
                              ),
                              const SizedBox(height: 14),
                              PlaybackControls(
                                controller: controller,
                                playSize: 60,
                                skipSize: 48,
                                spacing: 20,
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
      ],
    );
  }
}

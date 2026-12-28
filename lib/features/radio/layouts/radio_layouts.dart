// material_ui so existe no Flutter novo (3.47+); manter
// material.dart p/ compatibilidade com Flutter >= 3.27.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../services/radio_controller.dart';
import '../widgets/radio_chrome.dart';

/// Arrumações da tela principal por tamanho/orientação.
///
/// Os três layouts usam as mesmas peças ([RadioHeader],
/// [StationCarousel], [NowPlaying], [PlaybackControls]) e o mesmo
/// [RadioController] — só muda onde cada coisa fica e o tamanho.
/// Girar o celular troca de layout sem reiniciar a rádio: a estação
/// e a música continuam as mesmas.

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

/// Multimídia / tela larga em paisagem: o layout original.
/// Fileira em destaque com vizinhas visíveis, nome/música embaixo e
/// controles bem grandes para usar dirigindo.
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

/// Celular em pé (vertical): estação selecionada grande no centro,
/// fileira rolável com cartão largo (vizinhas espiando nas bordas),
/// nome/música e controles empilhados embaixo, alvos de polegar.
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
          playSize: 80,
          skipSize: 60,
          spacing: 24,
        ),
        const SizedBox(height: 28),
      ],
    );
  }
}

/// Celular deitado (horizontal): meio-termo. A altura é curta, então
/// a fileira fica de um lado e o "tocando agora" + controles do outro,
/// em vez de empilhar tudo e apertar os cartões.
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
                // Altura curta + banner de erro/fonte grande: rola em
                // vez de estourar a coluna.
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
                                playSize: 72,
                                skipSize: 56,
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

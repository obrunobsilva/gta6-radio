// material.dart (não material_ui) p/ compatibilidade com Flutter >= 3.27.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../core/layout/responsive_layout.dart';
import '../../../services/radio_controller.dart';
import '../widgets/radio_chrome.dart';

/// Layouts da tela principal. Mesmas peças e mesmo controller;
/// só mudam posição/tamanho. Girar não reinicia a rádio.
/// Em todos, nome/música/artista ficam logo abaixo do cartão da
/// estação, atrelados a ele — nunca colados no player.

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

/// Altura da fileira = lado do cartão quadrado + margens dele,
/// limitada ao espaço que sobra depois do chrome (cabeçalho,
/// textos e controles). Sem isso, um Expanded empurra os textos
/// para junto do player, longe do cartão.
double _carouselHeight(
  BoxConstraints constraints,
  RadioLayoutKind kind, {
  required double reservedHeight,
}) {
  final cardSide =
      constraints.maxWidth * stationViewportFraction(kind);
  final available = constraints.maxHeight - reservedHeight;
  return (cardSide + 20).clamp(0.0, available < 0 ? 0.0 : available);
}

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
    return LayoutBuilder(
      builder: (context, constraints) {
        return Column(
          children: [
            RadioHeader(controller: controller),
            RadioErrorBanner(controller: controller),
            const Spacer(),
            SizedBox(
              height: _carouselHeight(
                constraints,
                RadioLayoutKind.wide,
                // Cabeçalho + textos + controles + respiros.
                reservedHeight:
                    300 + (controller.errorMessage == null ? 0 : 58),
              ),
              child: _carousel(
                (
                  controller: controller,
                  pageController: pageController,
                  onPageChanged: onPageChanged,
                  onStationTap: onStationTap,
                ),
              ),
            ),
            const SizedBox(height: 14),
            NowPlaying(controller: controller),
            const Spacer(flex: 2),
            PlaybackControls(controller: controller),
            const SizedBox(height: 18),
          ],
        );
      },
    );
  }
}

/// Celular em pé: fileira com altura do cartão e nome/música/artista
/// logo abaixo dela, como no jogo; controles separados no rodapé.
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
    return LayoutBuilder(
      builder: (context, constraints) {
        return Column(
          children: [
            RadioHeader(controller: controller, compact: true),
            RadioErrorBanner(controller: controller),
            const Spacer(),
            SizedBox(
              height: _carouselHeight(
                constraints,
                RadioLayoutKind.portraitPhone,
                reservedHeight:
                    260 + (controller.errorMessage == null ? 0 : 58),
              ),
              child: _carousel(
                (
                  controller: controller,
                  pageController: pageController,
                  onPageChanged: onPageChanged,
                  onStationTap: onStationTap,
                ),
              ),
            ),
            const SizedBox(height: 14),
            NowPlaying(
              controller: controller,
              stationFontSize: 25,
              trackFontSize: 18,
            ),
            const Spacer(flex: 2),
            PlaybackControls(
              controller: controller,
              playSize: 72,
              skipSize: 56,
              spacing: 24,
            ),
            const SizedBox(height: 28),
          ],
        );
      },
    );
  }
}

/// Paisagem de altura curta: mesma coluna da referência (fileira,
/// nome/música/artista logo abaixo do cartão, controles no rodapé),
/// com chrome compacto para a fileira ficar com altura de verdade.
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
    return LayoutBuilder(
      builder: (context, constraints) {
        return Column(
          children: [
            RadioHeader(controller: controller, compact: true),
            RadioErrorBanner(controller: controller, compact: true),
            const Spacer(),
            SizedBox(
              height: _carouselHeight(
                constraints,
                RadioLayoutKind.landscapePhone,
                reservedHeight:
                    215 + (controller.errorMessage == null ? 0 : 44),
              ),
              child: _carousel(
                (
                  controller: controller,
                  pageController: pageController,
                  onPageChanged: onPageChanged,
                  onStationTap: onStationTap,
                ),
              ),
            ),
            const SizedBox(height: 8),
            NowPlaying(
              controller: controller,
              stationFontSize: 21,
              trackFontSize: 16,
            ),
            const Spacer(flex: 2),
            PlaybackControls(
              controller: controller,
              playSize: 54,
              skipSize: 44,
              spacing: 24,
            ),
            const SizedBox(height: 10),
          ],
        );
      },
    );
  }
}

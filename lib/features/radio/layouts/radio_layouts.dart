// material.dart (não material_ui) p/ compatibilidade com Flutter >= 3.27.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../core/layout/responsive_layout.dart';
import '../../../services/radio_controller.dart';
import '../widgets/main_menu.dart';
import '../widgets/radio_chrome.dart';

/// Layouts da seção Rádio (o cabeçalho e o menu ficam na tela).
/// Mesmas peças e mesmo controller; só mudam posição/tamanho.
/// Girar não reinicia a rádio.
/// Em todos, nome/música/artista ficam logo abaixo do cartão da
/// estação, atrelados a ele — nunca colados no player.

typedef _LayoutArgs = ({
  RadioController controller,
  PageController pageController,
  ValueChanged<int> onPageChanged,
  ValueChanged<int> onStationTap,

  /// X (px da esquerda da tela) antes do qual os cartões já
  /// sumiram por completo: logo depois do menu/tracinho, pra
  /// nenhum cartão passar por trás dele. null = sem fade
  /// (celular em pé, menu no topo).
  double? fadeBeforeX,
});

StationCarousel _carousel(_LayoutArgs args) => StationCarousel(
      controller: args.controller,
      pageController: args.pageController,
      onPageChanged: args.onPageChanged,
      onStationTap: args.onStationTap,
    );

/// Fileira em slot flexível: ocupa o espaço que sobra depois do
/// cabeçalho, banner, textos e controles — medidos pelo Flutter,
/// sem reserva estimada na mão. Era essa estimativa que estourava
/// 2px na multimídia com o banner visível; agora, se faltar altura,
/// quem encolhe é a fileira, nunca a coluna. O cartão encosta na
/// base do slot para os textos ficarem logo abaixo dele.
class _CarouselSlot extends StatelessWidget {
  const _CarouselSlot({
    required this.args,
    required this.kind,
    required this.flex,
  });

  final _LayoutArgs args;
  final RadioLayoutKind kind;

  /// Peso do slot frente aos respiros (1 acima, 2 abaixo dos
  /// textos): alto nas paisagens, onde a altura é o limite.
  final int flex;

  @override
  Widget build(BuildContext context) {
    return Flexible(
      flex: flex,
      child: LayoutBuilder(
        builder: (context, constraints) {
          // Lado do cartão quadrado + margens verticais dele.
          final desired =
              constraints.maxWidth * stationViewportFraction(kind) + 20;
          final height = desired.clamp(0.0, constraints.maxHeight);
          Widget carousel = _carousel(args);
          final fadeBeforeX = args.fadeBeforeX;
          if (fadeBeforeX != null && constraints.maxWidth > 0) {
            // Fileira centrada na tela: à esquerda de fadeBeforeX
            // o cartão já sumiu por completo (nada passa por trás
            // do menu/tracinho); o fade acontece nos 90px à
            // direita dele, entrando na tela.
            final start = (fadeBeforeX / constraints.maxWidth)
                .clamp(0.0, 1.0);
            final end = ((fadeBeforeX + 90) / constraints.maxWidth)
                .clamp(start, 1.0);
            carousel = ShaderMask(
              blendMode: BlendMode.dstIn,
              shaderCallback: (bounds) => LinearGradient(
                colors: const [
                  Colors.transparent,
                  Colors.transparent,
                  Colors.black,
                  Colors.black,
                ],
                stops: [0, start, end, 1],
              ).createShader(bounds),
              child: carousel,
            );
          }
          return Align(
            alignment: Alignment.bottomCenter,
            child: SizedBox(height: height, child: carousel),
          );
        },
      ),
    );
  }
}

/// Tela larga: fileira em destaque, controles grandes p/ dirigir.
class WideRadioLayout extends StatelessWidget {
  const WideRadioLayout({
    super.key,
    required this.controller,
    required this.pageController,
    required this.onPageChanged,
    required this.onStationTap,
    this.fadeBeforeX,
  });

  final RadioController controller;
  final PageController pageController;
  final ValueChanged<int> onPageChanged;
  final ValueChanged<int> onStationTap;
  final double? fadeBeforeX;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const Spacer(),
        _CarouselSlot(
          kind: RadioLayoutKind.wide,
          flex: 24,
          args: (
            controller: controller,
            pageController: pageController,
            onPageChanged: onPageChanged,
            onStationTap: onStationTap,
            fadeBeforeX: fadeBeforeX,
          ),
        ),
        const SizedBox(height: 14),
        // Reserva simétrica da largura do menu lateral: título
        // longo não passa atrás dele, centro mantido.
        NowPlaying(
          controller: controller,
          sideInset: mainMenuWidth(compact: false),
        ),
        const Spacer(flex: 2),
        PlaybackControls(controller: controller),
        const SizedBox(height: 18),
      ],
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
    return Column(
      children: [
        const Spacer(),
        _CarouselSlot(
          kind: RadioLayoutKind.portraitPhone,
          flex: 6,
          args: (
            controller: controller,
            pageController: pageController,
            onPageChanged: onPageChanged,
            onStationTap: onStationTap,
            fadeBeforeX: null,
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
    this.fadeBeforeX,
  });

  final RadioController controller;
  final PageController pageController;
  final ValueChanged<int> onPageChanged;
  final ValueChanged<int> onStationTap;
  final double? fadeBeforeX;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const Spacer(),
        _CarouselSlot(
          kind: RadioLayoutKind.landscapePhone,
          flex: 24,
          args: (
            controller: controller,
            pageController: pageController,
            onPageChanged: onPageChanged,
            onStationTap: onStationTap,
            fadeBeforeX: fadeBeforeX,
          ),
        ),
        const SizedBox(height: 8),
        NowPlaying(
          controller: controller,
          stationFontSize: 21,
          trackFontSize: 16,
          // Idem tela larga: reserva do menu lateral dos dois
          // lados, título centrado sem passar atrás do menu.
          sideInset: mainMenuWidth(compact: true),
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
  }
}

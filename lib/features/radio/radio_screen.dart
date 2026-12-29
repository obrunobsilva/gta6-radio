import 'dart:async';

// material.dart (não material_ui) p/ compatibilidade com Flutter >= 3.27.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../core/layout/responsive_layout.dart';
import '../../domain/models/station.dart';
import '../../services/radio_controller.dart';
import '../equalizer/equalizer_panels.dart';
import 'layouts/radio_layouts.dart';
import 'widgets/main_menu.dart';
import 'widgets/radio_chrome.dart';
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
  /// Seção do menu principal: EQUAL, RÁDIO ou PERSON.
  MainSection _section = MainSection.radio;

  PageController? _pageController;
  RadioLayoutKind? _pageControllerLayout;

  /// Página atual da fileira (índice em `visibleStations`).
  int _page = 0;

  /// Assinatura das estações visíveis: mudou (ligou/desligou nas
  /// configurações), a página é reancorada na estação atual.
  String? _stationsSignature;

  /// Arrasto do usuário em andamento: o chiado já começou e a
  /// sintonia só acontece quando a fileira assentar.
  bool _userDragging = false;

  /// Rolagem por toque numa vizinha: idem, mas iniciada por toque.
  /// Scroll programático (reancorar, sincronizar com a estação
  /// atual) não marca nenhuma das duas e nunca dispara chiado.
  bool _tapScrolling = false;

  /// Rolagem nossa (sincronizar/reancorar): o fim dela não sintoniza.
  /// Roda do mouse/trackpad não tem dragDetails, mas também não é
  /// programática — o assento dela sintoniza sem chiado prévio.
  bool _programmaticScrolling = false;

  RadioController get controller => widget.controller;

  @override
  void initState() {
    super.initState();
    controller.addListener(_syncPage);
  }

  @override
  void dispose() {
    controller.removeListener(_syncPage);
    if (_userDragging || _tapScrolling) {
      unawaited(controller.cancelStationDrag());
    }
    _pageController?.dispose();
    super.dispose();
  }

  void _syncPage() {
    final stations = controller.visibleStations;
    final current = controller.currentStation;
    if (current == null || stations.isEmpty) return;
    final index = stations.indexWhere((s) => s.id == current.id);
    if (index < 0) return;
    if (index == _page) return;
    _page = index;
    // Sincronização programática assume a rolagem: o fim dela não
    // é assento de toque nem de arrasto.
    if (!_userDragging) _tapScrolling = false;
    if (_section != MainSection.radio) {
      // Fileira fora de cena: salta direto, sem animação, para
      // voltar já centrada na estação que está tocando.
      if (_pageController?.hasClients ?? false) {
        _programmaticScrolling = true;
        _pageController!.jumpToPage(index);
        scheduleMicrotask(() => _programmaticScrolling = false);
      }
      return;
    }
    if (_pageController?.hasClients ?? false) {
      _programmaticScrolling = true;
      unawaited(
        _pageController!
            .animateToPage(
              index,
              duration: const Duration(milliseconds: 350),
              curve: Curves.easeOut,
            )
            .whenComplete(() => _programmaticScrolling = false),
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
      if (_userDragging || _tapScrolling) {
        // Girar no meio do arrasto mata o gesto: assenta na página
        // preservada para o chiado não ficar preso em loop.
        _userDragging = false;
        _tapScrolling = false;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          final stations = controller.visibleStations;
          if (stations.isEmpty) return;
          final settled = _page.clamp(0, stations.length - 1);
          unawaited(controller.endStationDrag(stations[settled]));
        });
      }
    }
    return created;
  }

  void _onPageChanged(int page) {
    if (_section != MainSection.radio) return;
    // Sintonizar é no assento, não ao cruzar metade do caminho —
    // mas a faixa da estação provável já pré-carrega aqui, para
    // no assento ser só play(), sem delay.
    _page = page;
    if (_userDragging || _tapScrolling) {
      final stations = controller.visibleStations;
      if (page >= 0 && page < stations.length) {
        controller.preloadStation(stations[page]);
      }
    }
  }

  void _onStationTap(int page) {
    final stations = controller.visibleStations;
    if (page < 0 || page >= stations.length) return;
    // Só ignora o toque na estação que está tocando. Se a atual
    // foi desligada nas configurações, ela sai da fileira e o
    // cartão centrado passa a ser outra estação: tocar nele tem
    // que sintonizar, senão a fileira trava na página reancorada.
    if (stations[page].id == controller.currentStation?.id) return;
    if (page == _page) {
      // Já centrada: não há rolagem nem assento, sintoniza direto
      // (sem _tapScrolling nem chiado de arrasto sem fim).
      unawaited(controller.tune(stations[page]));
      return;
    }
    _tapScrolling = true;
    if (!controller.settings.tuningNoiseEnabled) {
      // Sem chiado não há pré-carga (cortaria a música tocando):
      // sintoniza já no toque, sem esperar a animação acabar.
      unawaited(controller.tune(stations[page]));
    } else if (controller.trackCountOf(stations[page].id) > 0) {
      controller.beginStationDrag();
      // Carrega durante a animação até a vizinha, não depois dela.
      controller.preloadStation(stations[page]);
    }
    _pageController?.animateToPage(
      page,
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeOut,
    );
  }

  /// Chiado desde o início do arrasto; sintonia quando assentar.
  /// `dragDetails` só vem em gesto do usuário — abertura, reancorar
  /// e sincronização programática passam direto.
  bool _onScrollNotification(ScrollNotification notification) {
    // Rolagem das outras seções (presets/sliders) nunca é
    // gesto na fileira: não sintoniza nem dispara chiado.
    if (_section != MainSection.radio) return false;
    final dragDetails = switch (notification) {
      ScrollStartNotification(:final dragDetails) => dragDetails,
      ScrollUpdateNotification(:final dragDetails) => dragDetails,
      _ => null,
    };
    if (dragDetails != null && !_userDragging) {
      // Primeiro movimento do arrasto: música corta e chiado entra
      // já. ScrollUpdate é backup se o Start passar sem dragDetails.
      _userDragging = true;
      _tapScrolling = false;
      controller.beginStationDrag();
    } else if (notification is ScrollEndNotification) {
      final stations = controller.visibleStations;
      if (stations.isEmpty) return false;
      final settled = (_pageController?.page?.round() ?? _page)
          .clamp(0, stations.length - 1);
      _page = settled;
      if (_userDragging || _tapScrolling) {
        _userDragging = false;
        _tapScrolling = false;
        unawaited(controller.endStationDrag(stations[settled]));
      } else if (!_programmaticScrolling &&
          stations[settled].id != controller.currentStation?.id) {
        // Roda do mouse/trackpad: sintoniza no assento, com o
        // chiado curto da troca (sem arrasto não há chiado prévio).
        unawaited(controller.tune(stations[settled]));
      }
    }
    return false;
  }

  /// Estações ligadas/desligadas mudam o tamanho da fileira e a
  /// página passaria a apontar pra outra estação: salta (sem
  /// animar nem sintonizar) pra página da estação atual.
  void _reanchorIfStationsChanged(
    List<Station> stations,
    int currentIndex,
  ) {
    final signature = stations.map((s) => s.id).join(',');
    if (_stationsSignature == signature) return;
    final firstBuild = _stationsSignature == null;
    _stationsSignature = signature;
    if (firstBuild || _pageController == null || stations.isEmpty) return;
    _page = currentIndex >= 0
        ? currentIndex
        : _page.clamp(0, stations.length - 1);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !(_pageController?.hasClients ?? false)) return;
      _programmaticScrolling = true;
      _pageController!.jumpToPage(_page);
      scheduleMicrotask(() => _programmaticScrolling = false);
    });
  }

  /// Trocar de seção não sintoniza, não dispara chiado e não
  /// muda a equalização. No PERSON, os sliders partem
  /// do som atual; só mexer neles salva e aplica o ajuste.
  void _selectSection(MainSection section) {
    if (section == _section) return;
    setState(() => _section = section);
    if (section == MainSection.radio) {
      // Voltar para a Rádio mantém a estação tocando centrada
      // na fileira, sem sintonizar de novo nem mexer no som.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _section != MainSection.radio) return;
        final stations = controller.visibleStations;
        final current = controller.currentStation;
        if (current == null || stations.isEmpty) return;
        final index = stations.indexWhere((s) => s.id == current.id);
        if (index < 0) return;
        _page = index;
        final pageController = _pageController;
        if (pageController == null || !pageController.hasClients) {
          return;
        }
        if ((pageController.page?.round() ?? index) == index) return;
        _programmaticScrolling = true;
        pageController.jumpToPage(index);
        scheduleMicrotask(() => _programmaticScrolling = false);
      });
    }
  }

  /// EQUAL/PERSON com os controles de reprodução
  /// embaixo: a música continua tocando e dá para pausar/pular
  /// sem voltar para a seção Rádio.
  Widget _withControls(
    Widget panel, {
    required bool compact,
    double sideInset = 0,
  }) {
    return Column(
      children: [
        // Reserva igual dos dois lados (a largura do menu): o
        // painel desvia do menu da esquerda e continua centrado
        // na tela, na mesma altura/centro do menu e do player.
        // Só com reserva à esquerda ele ficava puxado pra direita
        // metade da largura do menu — botões fora do centro.
        Expanded(
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: sideInset),
            child: panel,
          ),
        ),
        PlaybackControls(
          controller: controller,
          playSize: compact ? 54 : 64,
          skipSize: compact ? 44 : 52,
          spacing: 24,
        ),
        SizedBox(height: compact ? 10 : 18),
      ],
    );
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
    // Abre na última estação lembrada.
    final initialPage = initialIndex < 0 ? 0 : initialIndex;
    if (_pageController == null) _page = initialPage;
    _reanchorIfStationsChanged(stations, initialIndex);

    return NotificationListener<ScrollNotification>(
      onNotification: _onScrollNotification,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final kind = radioLayoutForSize(constraints.biggest);
          final pageController = _controllerFor(kind, initialPage);
          final portrait = kind == RadioLayoutKind.portraitPhone;
          final compact = kind != RadioLayoutKind.wide;
          // Menu por cima, na esquerda: fileira e player centrados
          // na tela (não no espaço que sobra), e os cartões somem
          // por completo antes de chegar no menu/tracinho.
          final menuWidth = mainMenuWidth(compact: compact);
          final fadeBeforeX = portrait ? null : menuWidth + 6;
          final radio = switch (kind) {
            RadioLayoutKind.wide => WideRadioLayout(
                controller: controller,
                pageController: pageController,
                onPageChanged: _onPageChanged,
                onStationTap: _onStationTap,
                fadeBeforeX: fadeBeforeX,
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
                fadeBeforeX: fadeBeforeX,
              ),
          };
          Widget contentFor(MainSection section) => switch (section) {
                MainSection.radio => radio,
                MainSection.equalizer => _withControls(
                    EqualizerPresetsPanel(controller: controller),
                    compact: compact,
                    sideInset: portrait ? 0 : menuWidth,
                  ),
                MainSection.custom => _withControls(
                    CustomEqualizerPanel(
                      controller: controller,
                      vertical: portrait,
                    ),
                    compact: compact,
                    sideInset: portrait ? 0 : menuWidth,
                  ),
              };
          final menu = MainMenu(
            section: _section,
            onSelected: _selectSection,
            vertical: !portrait,
            compact: compact,
          );
          // Seções sempre montadas, troca com fade curto. Antes
          // o AnimatedSwitcher desmontava a Rádio ao sair dela:
          // o PageView remontava na página inicial do
          // PageController e a estação tocando voltava fora do
          // centro, dessincronizada da fileira. Montada, a
          // posição da fileira não se perde.
          final animatedContent = Stack(
            children: [
              for (final section in MainSection.values)
                Positioned.fill(
                  child: AnimatedOpacity(
                    opacity: section == _section ? 1 : 0,
                    duration: const Duration(milliseconds: 180),
                    curve: Curves.easeOut,
                    child: IgnorePointer(
                      ignoring: section != _section,
                      child: ExcludeSemantics(
                        excluding: section != _section,
                        // Fora do foco também: teclado/controle não
                        // alcança controle de seção invisível.
                        child: ExcludeFocus(
                          excluding: section != _section,
                          child: contentFor(section),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          );
          return Column(
            children: [
              RadioHeader(
                controller: controller,
                compact: compact,
                portrait: portrait,
              ),
              // Respiro entre cabeçalho e menu no celular em pé:
              // sem ele o menu ficava colado na logo/título.
              if (portrait) ...[const SizedBox(height: 14), menu],
              Expanded(
                child: portrait
                    ? animatedContent
                    : Stack(
                        children: [
                          // Conteúdo em tela cheia: fileira e player
                          // centrados na tela, menu por cima.
                          Positioned.fill(child: animatedContent),
                          // Menu centrado na área acima dos
                          // controles de reprodução — a mesma
                          // altura em que os painéis do EQUAL/
                          // PERSON centram. Centrado na área
                          // inteira, ele ficava meia altura dos
                          // controles abaixo do centro dos
                          // botões e dos ícones das rádios.
                          Positioned(
                            left: 0,
                            top: 0,
                            bottom: compact ? 64 : 82,
                            child: Center(child: menu),
                          ),
                        ],
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}

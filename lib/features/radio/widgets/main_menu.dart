// material.dart (não material_ui) p/ compatibilidade com Flutter >= 3.27.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// Seções da tela principal, na ordem do menu: EQUAL em cima,
/// RÁDIO no meio e PERSON embaixo. A tela abre na Rádio, com o
/// selecionado no centro e um item de cada lado — simetria.
enum MainSection { equalizer, radio, custom }

extension MainSectionLabel on MainSection {
  String get label => switch (this) {
        MainSection.radio => 'RÁDIO',
        MainSection.equalizer => 'EQUAL',
        MainSection.custom => 'PERSON',
      };
}

/// Largura da coluna do menu (horizontal/multimídia), já contando
/// o tracinho do selecionado quase colado nas palavras curtas
/// (RÁDIO/EQUAL/PERSON, simétricas). A fileira de estações usa
/// isso para sumir por completo antes de chegar no menu.
double mainMenuWidth({required bool compact}) => compact ? 120 : 136;

/// Menu de três itens igual ao da referência, em slide como a
/// fileira de estações: arrastar desliza entre as seções, o
/// selecionado fica no centro, levemente maior, com o tracinho
/// branco ao lado (embaixo, no celular em pé). Horizontal/
/// multimídia fica em coluna na esquerda; celular em pé, em
/// linha no topo. Trocar de seção nunca dispara chiado — chiado
/// é só sintonia de estação.
class MainMenu extends StatefulWidget {
  const MainMenu({
    super.key,
    required this.section,
    required this.onSelected,
    required this.vertical,
    this.compact = false,
  });

  final MainSection section;
  final ValueChanged<MainSection> onSelected;

  /// true: coluna na esquerda. false: linha no topo.
  final bool vertical;

  final bool compact;

  @override
  State<MainMenu> createState() => _MainMenuState();
}

class _MainMenuState extends State<MainMenu> {
  /// Deslocamento do dedo durante o arrasto (px). Ao soltar,
  /// passa do limiar troca de seção; senão volta pro centro.
  double _dragOffset = 0;
  bool _dragging = false;

  double get _slotExtent => widget.vertical
      ? (widget.compact ? 46 : 54)
      : MediaQuery.sizeOf(context).width / MainSection.values.length;

  /// Posição contínua do slide: índice da seção menos o arrasto.
  /// Arrastar para cima/esquerda traz a próxima seção pro centro.
  double get _position =>
      widget.section.index - _dragOffset / _slotExtent;

  void _onDragUpdate(double delta) {
    final atStart = widget.section.index == 0 && delta > 0;
    final atEnd = widget.section.index == MainSection.values.length - 1 &&
        delta < 0;
    setState(() {
      _dragging = true;
      // Nas pontas o slide resiste, como a fileira de estações.
      final limit = atStart || atEnd ? 18.0 : _slotExtent;
      _dragOffset = (_dragOffset + delta).clamp(-limit, limit);
    });
  }

  void _onDragEnd(double velocity) {
    const threshold = 28.0;
    var next = widget.section.index;
    if (_dragOffset < -threshold || velocity < -350) next++;
    if (_dragOffset > threshold || velocity > 350) next--;
    setState(() {
      _dragging = false;
      _dragOffset = 0;
    });
    next = next.clamp(0, MainSection.values.length - 1);
    if (next != widget.section.index) {
      widget.onSelected(MainSection.values[next]);
    }
  }

  /// Gesto cancelado (ex.: outro reconhecedor venceu): sem isto
  /// o slide ficava preso deslocado, com _dragging ligado.
  void _onDragCancel() {
    if (!_dragging && _dragOffset == 0) return;
    setState(() {
      _dragging = false;
      _dragOffset = 0;
    });
  }

  Widget _item(MainSection item, double position) {
    final distance = (item.index - position).abs().clamp(0.0, 1.0);
    // Fonte contida para as três palavras curtas ficarem
    // simétricas na coluna do menu, sem cortar.
    final baseSize = widget.vertical ? (widget.compact ? 17.5 : 20.5) : 15.5;
    // Selecionado levemente maior, como na referência; o tamanho
    // acompanha o slide, crescendo ao chegar no centro.
    final fontSize = baseSize * (1.22 - 0.22 * distance);
    final alpha = 1 - 0.4 * distance;
    // Mesmo padrão dos presets: botão + selecionado + rótulo.
    return Semantics(
      button: true,
      selected: item == widget.section,
      label: item.label,
      child: InkWell(
        borderRadius: BorderRadius.circular(6),
        onTap: () => widget.onSelected(item),
        // Align expande até o slot inteiro: o alvo de toque é o
        // slot, não só a palavra; a palavra fica onde estava e
        // encolhe (scaleDown) se faltar largura, sem cortar.
        child: Align(
          alignment: widget.vertical
              ? Alignment.centerLeft
              : Alignment.center,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: widget.vertical
                ? Alignment.centerLeft
                : Alignment.center,
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: widget.vertical ? 10 : 6,
                vertical: 6,
              ),
              child: Text(
                item.label,
                maxLines: 1,
                softWrap: false,
                style: TextStyle(
                  fontFamily: 'sans-serif-condensed',
                  fontSize: fontSize,
                  fontWeight: distance < 0.5
                      ? FontWeight.w700
                      : FontWeight.w600,
                  letterSpacing: 1.2,
                  color: Colors.white.withValues(alpha: alpha),
                  shadows: const [
                    Shadow(color: Colors.black87, blurRadius: 6),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// X do tracinho na coluna: quase colado nas palavras, com a
  /// largura da maior (PERSON) de referência — nem longe delas,
  /// nem cortando. Conta o encolhimento do FittedBox quando a
  /// palavra não cabe na coluna.
  double get _tickLeft {
    final baseSize = widget.compact ? 17.5 : 20.5;
    final painter = TextPainter(
      text: TextSpan(
        text: MainSection.custom.label,
        style: TextStyle(
          fontFamily: 'sans-serif-condensed',
          fontSize: baseSize * 1.22,
          fontWeight: FontWeight.w700,
          letterSpacing: 1.2,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final leftMargin = widget.compact ? 12.0 : 20.0;
    // Largura útil da palavra: coluna menos margens e o padding
    // horizontal do item (10 de cada lado).
    final available =
        mainMenuWidth(compact: widget.compact) - leftMargin - 16 - 20;
    final wordWidth = painter.width.clamp(0.0, available);
    painter.dispose();
    return leftMargin + 10 + wordWidth + 6;
  }

  /// Tracinho branco do selecionado, igual ao da referência.
  Widget _tick() {
    return Container(
      width: widget.vertical ? 4 : 30,
      height: widget.vertical ? 30 : 4,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(2),
        boxShadow: const [
          BoxShadow(color: Colors.black87, blurRadius: 6),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final slot = _slotExtent;
    // Slide animado: durante o arrasto segue o dedo; ao soltar
    // ou tocar, assenta na seção em 220ms.
    final slide = TweenAnimationBuilder<double>(
      tween: Tween<double>(end: _position),
      duration: _dragging
          ? Duration.zero
          : const Duration(milliseconds: 220),
      curve: Curves.easeOut,
      builder: (context, position, _) {
        if (widget.vertical) {
          return Stack(
            children: [
              for (final item in MainSection.values)
                Positioned(
                  left: widget.compact ? 12 : 20,
                  right: 16,
                  top: slot + (item.index - position) * slot,
                  height: slot,
                  child: _item(item, position),
                ),
              // Tracinho fixo no centro, quase colado nas
              // palavras do menu.
              Positioned(
                left: _tickLeft,
                top: slot * 1.5 - 15,
                child: _tick(),
              ),
            ],
          );
        }
        return Stack(
          children: [
            for (final item in MainSection.values)
              Positioned(
                left: slot + (item.index - position) * slot,
                width: slot,
                top: 0,
                height: 46,
                child: _item(item, position),
              ),
            Positioned(
              left: slot * 1.5 - 15,
              bottom: 2,
              child: _tick(),
            ),
          ],
        );
      },
    );

    if (widget.vertical) {
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onVerticalDragUpdate: (details) => _onDragUpdate(details.delta.dy),
        onVerticalDragEnd: (details) =>
            _onDragEnd(details.primaryVelocity ?? 0),
        onVerticalDragCancel: _onDragCancel,
        child: SizedBox(
          width: mainMenuWidth(compact: widget.compact),
          height: slot * MainSection.values.length,
          child: slide,
        ),
      );
    }
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onHorizontalDragUpdate: (details) => _onDragUpdate(details.delta.dx),
      onHorizontalDragEnd: (details) =>
          _onDragEnd(details.primaryVelocity ?? 0),
      onHorizontalDragCancel: _onDragCancel,
      child: SizedBox(height: 56, child: slide),
    );
  }
}

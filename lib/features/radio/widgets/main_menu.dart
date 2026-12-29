// material.dart (não material_ui) p/ compatibilidade com Flutter >= 3.27.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// Seções da tela principal, na ordem do menu.
enum MainSection { radio, equalizer, custom }

extension MainSectionLabel on MainSection {
  String get label => switch (this) {
        MainSection.radio => 'RÁDIO',
        MainSection.equalizer => 'EQUALIZADOR',
        MainSection.custom => 'PERSONALIZADO',
      };
}

/// Menu de três itens igual ao da referência: simétrico, com o
/// selecionado levemente maior. Horizontal/multimídia fica em
/// coluna na esquerda; celular em pé, em linha no topo.
/// Trocar de seção nunca dispara chiado — chiado é só sintonia.
class MainMenu extends StatelessWidget {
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

  Widget _item(MainSection item) {
    final selected = item == section;
    final baseSize = vertical ? (compact ? 20.0 : 24.0) : 17.0;
    return InkWell(
      borderRadius: BorderRadius.circular(6),
      onTap: () => onSelected(item),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: vertical ? 10 : 8,
          vertical: vertical ? 8 : 6,
        ),
        child: AnimatedDefaultTextStyle(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
          style: TextStyle(
            fontFamily: 'sans-serif-condensed',
            // Selecionado levemente maior, como na referência.
            fontSize: selected ? baseSize * 1.22 : baseSize,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
            letterSpacing: 1.2,
            color: Colors.white.withValues(alpha: selected ? 1 : 0.6),
            shadows: const [
              Shadow(color: Colors.black87, blurRadius: 6),
            ],
          ),
          child: Text(item.label, maxLines: 1, softWrap: false),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final items = [for (final item in MainSection.values) _item(item)];
    if (vertical) {
      return Padding(
        padding: EdgeInsets.fromLTRB(compact ? 12 : 20, 8, 4, 8),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: items,
        ),
      );
    }
    // Linha no topo: encolhe junta em tela estreita, sem overflow.
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: items,
        ),
      ),
    );
  }
}

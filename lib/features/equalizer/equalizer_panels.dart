// material.dart (não material_ui) p/ compatibilidade com Flutter >= 3.27.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../domain/models/app_settings.dart';
import '../../services/radio_controller.dart';

/// Telas do menu principal ligadas ao equalizador: presets
/// pré-programados e ajuste Person. Ficam fora das
/// Configurações para terem espaço de verdade em qualquer tela.
const _font = 'sans-serif-condensed';

/// Preto levemente opaco compartilhado pelo cartão do
/// Person e pelos botões de preset: mesmo fundo nas
/// duas telas, sem o botão destoar da paisagem.
final _panelColor = Colors.black.withValues(alpha: 0.45);

Future<void> _applyPreset(
  RadioController controller,
  String preset,
  List<double> gains,
) {
  return controller.updateSettings(
    controller.settings.copyWith(
      eqPreset: preset,
      eqGainsDb: List<double>.of(gains),
    ),
  );
}

/// Cartão translúcido sobre o fundo Vice City: legível sem
/// esconder a paisagem.
class _PanelCard extends StatelessWidget {
  const _PanelCard({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: _panelColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
      ),
      child: child,
    );
  }
}

/// Conteúdo centrado na altura disponível, com rolagem só
/// quando ele não couber. Sem isto, o cartão dos sliders e os
/// botões de preset ficavam colados no topo da área do painel.
class _CenteredPanel extends StatelessWidget {
  const _CenteredPanel({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final available = constraints.maxHeight;
        final minHeight =
            available.isFinite && available > 24 ? available - 24 : 0.0;
        return SingleChildScrollView(
          // Respiro igual em cima e embaixo: com padding
          // assimétrico o centro do conteúdo saía do centro
          // da área do painel.
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: minHeight),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 880),
                child: child,
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Equalizador: só os presets prontos, botão simples — clicou,
/// ajustou, acabou. Sem cartão atrás nem texto de ganhos; o
/// ajuste à mão mora na tela Person.
class EqualizerPresetsPanel extends StatelessWidget {
  const EqualizerPresetsPanel({super.key, required this.controller});

  final RadioController controller;

  @override
  Widget build(BuildContext context) {
    final settings = controller.settings;
    return _CenteredPanel(
      // Grade de botões todos da mesma largura: com largura
      // pelo texto, cada linha terminava num ponto e o
      // conjunto parecia desalinhado, mesmo centrado.
      child: LayoutBuilder(
        builder: (context, constraints) {
          // Tela baixa pede mais colunas, senão a grade fica
          // alta demais e rola; o texto encolhe se precisar.
          final short = MediaQuery.sizeOf(context).height < 500;
          final columns = (constraints.maxWidth / (short ? 128 : 144))
              .floor()
              .clamp(2, 6);
          final buttonWidth =
              (constraints.maxWidth - (columns - 1) * 8) / columns;
          return Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final preset in kEqPresets.keys)
                SizedBox(
                  width: buttonWidth,
                  child: _PresetButton(
                    label: preset,
                    selected: settings.eqPreset == preset,
                    onTap: () => _applyPreset(
                      controller,
                      preset,
                      kEqPresets[preset]!,
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// Botão de preset com o mesmo preto levemente opaco do
/// cartão do Person e sombra deslocada para baixo:
/// profundidade sobre a paisagem sem o preto chapado.
class _PresetButton extends StatelessWidget {
  const _PresetButton({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(999);
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: radius,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.35),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Material(
          color: selected ? Colors.white : _panelColor,
          borderRadius: radius,
          child: InkWell(
            borderRadius: radius,
            onTap: onTap,
            child: Container(
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 10,
              ),
              decoration: BoxDecoration(
                borderRadius: radius,
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.25),
                ),
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  maxLines: 1,
                  softWrap: false,
                  style: TextStyle(
                    fontFamily: _font,
                    fontSize: 17,
                    fontWeight:
                        selected ? FontWeight.w700 : FontWeight.w400,
                    color: selected ? Colors.black87 : Colors.white,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Person: só os sliders das 5 bandas, nas posições da
/// equalização que está tocando. Abrir a tela não muda o som;
/// mexer num slider salva e aplica como Person. No
/// celular em pé os sliders são verticais (sobem);
/// deitado/multimídia, horizontais.
class CustomEqualizerPanel extends StatelessWidget {
  const CustomEqualizerPanel({
    super.key,
    required this.controller,
    required this.vertical,
  });

  final RadioController controller;

  /// Celular em pé: slider vertical, para cima.
  final bool vertical;

  Future<void> _applyCustom(
    int band,
    double value, {
    required bool persist,
  }) async {
    await controller.updateSettings(
      settingsWithCustomEqBand(controller.settings, band, value),
      persist: persist,
    );
  }

  SliderThemeData _sliderTheme(
    BuildContext context, {
    required bool vertical,
  }) {
    // Tela baixa (celular deitado): overlay menor para as 5
    // bandas caberem sem rolagem no Person.
    final short = MediaQuery.sizeOf(context).height < 500;
    return SliderTheme.of(context).copyWith(
      // Vertical é o slider girado: o balãozinho do valor
      // giraria junto e ficaria de lado. O valor já aparece
      // fixo acima de cada banda.
      showValueIndicator:
          vertical ? ShowValueIndicator.never : null,
      activeTrackColor: Colors.white,
      inactiveTrackColor: Colors.white.withValues(alpha: 0.3),
      thumbColor: Colors.white,
      overlayColor: Colors.white.withValues(alpha: 0.2),
      overlayShape: RoundSliderOverlayShape(
        overlayRadius: short ? 14 : 24,
      ),
      thumbShape: RoundSliderThumbShape(
        enabledThumbRadius: short ? 9 : 10,
      ),
      valueIndicatorColor: Colors.black87,
      valueIndicatorTextStyle: const TextStyle(
        fontFamily: _font,
        color: Colors.white,
      ),
    );
  }

  Widget _slider(
    BuildContext context,
    int band, {
    required bool vertical,
  }) {
    final value = controller.settings.eqGainsDb[band]
        .clamp(kEqMinDb, kEqMaxDb)
        .toDouble();
    return SliderTheme(
      data: _sliderTheme(context, vertical: vertical),
      child: Slider(
        value: value,
        min: kEqMinDb,
        max: kEqMaxDb,
        divisions: 40,
        label: _formatDb(value),
        onChanged: (next) => _applyCustom(band, next, persist: false),
        onChangeEnd: (next) => _applyCustom(band, next, persist: true),
      ),
    );
  }

  String _formatDb(double value) {
    final text = value == value.roundToDouble()
        ? value.round().toString()
        : value.toStringAsFixed(1).replaceAll('.', ',');
    return '$text dB';
  }

  String _valueLabel(int band) =>
      _formatDb(controller.settings.eqGainsDb[band]);

  Widget _horizontalBands(BuildContext context) {
    final narrow = MediaQuery.sizeOf(context).width < 600;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < kEqBandLabels.length; i++)
          Row(
            children: [
              SizedBox(
                width: narrow ? 104 : 140,
                child: Text(
                  kEqBandLabels[i],
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: _font,
                    fontSize: 16,
                    height: 1.15,
                    color: Colors.white70,
                  ),
                ),
              ),
              Expanded(child: _slider(context, i, vertical: false)),
              SizedBox(
                width: 56,
                // "-10 dB" numa linha só: encolhe se a fonte do
                // sistema for grande, nunca quebra em duas.
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: Text(
                    _valueLabel(i),
                    textAlign: TextAlign.right,
                    maxLines: 1,
                    softWrap: false,
                    style: const TextStyle(
                      fontFamily: _font,
                      fontSize: 16,
                      color: Colors.white70,
                    ),
                  ),
                ),
              ),
            ],
          ),
      ],
    );
  }

  Widget _verticalBands(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        // Altura útil do slider depois do valor e do rótulo.
        final sliderHeight = (constraints.maxHeight - 92).clamp(120.0, 520.0);
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < kEqBandLabels.length; i++)
              Expanded(
                child: Column(
                  children: [
                    // "-10 dB" numa linha só, encolhendo se
                    // faltar largura na coluna da banda.
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        _valueLabel(i),
                        maxLines: 1,
                        softWrap: false,
                        style: const TextStyle(
                          fontFamily: _font,
                          fontSize: 16,
                          color: Colors.white70,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Expanded(
                      child: Center(
                        child: SizedBox(
                          width: sliderHeight,
                          // Girado -90°: arrastar para cima aumenta.
                          child: RotatedBox(
                            quarterTurns: 3,
                            child: _slider(context, i, vertical: true),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      height: 44,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          kEqBandLabels[i],
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          style: const TextStyle(
                            fontFamily: _font,
                            fontSize: 15,
                            height: 1.15,
                            color: Colors.white70,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (vertical) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: _PanelCard(
          child: Column(
            children: [
              Expanded(child: _verticalBands(context)),
            ],
          ),
        ),
      );
    }
    return _CenteredPanel(
      child: _PanelCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _horizontalBands(context),
          ],
        ),
      ),
    );
  }
}

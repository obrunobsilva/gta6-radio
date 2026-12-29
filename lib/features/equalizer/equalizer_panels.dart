// material.dart (não material_ui) p/ compatibilidade com Flutter >= 3.27.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../domain/models/app_settings.dart';
import '../../services/radio_controller.dart';

/// Telas do menu principal ligadas ao equalizador: presets
/// pré-programados e ajuste Personalizado. Ficam fora das
/// Configurações para terem espaço de verdade em qualquer tela.
const _font = 'sans-serif-condensed';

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
        color: Colors.black.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
      ),
      child: child,
    );
  }
}

String _gainsSummary(List<double> gains) => gains
    .map((gain) => gain.round() > 0 ? '+${gain.round()}' : '${gain.round()}')
    .join('  ');

/// Equalizador: só os presets prontos. O ajuste à mão mora na
/// tela Personalizado, sem misturar as duas coisas.
class EqualizerPresetsPanel extends StatelessWidget {
  const EqualizerPresetsPanel({super.key, required this.controller});

  final RadioController controller;

  @override
  Widget build(BuildContext context) {
    final settings = controller.settings;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 880),
          child: _PanelCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final preset in kEqPresets.keys)
                      ChoiceChip(
                        label: Text(preset),
                        selected: settings.eqPreset == preset,
                        showCheckmark: false,
                        backgroundColor:
                            Colors.white.withValues(alpha: 0.12),
                        selectedColor: Colors.white,
                        side: BorderSide(
                          color: Colors.white.withValues(alpha: 0.35),
                        ),
                        labelStyle: TextStyle(
                          fontFamily: _font,
                          fontSize: 17,
                          fontWeight: settings.eqPreset == preset
                              ? FontWeight.w700
                              : FontWeight.w400,
                          color: settings.eqPreset == preset
                              ? Colors.black87
                              : Colors.white,
                        ),
                        onSelected: (_) => _applyPreset(
                          controller,
                          preset,
                          kEqPresets[preset]!,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                Text(
                  settings.eqPreset == kEqCustomPreset
                      ? 'Tocando no Personalizado: '
                          '${_gainsSummary(settings.eqCustomGainsDb)} dB'
                      : '${settings.eqPreset}: '
                          '${_gainsSummary(settings.eqGainsDb)} dB',
                  style: const TextStyle(
                    fontFamily: _font,
                    fontSize: 17,
                    color: Colors.white70,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Ganhos por banda: 60 Hz, 230 Hz, 910 Hz, '
                  '3,6 kHz e 14 kHz. Para ajustar à mão, use '
                  'o Personalizado no menu.',
                  style: TextStyle(
                    fontFamily: _font,
                    fontSize: 15,
                    color: Colors.white54,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Personalizado: só os sliders das 5 bandas. Mexer salva como
/// a última configuração feita à mão. No celular em pé os
/// sliders são verticais (sobem); deitado/multimídia, horizontais.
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
    final settings = controller.settings;
    final gains = List<double>.of(settings.eqCustomGainsDb);
    gains[band] = value;
    await controller.updateSettings(
      settings.copyWith(
        eqPreset: kEqCustomPreset,
        eqGainsDb: List<double>.of(gains),
        eqCustomGainsDb: gains,
      ),
      persist: persist,
    );
  }

  SliderThemeData _sliderTheme(BuildContext context) {
    return SliderTheme.of(context).copyWith(
      activeTrackColor: Colors.white,
      inactiveTrackColor: Colors.white.withValues(alpha: 0.3),
      thumbColor: Colors.white,
      overlayColor: Colors.white.withValues(alpha: 0.2),
      valueIndicatorColor: Colors.black87,
      valueIndicatorTextStyle: const TextStyle(
        fontFamily: _font,
        color: Colors.white,
      ),
    );
  }

  Widget _slider(BuildContext context, int band) {
    final value = controller.settings.eqCustomGainsDb[band]
        .clamp(kEqMinDb, kEqMaxDb)
        .toDouble();
    return SliderTheme(
      data: _sliderTheme(context),
      child: Slider(
        value: value,
        min: kEqMinDb,
        max: kEqMaxDb,
        divisions: 20,
        label: '${value.round()} dB',
        onChanged: (next) => _applyCustom(band, next, persist: false),
        onChangeEnd: (next) => _applyCustom(band, next, persist: true),
      ),
    );
  }

  String _valueLabel(int band) =>
      '${controller.settings.eqCustomGainsDb[band].round()} dB';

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
              Expanded(child: _slider(context, i)),
              SizedBox(
                width: 56,
                child: Text(
                  _valueLabel(i),
                  textAlign: TextAlign.right,
                  style: const TextStyle(
                    fontFamily: _font,
                    fontSize: 16,
                    color: Colors.white70,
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
                    Text(
                      _valueLabel(i),
                      maxLines: 1,
                      style: const TextStyle(
                        fontFamily: _font,
                        fontSize: 16,
                        color: Colors.white70,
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
                            child: _slider(context, i),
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
    final hint = const Text(
      'Mexer nos controles salva como Personalizado, com a '
      'última configuração que você fez.',
      style: TextStyle(
        fontFamily: _font,
        fontSize: 15,
        color: Colors.white54,
      ),
    );
    if (vertical) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: _PanelCard(
          child: Column(
            children: [
              Expanded(child: _verticalBands(context)),
              const SizedBox(height: 10),
              hint,
            ],
          ),
        ),
      );
    }
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 880),
          child: _PanelCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _horizontalBands(context),
                const SizedBox(height: 10),
                hint,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

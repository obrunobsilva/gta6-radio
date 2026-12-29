// material.dart (não material_ui) p/ compatibilidade com Flutter >= 3.27.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../domain/models/app_settings.dart';
import '../../services/radio_controller.dart';

/// Equalização dentro das Configurações: botões de preset
/// (os principais) e sliders das 5 bandas do Personalizado,
/// nos dois sentidos de tela — sem menu na tela inicial e
/// sem drawer. Cores neutras iguais às das Configurações.
const _font = 'sans-serif-condensed';
const _text = Color(0xFFF2F2F2);
const _muted = Color(0xFFA8A8AD);
const _border = Color(0xFF2E2E33);
const _background = Color(0xFF121214);

class EqualizerSettingsContent extends StatelessWidget {
  const EqualizerSettingsContent({super.key, required this.controller});

  final RadioController controller;

  Future<void> _applyPreset(String preset, List<double> gains) {
    return controller.updateSettings(
      controller.settings.copyWith(
        eqPreset: preset,
        eqGainsDb: List<double>.of(gains),
      ),
    );
  }

  Future<void> _applyCustomBand(
    int band,
    double value, {
    required bool persist,
  }) {
    // Mexer num slider parte do som que está tocando e vira
    // Personalizado; só abrir as Configurações não muda nada.
    return controller.updateSettings(
      settingsWithCustomEqBand(controller.settings, band, value),
      persist: persist,
    );
  }

  String _formatDb(double value) {
    final text = value == value.roundToDouble()
        ? value.round().toString()
        : value.toStringAsFixed(1).replaceAll('.', ',');
    return '$text dB';
  }

  Widget _presetButton(String label, bool selected, VoidCallback onTap) {
    final radius = BorderRadius.circular(999);
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: Material(
        color: selected ? _text : Colors.transparent,
        borderRadius: radius,
        child: InkWell(
          borderRadius: radius,
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 10,
            ),
            decoration: BoxDecoration(
              borderRadius: radius,
              border: Border.all(color: selected ? _text : _border),
            ),
            child: Text(
              label,
              maxLines: 1,
              softWrap: false,
              style: TextStyle(
                fontFamily: _font,
                fontSize: 17,
                fontWeight:
                    selected ? FontWeight.w700 : FontWeight.w400,
                color: selected ? _background : _text,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _bandRow(BuildContext context, int band) {
    final settings = controller.settings;
    final value =
        settings.eqGainsDb[band].clamp(kEqMinDb, kEqMaxDb).toDouble();
    final narrow = MediaQuery.sizeOf(context).width < 600;
    return Row(
      children: [
        SizedBox(
          width: narrow ? 104 : 140,
          child: Text(
            kEqBandLabels[band],
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontFamily: _font,
              fontSize: 16,
              height: 1.15,
              color: _muted,
            ),
          ),
        ),
        Expanded(
          child: SliderTheme(
            data: SliderTheme.of(context).copyWith(
              activeTrackColor: _text,
              inactiveTrackColor: _border,
              thumbColor: _text,
              overlayColor: _text.withValues(alpha: 0.15),
              valueIndicatorColor: _background,
              valueIndicatorTextStyle: const TextStyle(
                fontFamily: _font,
                color: _text,
              ),
            ),
            child: Slider(
              value: value,
              min: kEqMinDb,
              max: kEqMaxDb,
              divisions: 40,
              label: _formatDb(value),
              onChanged: (next) =>
                  _applyCustomBand(band, next, persist: false),
              onChangeEnd: (next) =>
                  _applyCustomBand(band, next, persist: true),
            ),
          ),
        ),
        SizedBox(
          width: 56,
          // "-10 dB" numa linha só, encolhendo se faltar espaço.
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerRight,
            child: Text(
              _formatDb(settings.eqGainsDb[band]),
              textAlign: TextAlign.right,
              maxLines: 1,
              softWrap: false,
              style: const TextStyle(
                fontFamily: _font,
                fontSize: 16,
                color: _muted,
              ),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = controller.settings;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final preset in kEqPresets.keys)
              _presetButton(
                preset,
                settings.eqPreset == preset,
                () => _applyPreset(preset, kEqPresets[preset]!),
              ),
            _presetButton(
              kEqCustomPreset,
              settings.eqPreset == kEqCustomPreset,
              () => _applyPreset(
                kEqCustomPreset,
                settings.eqCustomGainsDb,
              ),
            ),
          ],
        ),
        const Divider(color: _border, height: 28),
        for (var i = 0; i < kEqBandLabels.length; i++)
          _bandRow(context, i),
      ],
    );
  }
}

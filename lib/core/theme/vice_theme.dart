// material.dart (não material_ui) p/ compatibilidade com Flutter >= 3.27.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// Tema Vice City. Fonte do sistema nos títulos para não embutir
/// fonte de licença duvidosa; troca via [displayFontFamily] (README).
abstract final class ViceColors {
  static const sunsetPink = Color(0xFFFF2E88);
  static const sunsetPurple = Color(0xFF7B2FF7);
  static const sunsetOrange = Color(0xFFFF9E00);
  static const neonCyan = Color(0xFF00E5FF);
  static const night = Color(0xFF12071F);
  static const nightLight = Color(0xFF24103D);
}

const String? displayFontFamily = null; // ex.: 'ViceDisplay'

ThemeData buildViceTheme() {
  final base = ThemeData.dark(useMaterial3: true);
  return base.copyWith(
    scaffoldBackgroundColor: ViceColors.night,
    colorScheme: base.colorScheme.copyWith(
      primary: ViceColors.sunsetPink,
      secondary: ViceColors.neonCyan,
      surface: ViceColors.nightLight,
    ),
    textTheme: base.textTheme.apply(
      fontFamily: displayFontFamily,
      bodyColor: Colors.white,
      displayColor: Colors.white,
    ),
    sliderTheme: const SliderThemeData(
      activeTrackColor: ViceColors.sunsetPink,
      thumbColor: ViceColors.sunsetOrange,
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? ViceColors.sunsetOrange
            : Colors.grey,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? ViceColors.sunsetPink.withValues(alpha: 0.6)
            : Colors.grey.withValues(alpha: 0.4),
      ),
    ),
  );
}

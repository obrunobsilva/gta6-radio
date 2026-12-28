import 'dart:ui' show Size;

/// Layouts da tela principal por espaço disponível: celular em pé,
/// celular deitado e tela larga (multimídia/tablet). Cada um tem
/// arrumação própria, não é só a mesma tela encolhida.
enum RadioLayoutKind { portraitPhone, landscapePhone, wide }

/// Corte (dp) entre celular deitado (640–915) e tela larga
/// (multimídia/tablet, >900).
const double kWideLayoutMinWidth = 900;

/// Decide pelo tamanho disponível, não pelo aparelho: girar o celular
/// ou redimensionar a janela troca o layout na hora.
RadioLayoutKind radioLayoutForSize(Size size) {
  final isPortrait = size.height >= size.width;
  if (isPortrait) return RadioLayoutKind.portraitPhone;
  if (size.width >= kWideLayoutMinWidth) return RadioLayoutKind.wide;
  return RadioLayoutKind.landscapePhone;
}

/// Fração da largura por cartão na fileira: largo no vertical
/// (vizinhas só espiando), estreito na tela larga (várias visíveis).
double stationViewportFraction(RadioLayoutKind kind) => switch (kind) {
      RadioLayoutKind.portraitPhone => 0.54,
      RadioLayoutKind.landscapePhone => 0.34,
      RadioLayoutKind.wide => 0.21,
    };

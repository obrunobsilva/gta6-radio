import 'dart:ui' show Size;

/// Layouts da tela principal por espaço disponível: celular em pé,
/// paisagem de altura curta (celular deitado/multimídia baixa) e tela
/// larga alta (multimídia/tablet).
enum RadioLayoutKind { portraitPhone, landscapePhone, wide }

/// Cortes da tela larga: largura e altura mínimas. Só largura não
/// basta — celular deitado passa de 900dp de largura, mas a altura
/// curta não comporta o chrome alto do layout largo e a fileira
/// de cartões esmaga.
const double kWideLayoutMinWidth = 900;
const double kWideLayoutMinHeight = 560;

/// Decide pelo tamanho disponível, não pelo aparelho: girar o celular
/// ou redimensionar a janela troca o layout na hora.
RadioLayoutKind radioLayoutForSize(Size size) {
  final isPortrait = size.height >= size.width;
  if (isPortrait) return RadioLayoutKind.portraitPhone;
  if (size.width >= kWideLayoutMinWidth &&
      size.height >= kWideLayoutMinHeight) {
    return RadioLayoutKind.wide;
  }
  return RadioLayoutKind.landscapePhone;
}

/// Fração da largura por cartão na fileira. Na paisagem curta o
/// cartão é limitado pela altura disponível; fração perto de 1/5
/// mantém ~5 estações visíveis sem vão enorme entre elas.
double stationViewportFraction(RadioLayoutKind kind) => switch (kind) {
      RadioLayoutKind.portraitPhone => 0.54,
      RadioLayoutKind.landscapePhone => 0.18,
      RadioLayoutKind.wide => 0.21,
    };

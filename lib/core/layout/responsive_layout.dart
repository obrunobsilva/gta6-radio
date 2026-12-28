import 'dart:ui' show Size;

/// Layouts da tela principal conforme o espaço disponível.
///
/// O app roda em três cenários, e cada um merece uma arrumação própria
/// (não é só encolher a mesma tela):
///
/// - [portraitPhone]: celular em pé (vertical). Estação selecionada
///   grande no centro, fileira rolável com cartão largo, nome/música e
///   controles empilhados embaixo, alvos grandes para o polegar.
/// - [landscapePhone]: celular deitado (horizontal). Meio-termo:
///   fileira de estações de um lado, tocando agora + controles do outro,
///   aproveitando a largura sem apertar a altura curta.
/// - [wide]: multimídia do carro / tablet / tela larga em paisagem.
///   O layout original: fileira em destaque com vizinhas visíveis,
///   controles bem grandes para usar dirigindo.
enum RadioLayoutKind { portraitPhone, landscapePhone, wide }

/// Largura mínima (dp) para tratar uma paisagem como tela larga
/// (multimídia/tablet) em vez de celular deitado.
///
/// Celular deitado fica tipicamente entre 640–915 dp de largura;
/// multimídia de carro e tablet em paisagem passam de 900 dp.
const double kWideLayoutMinWidth = 900;

/// Decide o layout pelo tamanho disponível (não pelo aparelho):
/// girar o celular troca o layout na hora, e uma janela redimensionada
/// também. Função pura, testável sem widget.
RadioLayoutKind radioLayoutForSize(Size size) {
  final isPortrait = size.height >= size.width;
  if (isPortrait) return RadioLayoutKind.portraitPhone;
  if (size.width >= kWideLayoutMinWidth) return RadioLayoutKind.wide;
  return RadioLayoutKind.landscapePhone;
}

/// Fração da largura que cada cartão ocupa na fileira de estações.
///
/// - Vertical: cartão bem largo (selecionada domina, vizinhas só
///   espiando nas bordas para indicar que dá para arrastar).
/// - Celular deitado: cartão médio, uma vizinha de cada lado.
/// - Multimídia: cartão estreito, várias estações visíveis de uma vez,
///   igual à roda de rádios do jogo.
double stationViewportFraction(RadioLayoutKind kind) => switch (kind) {
      RadioLayoutKind.portraitPhone => 0.74,
      RadioLayoutKind.landscapePhone => 0.46,
      RadioLayoutKind.wide => 0.30,
    };

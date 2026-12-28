import 'package:flutter_test/flutter_test.dart';
import 'package:gta6_radio/core/utils/circular_index.dart';

void main() {
  group('fileira circular', () {
    test('última encosta na primeira nos dois sentidos', () {
      const length = 22;
      final base = circularBasePage(length);
      // Flash FM (0): arrastar pra esquerda cai na Symphony (21).
      expect(circularRealIndex(base - 1, length), 21);
      // Symphony (21): arrastar pra direita volta pra Flash (0).
      expect(circularRealIndex(base + 21 + 1, length), 0);
      expect(circularRealIndex(base, length), 0);
    });

    test('sincronizar pega o caminho curto', () {
      const length = 22;
      final base = circularBasePage(length);
      // Da Flash pra Symphony: um passo pra esquerda, não 21 pra direita.
      expect(
        nearestCircularPage(
          currentVirtual: base,
          targetReal: 21,
          length: length,
        ),
        base - 1,
      );
      // Da Symphony pra Flash: um passo pra direita.
      expect(
        nearestCircularPage(
          currentVirtual: base + 21,
          targetReal: 0,
          length: length,
        ),
        base + 22,
      );
      // Já na estação: não mexe.
      expect(
        nearestCircularPage(
          currentVirtual: base + 5,
          targetReal: 5,
          length: length,
        ),
        base + 5,
      );
    });

    test('poucas estações visíveis continua circular', () {
      expect(circularRealIndex(circularBasePage(2) - 1, 2), 1);
      expect(circularRealIndex(circularBasePage(1) + 7, 1), 0);
    });
  });
}

import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:gta6_radio/core/utils/shuffle_bag.dart';

void main() {
  group('ShuffleBag', () {
    test('sorteia todos sem repetir dentro do ciclo', () {
      final bag = ShuffleBag<int>([1, 2, 3, 4, 5], random: Random(42));
      final drawn = List.generate(5, (_) => bag.next());
      expect(drawn.toSet(), {1, 2, 3, 4, 5});
    });

    test('nunca repete a mesma em seguida, nem na virada do ciclo', () {
      final bag = ShuffleBag<int>([1, 2, 3], random: Random(7));
      var previous = bag.next();
      for (var i = 0; i < 200; i++) {
        final current = bag.next();
        expect(current, isNot(previous));
        previous = current;
      }
    });

    test('estação com uma música só repete ela (não tem outra)', () {
      final bag = ShuffleBag<String>(['única'], random: Random(1));
      expect(bag.next(), 'única');
      expect(bag.next(), 'única');
    });

    test('peek não consome: next devolve o mesmo item', () {
      final bag = ShuffleBag<int>([1, 2, 3], random: Random(3));
      final peeked = bag.peek();
      expect(bag.peek(), peeked);
      expect(bag.next(), peeked);
    });

    test('estação vazia retorna null', () {
      final bag = ShuffleBag<int>([], random: Random(1));
      expect(bag.isEmpty, isTrue);
      expect(bag.next(), isNull);
    });
  });
}

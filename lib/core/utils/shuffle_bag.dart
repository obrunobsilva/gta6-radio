import 'dart:math';

/// Saco embaralhado: sorteia todos os itens sem repetir, depois
/// reembaralha e continua — nunca repetindo o último item sorteado
/// como primeiro do próximo ciclo (se houver mais de um item).
///
/// É o coração do "loop infinito embaralhado" de cada estação.
class ShuffleBag<T> {
  ShuffleBag(List<T> items, {Random? random})
      : _items = List<T>.of(items),
        _random = random ?? Random() {
    _refill();
  }

  final List<T> _items;
  final Random _random;
  final List<T> _bag = <T>[];
  T? _lastDrawn;

  bool get isEmpty => _items.isEmpty;
  int get length => _items.length;

  void _refill() {
    _bag
      ..clear()
      ..addAll(_items)
      ..shuffle(_random);
    // Evita repetir a mesma música em seguida na virada do ciclo.
    if (_bag.length > 1 && _bag.first == _lastDrawn) {
      final swapWith = 1 + _random.nextInt(_bag.length - 1);
      final tmp = _bag[0];
      _bag[0] = _bag[swapWith];
      _bag[swapWith] = tmp;
    }
  }

  /// Próxima música do loop. Null se a estação não tem músicas.
  T? next() {
    if (_items.isEmpty) return null;
    if (_bag.isEmpty) _refill();
    final item = _bag.removeAt(0);
    _lastDrawn = item;
    return item;
  }
}

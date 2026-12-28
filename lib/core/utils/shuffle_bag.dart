import 'dart:math';

/// Saco embaralhado: sorteia todos sem repetir e reembaralha,
/// sem repetir o último do ciclo como primeiro do próximo.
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
    if (_bag.length > 1 && _bag.first == _lastDrawn) {
      final swapWith = 1 + _random.nextInt(_bag.length - 1);
      final tmp = _bag[0];
      _bag[0] = _bag[swapWith];
      _bag[swapWith] = tmp;
    }
  }

  /// Próxima sem consumir (pré-carga durante o arrasto): o
  /// [next] seguinte devolve o mesmo item se nada mudar.
  T? peek() {
    if (_items.isEmpty) return null;
    if (_bag.isEmpty) _refill();
    return _bag.first;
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

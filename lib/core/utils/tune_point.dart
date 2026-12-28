import 'dart:math';

/// Ponto aleatório para "entrar no meio da música" ao sintonizar.
///
/// Sorteia entre o começo e ~80% da duração, evitando cair nos últimos
/// ~10 segundos (sintonizar e a música acabar na sua cara). Nunca é
/// sempre o mesmo segundo: cada sintonia sorteia de novo.
Duration randomTunePoint(Duration duration, {Random? random}) {
  final rng = random ?? Random();
  final totalMs = duration.inMilliseconds;
  if (totalMs <= 0) return Duration.zero;

  // Teto: 80% da duração, mas nunca depois de (duração - 10s).
  final byPercent = (totalMs * 0.8).floor();
  final byTail = totalMs - const Duration(seconds: 10).inMilliseconds;
  var ceiling = byPercent < byTail ? byPercent : byTail;
  if (ceiling < 0) ceiling = 0;

  // Música muito curta: começa do início mesmo.
  if (ceiling == 0) return Duration.zero;
  return Duration(milliseconds: rng.nextInt(ceiling + 1));
}

/// Quanto a estação "andou" enquanto você estava em outra.
///
/// [positionWhenLeft] + tempo decorrido, limitado à duração conhecida.
/// Se passou do fim, retorna null: quem chama sorteia a próxima música
/// e entra nela num ponto aleatório.
Duration? advancedPosition({
  required Duration positionWhenLeft,
  required Duration elapsed,
  required Duration? duration,
}) {
  final advanced = positionWhenLeft + elapsed;
  if (duration != null && advanced >= duration) return null;
  return advanced;
}

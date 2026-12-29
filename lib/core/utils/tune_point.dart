import 'dart:math';

/// Ponto aleatório de sintonia: entre o início e ~80% da duração,
/// evitando os últimos ~10s. Sorteado a cada sintonia.
Duration randomTunePoint(Duration duration, {Random? random}) {
  final rng = random ?? Random();
  final totalMs = duration.inMilliseconds;
  if (totalMs <= 0) return Duration.zero;

  final byPercent = (totalMs * 0.8).floor();
  final byTail = totalMs - const Duration(seconds: 10).inMilliseconds;
  var ceiling = byPercent < byTail ? byPercent : byTail;
  if (ceiling < 0) ceiling = 0;

  if (ceiling == 0) return Duration.zero;
  return Duration(milliseconds: rng.nextInt(ceiling + 1));
}

/// Posição da estação após o tempo fora dela. Null se passou do fim:
/// quem chama sorteia a próxima e entra em ponto aleatório.
Duration? advancedPosition({
  required Duration positionWhenLeft,
  required Duration elapsed,
  required Duration? duration,
}) {
  // Relógio do aparelho ajustado para trás gera elapsed
  // negativo: a estação não volta no tempo por isso.
  final safeElapsed = elapsed.isNegative ? Duration.zero : elapsed;
  final advanced = positionWhenLeft + safeElapsed;
  if (duration != null && advanced >= duration) return null;
  return advanced;
}

/// Fileira circular de estações: a última encosta na primeira.
/// A posição na tela é virtual (cresce sem fim nos dois sentidos);
/// o índice real é sempre `virtual % length`.

/// Página inicial longe das bordas: dá pra arrastar pra esquerda
/// a partir da primeira estação e cair na última.
int circularBasePage(int length) => length * 10000;

int circularRealIndex(int virtualPage, int length) => virtualPage % length;

/// Página virtual mais perto de [currentVirtual] que mostra a
/// estação [targetReal]: sincronizar não dá a volta longa.
int nearestCircularPage({
  required int currentVirtual,
  required int targetReal,
  required int length,
}) {
  var delta = (targetReal - currentVirtual % length) % length;
  if (delta > length / 2) delta -= length;
  return currentVirtual + delta;
}

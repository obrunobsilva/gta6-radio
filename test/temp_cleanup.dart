import 'dart:io';

/// Apaga a pasta temporária do teste tolerando o Windows.
///
/// Lá, arquivo recém-fechado (ou varrido pelo antivírus) pode
/// segurar o handle por instantes e o delete falha com
/// "arquivo já sendo usado por outro processo" (erro 32),
/// derrubando o tearDown mesmo com o teste verde. Tenta de
/// novo por ~1 s e, se ainda assim não der, deixa a pasta
/// para o sistema limpar: limpeza não é o que o teste testa.
Future<void> deleteTempDir(Directory dir) async {
  for (var attempt = 0; attempt < 10; attempt++) {
    try {
      if (await dir.exists()) await dir.delete(recursive: true);
      return;
    } on FileSystemException {
      await Future<void>.delayed(
        const Duration(milliseconds: 100),
      );
    }
  }
}

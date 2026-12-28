import 'dart:io';
import 'dart:typed_data';

/// Leitor de ZIP *sem compressão* (método "stored").
///
/// Por que próprio e não um pacote? O pacote de músicas tem ~4 GB.
/// Ler o ZIP inteiro pra memória ou descompactar tudo mataria a
/// multimídia. Aqui a gente lê só o índice (diretório central, no fim
/// do arquivo) e, na hora de tocar, copia os bytes daquela música
/// direto do ponto certo do arquivo — leitura instantânea, igual
/// arquivo solto, sem extrair o pacote inteiro.
///
/// Requisito: ZIP criado SEM compressão (ver README). Entradas
/// comprimidas (deflate) são recusadas com erro claro.
class ZipEntryInfo {
  const ZipEntryInfo({
    required this.name,
    required this.method,
    required this.compressedSize,
    required this.localHeaderOffset,
  });

  final String name;

  /// 0 = stored (sem compressão). 8 = deflate (não suportado aqui).
  final int method;
  final int compressedSize;
  final int localHeaderOffset;
}

class ZipStoredReader {
  ZipStoredReader(this.file);

  final File file;
  List<ZipEntryInfo>? _entries;

  static const _eocdSignature = 0x06054b50;
  static const _centralSignature = 0x02014b50;
  static const _localSignature = 0x04034b50;

  /// Lista as entradas do ZIP lendo só o diretório central.
  Future<List<ZipEntryInfo>> entries() async {
    if (_entries != null) return _entries!;
    final raf = await file.open();
    try {
      final length = await raf.length();
      // EOCD fica nos últimos 22..65557 bytes.
      final tailSize = length < 65557 ? length : 65557;
      await raf.setPosition(length - tailSize);
      final tail = await raf.read(tailSize);
      final tailData = ByteData.sublistView(tail);

      var eocdOffset = -1;
      for (var i = tail.length - 22; i >= 0; i--) {
        if (tailData.getUint32(i, Endian.little) == _eocdSignature) {
          eocdOffset = i;
          break;
        }
      }
      if (eocdOffset < 0) {
        throw const FormatException(
          'Arquivo ZIP inválido: índice (EOCD) não encontrado.',
        );
      }

      final totalEntries = tailData.getUint16(eocdOffset + 10, Endian.little);
      final centralSize = tailData.getUint32(eocdOffset + 12, Endian.little);
      final centralOffset = tailData.getUint32(eocdOffset + 16, Endian.little);
      if (totalEntries == 0xFFFF || centralOffset == 0xFFFFFFFF) {
        throw const FormatException(
          'ZIP64 ainda não suportado. Gere o pacote em ZIP comum '
          '(sem compressão) — ver README.',
        );
      }

      await raf.setPosition(centralOffset);
      final central = await raf.read(centralSize);
      final data = ByteData.sublistView(central);
      final result = <ZipEntryInfo>[];
      var pos = 0;
      while (pos + 46 <= central.length) {
        if (data.getUint32(pos, Endian.little) != _centralSignature) break;
        final method = data.getUint16(pos + 10, Endian.little);
        final compressedSize = data.getUint32(pos + 20, Endian.little);
        final nameLength = data.getUint16(pos + 28, Endian.little);
        final extraLength = data.getUint16(pos + 30, Endian.little);
        final commentLength = data.getUint16(pos + 32, Endian.little);
        final localOffset = data.getUint32(pos + 42, Endian.little);
        final nameBytes = central.sublist(pos + 46, pos + 46 + nameLength);
        final name = String.fromCharCodes(nameBytes);
        if (!name.endsWith('/')) {
          result.add(
            ZipEntryInfo(
              name: name,
              method: method,
              compressedSize: compressedSize,
              localHeaderOffset: localOffset,
            ),
          );
        }
        pos += 46 + nameLength + extraLength + commentLength;
      }
      _entries = result;
      return result;
    } finally {
      await raf.close();
    }
  }

  /// Copia os bytes de uma entrada stored para [destination],
  /// em blocos, sem carregar a música inteira na memória de uma vez
  /// além do bloco de leitura.
  Future<File> extractEntry(ZipEntryInfo entry, File destination) async {
    if (entry.method != 0) {
      throw FormatException(
        'A música "${entry.name}" está comprimida dentro do ZIP. '
        'O pacote precisa ser ZIP SEM compressão (stored) — ver README.',
      );
    }
    final raf = await file.open();
    try {
      await raf.setPosition(entry.localHeaderOffset);
      final header = await raf.read(30);
      final data = ByteData.sublistView(header);
      if (data.getUint32(0, Endian.little) != _localSignature) {
        throw const FormatException('ZIP corrompido: cabeçalho local inválido.');
      }
      final nameLength = data.getUint16(26, Endian.little);
      final extraLength = data.getUint16(28, Endian.little);
      final dataStart = entry.localHeaderOffset + 30 + nameLength + extraLength;

      await destination.parent.create(recursive: true);
      final sink = destination.openWrite();
      try {
        await raf.setPosition(dataStart);
        var remaining = entry.compressedSize;
        const block = 256 * 1024;
        while (remaining > 0) {
          final chunk = await raf.read(remaining < block ? remaining : block);
          if (chunk.isEmpty) break;
          sink.add(chunk);
          remaining -= chunk.length;
        }
      } finally {
        await sink.close();
      }
      return destination;
    } finally {
      await raf.close();
    }
  }
}

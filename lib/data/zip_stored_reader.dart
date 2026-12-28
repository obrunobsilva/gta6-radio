import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// Leitor de ZIP *sem compressão* (método "stored"), com suporte a ZIP64.
///
/// Por que próprio e não um pacote? O pacote de músicas tem ~4 GB.
/// Ler o ZIP inteiro pra memória ou descompactar tudo mataria a
/// multimídia. Aqui a gente lê só o índice (diretório central, no fim
/// do arquivo) e, na hora de tocar, copia os bytes daquela música
/// direto do ponto certo do arquivo — leitura instantânea, igual
/// arquivo solto, sem extrair o pacote inteiro.
///
/// ZIP64 é obrigatório aqui: ~792 músicas a 192 kbps passam de 4 GB,
/// e ZIP comum estoura em 4 GiB (tamanhos/offsets de 32 bits). Os
/// geradores (7-Zip, `zip -0`) criam ZIP64 automaticamente nesse caso.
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
  static const _zip64EocdSignature = 0x06064b50;
  static const _zip64LocatorSignature = 0x07064b50;
  static const _centralSignature = 0x02014b50;
  static const _localSignature = 0x04034b50;

  static FormatException _invalid(String detail) =>
      FormatException('Arquivo ZIP inválido: $detail');

  /// Lista as entradas do ZIP lendo só o diretório central.
  Future<List<ZipEntryInfo>> entries() async {
    if (_entries != null) return _entries!;
    final raf = await file.open();
    try {
      final length = await raf.length();
      if (length < 22) throw _invalid('arquivo pequeno demais.');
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
        throw _invalid('índice (EOCD) não encontrado.');
      }

      var totalEntries = tailData.getUint16(eocdOffset + 10, Endian.little);
      var centralSize = tailData.getUint32(eocdOffset + 12, Endian.little);
      var centralOffset = tailData.getUint32(eocdOffset + 16, Endian.little);

      final needsZip64 = totalEntries == 0xFFFF ||
          centralSize == 0xFFFFFFFF ||
          centralOffset == 0xFFFFFFFF;
      if (needsZip64) {
        // Localizador ZIP64: 20 bytes imediatamente antes do EOCD.
        final locatorOffset = eocdOffset - 20;
        if (locatorOffset < 0 ||
            tailData.getUint32(locatorOffset, Endian.little) !=
                _zip64LocatorSignature) {
          throw _invalid('ZIP64 sem localizador (arquivo corrompido?).');
        }
        final zip64Offset =
            tailData.getUint64(locatorOffset + 8, Endian.little);
        if (zip64Offset < 0 || zip64Offset + 56 > length) {
          throw _invalid('registro ZIP64 fora do arquivo.');
        }
        await raf.setPosition(zip64Offset);
        final record = await raf.read(56);
        final recordData = ByteData.sublistView(record);
        if (record.length < 56 ||
            recordData.getUint32(0, Endian.little) !=
                _zip64EocdSignature) {
          throw _invalid('registro ZIP64 inválido.');
        }
        totalEntries = recordData.getUint64(32, Endian.little);
        centralSize = recordData.getUint64(40, Endian.little);
        centralOffset = recordData.getUint64(48, Endian.little);
      }

      if (centralOffset < 0 ||
          centralSize < 0 ||
          centralOffset + centralSize > length) {
        throw _invalid('diretório central fora do arquivo.');
      }

      await raf.setPosition(centralOffset);
      final central = await raf.read(centralSize);
      if (central.length < centralSize) {
        throw _invalid('diretório central truncado.');
      }
      final data = ByteData.sublistView(central);
      final result = <ZipEntryInfo>[];
      var pos = 0;
      while (pos + 46 <= central.length && result.length < totalEntries) {
        if (data.getUint32(pos, Endian.little) != _centralSignature) break;
        final method = data.getUint16(pos + 10, Endian.little);
        var compressedSize = data.getUint32(pos + 20, Endian.little);
        var uncompressedSize = data.getUint32(pos + 24, Endian.little);
        final nameLength = data.getUint16(pos + 28, Endian.little);
        final extraLength = data.getUint16(pos + 30, Endian.little);
        final commentLength = data.getUint16(pos + 32, Endian.little);
        var localOffset = data.getUint32(pos + 42, Endian.little);
        final entryEnd = pos + 46 + nameLength + extraLength + commentLength;
        if (entryEnd > central.length) {
          throw _invalid('entrada do índice truncada.');
        }
        final nameBytes = central.sublist(pos + 46, pos + 46 + nameLength);
        final name = _decodeName(nameBytes);
        // Extra ZIP64 (id 0x0001): traz, nesta ordem, os campos que
        // estouraram 32 bits (tamanho original, comprimido, offset).
        if (uncompressedSize == 0xFFFFFFFF ||
            compressedSize == 0xFFFFFFFF ||
            localOffset == 0xFFFFFFFF) {
          final extraStart = pos + 46 + nameLength;
          var extraPos = extraStart;
          final extraEnd = extraStart + extraLength;
          while (extraPos + 4 <= extraEnd) {
            final id = data.getUint16(extraPos, Endian.little);
            final size = data.getUint16(extraPos + 2, Endian.little);
            var fieldPos = extraPos + 4;
            if (id == 0x0001) {
              if (uncompressedSize == 0xFFFFFFFF) {
                uncompressedSize = data.getUint64(fieldPos, Endian.little);
                fieldPos += 8;
              }
              if (compressedSize == 0xFFFFFFFF) {
                compressedSize = data.getUint64(fieldPos, Endian.little);
                fieldPos += 8;
              }
              if (localOffset == 0xFFFFFFFF) {
                localOffset = data.getUint64(fieldPos, Endian.little);
              }
            }
            extraPos += 4 + size;
          }
        }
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
        pos = entryEnd;
      }
      _entries = result;
      return result;
    } finally {
      await raf.close();
    }
  }

  /// Nome da entrada: geradores modernos gravam UTF-8 (acentos!);
  /// ZIPs antigos podem vir em Latin-1/CP437. Tenta UTF-8 e cai para
  /// Latin-1 sem quebrar — "Música.mp3" não pode virar lixo na tela.
  static String _decodeName(List<int> bytes) {
    try {
      return utf8.decode(bytes);
    } on FormatException {
      return latin1.decode(bytes);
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
      final length = await raf.length();
      if (entry.localHeaderOffset < 0 ||
          entry.localHeaderOffset + 30 > length) {
        throw _invalid('cabeçalho local fora do arquivo.');
      }
      await raf.setPosition(entry.localHeaderOffset);
      final header = await raf.read(30);
      if (header.length < 30) {
        throw _invalid('cabeçalho local truncado.');
      }
      final data = ByteData.sublistView(header);
      if (data.getUint32(0, Endian.little) != _localSignature) {
        throw _invalid('cabeçalho local inválido.');
      }
      final nameLength = data.getUint16(26, Endian.little);
      final extraLength = data.getUint16(28, Endian.little);
      final dataStart = entry.localHeaderOffset + 30 + nameLength + extraLength;
      if (dataStart + entry.compressedSize > length) {
        throw _invalid('música truncada dentro do ZIP.');
      }

      await destination.parent.create(recursive: true);
      final sink = destination.openWrite();
      try {
        await raf.setPosition(dataStart);
        var remaining = entry.compressedSize;
        const block = 256 * 1024;
        while (remaining > 0) {
          final chunk = await raf.read(remaining < block ? remaining : block);
          if (chunk.isEmpty) {
            throw _invalid('fim inesperado ao ler "${entry.name}".');
          }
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

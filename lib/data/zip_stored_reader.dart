import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package_source.dart';

/// Leitor de ZIP stored (sem compressão), com ZIP64.
///
/// Próprio porque o pacote tem ~4 GB: lê só o diretório central e copia
/// os bytes da música tocada direto do offset, sem extrair o pacote.
/// ZIP64 é obrigatório acima de 4 GiB. Entradas deflate são recusadas
/// com erro claro (pacote deve ser gerado sem compressão; ver README).
class ZipEntryInfo {
  const ZipEntryInfo({
    required this.name,
    required this.method,
    required this.compressedSize,
    required this.localHeaderOffset,
    required this.crc32,
  });

  final String name;

  final int method;
  final int compressedSize;
  final int localHeaderOffset;

  /// CRC32 do diretório central, conferido na extração.
  final int crc32;
}

class ZipStoredReader {
  ZipStoredReader(File file) : source = FilePackageSource(file);

  ZipStoredReader.fromSource(this.source);

  final PackageSource source;
  List<ZipEntryInfo>? _entries;

  static const _eocdSignature = 0x06054b50;
  static const _zip64EocdSignature = 0x06064b50;
  static const _zip64LocatorSignature = 0x07064b50;
  static const _centralSignature = 0x02014b50;
  static const _localSignature = 0x04034b50;

  /// Teto do diretório central: pacote de músicas tem centenas
  /// de entradas, não milhões. Acima disso é arquivo corrompido
  /// ou hostil tentando estourar a memória na leitura do índice.
  static const _maxCentralSize = 64 * 1024 * 1024;

  static FormatException _invalid(String detail) =>
      FormatException('Arquivo ZIP inválido: $detail');

  Future<void> close() async {
    _entries = null;
    await source.close();
  }

  Future<List<ZipEntryInfo>> entries() async {
    if (_entries != null) return _entries!;
    final length = await source.length();
    if (length < 22) throw _invalid('arquivo pequeno demais.');
    // EOCD fica nos últimos 22..65557 bytes.
    final tailSize = length < 65557 ? length : 65557;
    final tail = await source.readAt(length - tailSize, tailSize);
    if (tail.length < tailSize) throw _invalid('arquivo truncado.');
    final tailData = ByteData.sublistView(tail);

    // Assinatura só vale se o comentário declarado fechar
    // exatamente no fim do arquivo: assinatura dentro do
    // comentário (ou commentLength mentiroso) é ignorada e a
    // busca continua para trás.
    var eocdOffset = -1;
    for (var i = tail.length - 22; i >= 0; i--) {
      if (tailData.getUint32(i, Endian.little) != _eocdSignature) {
        continue;
      }
      final commentLength = tailData.getUint16(i + 20, Endian.little);
      if (i + 22 + commentLength == tail.length) {
        eocdOffset = i;
        break;
      }
    }
    if (eocdOffset < 0) {
      throw _invalid('índice (EOCD) não encontrado.');
    }
    final eocdAbsolute = length - tailSize + eocdOffset;

    var totalEntries = tailData.getUint16(eocdOffset + 10, Endian.little);
    var centralSize = tailData.getUint32(eocdOffset + 12, Endian.little);
    var centralOffset = tailData.getUint32(eocdOffset + 16, Endian.little);

    final needsZip64 = totalEntries == 0xFFFF ||
        centralSize == 0xFFFFFFFF ||
        centralOffset == 0xFFFFFFFF;
    if (!needsZip64) {
      // ZIP em vários discos não é suportado: recusar claro em
      // vez de listar só o pedaço deste disco.
      final disk = tailData.getUint16(eocdOffset + 4, Endian.little);
      final centralDisk =
          tailData.getUint16(eocdOffset + 6, Endian.little);
      final entriesHere =
          tailData.getUint16(eocdOffset + 8, Endian.little);
      if (disk != 0 || centralDisk != 0 || entriesHere != totalEntries) {
        throw _invalid('ZIP em vários discos não é suportado.');
      }
    }
    if (needsZip64) {
      // Localizador ZIP64: 20 bytes imediatamente antes do EOCD.
      final locatorOffset = eocdOffset - 20;
      if (locatorOffset < 0 ||
          tailData.getUint32(locatorOffset, Endian.little) !=
              _zip64LocatorSignature) {
        throw _invalid('ZIP64 sem localizador (arquivo corrompido?).');
      }
      final totalDisks =
          tailData.getUint32(locatorOffset + 16, Endian.little);
      if (totalDisks > 1) {
        throw _invalid('ZIP em vários discos não é suportado.');
      }
      final zip64Offset =
          tailData.getUint64(locatorOffset + 8, Endian.little);
      // Sem somar ao offset: soma com uint64 gigante estoura
      // para negativo e passaria no teste ingênuo.
      if (zip64Offset < 0 || zip64Offset > length - 56) {
        throw _invalid('registro ZIP64 fora do arquivo.');
      }
      final record = await source.readAt(zip64Offset, 56);
      final recordData = ByteData.sublistView(record);
      if (record.length < 56 ||
          recordData.getUint32(0, Endian.little) !=
              _zip64EocdSignature) {
        throw _invalid('registro ZIP64 inválido.');
      }
      // Tamanho do registro (sem assinatura+campo) tem que
      // caber antes do localizador.
      final recordSize = recordData.getUint64(4, Endian.little);
      final locatorAbsolute = eocdAbsolute - 20;
      if (recordSize < 44 ||
          recordSize > locatorAbsolute - zip64Offset - 12) {
        throw _invalid('registro ZIP64 com tamanho inválido.');
      }
      final disk = recordData.getUint32(16, Endian.little);
      final centralDisk = recordData.getUint32(20, Endian.little);
      final entriesHere = recordData.getUint64(24, Endian.little);
      totalEntries = recordData.getUint64(32, Endian.little);
      if (disk != 0 || centralDisk != 0 || entriesHere != totalEntries) {
        throw _invalid('ZIP em vários discos não é suportado.');
      }
      centralSize = recordData.getUint64(40, Endian.little);
      centralOffset = recordData.getUint64(48, Endian.little);
    }

    if (totalEntries < 0 || centralSize < 0 || centralOffset < 0) {
      throw _invalid('índice com valores fora do arquivo.');
    }
    if (centralSize > _maxCentralSize) {
      throw _invalid('diretório central grande demais.');
    }
    // Coerência: cada entrada central ocupa no mínimo 46
    // bytes; total maior que isso é índice mentiroso.
    if (totalEntries > centralSize ~/ 46) {
      throw _invalid('índice incoerente com o diretório central.');
    }
    if (centralOffset > length ||
        centralSize > length - centralOffset ||
        centralOffset + centralSize > eocdAbsolute) {
      throw _invalid('diretório central fora do arquivo.');
    }

    final central = await source.readAt(centralOffset, centralSize);
    if (central.length < centralSize) {
      throw _invalid('diretório central truncado.');
    }
    final data = ByteData.sublistView(central);
    final result = <ZipEntryInfo>[];
    var pos = 0;
    var parsed = 0;
    // Conta TODAS as entradas do índice (pastas incluídas):
    // parar no meio e devolver lista parcial fazia pacote
    // truncado parecer biblioteca menor, sem erro nenhum.
    while (parsed < totalEntries) {
      if (pos + 46 > central.length) {
        throw _invalid('diretório central truncado.');
      }
      if (data.getUint32(pos, Endian.little) != _centralSignature) {
        throw _invalid('assinatura inválida no diretório central.');
      }
      final method = data.getUint16(pos + 10, Endian.little);
      final crc32 = data.getUint32(pos + 16, Endian.little);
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
        var foundZip64 = false;
        while (extraPos < extraEnd) {
          if (extraPos + 4 > extraEnd) {
            throw _invalid('extra ZIP64 truncado.');
          }
          final id = data.getUint16(extraPos, Endian.little);
          final size = data.getUint16(extraPos + 2, Endian.little);
          final fieldStart = extraPos + 4;
          final fieldEnd = fieldStart + size;
          if (fieldEnd > extraEnd) {
            throw _invalid('extra ZIP64 truncado.');
          }
          if (id == 0x0001) {
            foundZip64 = true;
            var fieldPos = fieldStart;
            int readField() {
              if (fieldPos + 8 > fieldEnd) {
                throw _invalid('extra ZIP64 truncado.');
              }
              final value = data.getUint64(fieldPos, Endian.little);
              fieldPos += 8;
              return value;
            }

            if (uncompressedSize == 0xFFFFFFFF) {
              uncompressedSize = readField();
            }
            if (compressedSize == 0xFFFFFFFF) {
              compressedSize = readField();
            }
            if (localOffset == 0xFFFFFFFF) {
              localOffset = readField();
            }
          }
          extraPos = fieldEnd;
        }
        if (!foundZip64) {
          throw _invalid('entrada ZIP64 sem o extra correspondente.');
        }
      }
      if (compressedSize < 0 || uncompressedSize < 0 || localOffset < 0) {
        throw _invalid('entrada com tamanho/offset inválido.');
      }
      // Stored não comprime: tamanhos diferentes = índice podre.
      if (method == 0 && compressedSize != uncompressedSize) {
        throw _invalid('entrada stored com tamanhos diferentes.');
      }
      if (name.isNotEmpty && !name.endsWith('/')) {
        result.add(
          ZipEntryInfo(
            name: name,
            method: method,
            compressedSize: compressedSize,
            localHeaderOffset: localOffset,
            crc32: crc32,
          ),
        );
      }
      parsed++;
      pos = entryEnd;
    }
    if (parsed != totalEntries) {
      throw _invalid('diretório central incompleto.');
    }
    _entries = result;
    return result;
  }

  /// Nome da entrada: tenta UTF-8 e cai para Latin-1 (ZIPs antigos),
  /// para acentos não virarem lixo na tela.
  static String _decodeName(List<int> bytes) {
    try {
      return utf8.decode(bytes);
    } on FormatException {
      return latin1.decode(bytes);
    }
  }

  /// Copia a entrada para [destination] em blocos, conferindo
  /// o CRC32 do diretório central durante a cópia.
  Future<File> extractEntry(ZipEntryInfo entry, File destination) async {
    if (entry.method != 0) {
      throw FormatException(
        'A música "${entry.name}" está comprimida dentro do ZIP. '
        'O pacote precisa ser ZIP SEM compressão (stored) — ver README.',
      );
    }
    final length = await source.length();
    if (entry.localHeaderOffset < 0 ||
        entry.compressedSize < 0 ||
        entry.localHeaderOffset > length - 30) {
      throw _invalid('cabeçalho local fora do arquivo.');
    }
    final header = await source.readAt(entry.localHeaderOffset, 30);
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
    if (dataStart > length ||
        entry.compressedSize > length - dataStart) {
      throw _invalid('música truncada dentro do ZIP.');
    }

    IOSink? sink;
    try {
      await destination.parent.create(recursive: true);
      sink = destination.openWrite();
      final crc = _Crc32();
      var position = dataStart;
      var remaining = entry.compressedSize;
      var sinceFlush = 0;
      const block = 1024 * 1024;
      while (remaining > 0) {
        final chunk = await source.readAt(
          position,
          remaining < block ? remaining : block,
        );
        if (chunk.isEmpty) {
          throw _invalid('fim inesperado ao ler "${entry.name}".');
        }
        position += chunk.length;
        crc.add(chunk);
        sink.add(chunk);
        remaining -= chunk.length;
        sinceFlush += chunk.length;
        // Flush periódico = backpressure: sem ele o IOSink
        // acumula a música inteira na memória se a leitura
        // for mais rápida que a escrita.
        if (sinceFlush >= 8 * block) {
          await sink.flush();
          sinceFlush = 0;
        }
      }
      await sink.flush();
      await sink.close();
      sink = null;
      if (crc.value != entry.crc32) {
        throw _invalid(
          'CRC não confere em "${entry.name}" '
          '(arquivo corrompido).',
        );
      }
    } catch (error) {
      try {
        await sink?.close();
      } catch (_) {}
      // Extração pela metade/corrompida não fica para trás.
      try {
        if (await destination.exists()) await destination.delete();
      } catch (_) {}
      if (isNoSpaceLeft(error)) {
        throw const FormatException(noSpaceLeftMessage);
      }
      rethrow;
    }
    return destination;
  }
}

/// CRC32 (IEEE) em streaming, slicing-by-8: byte a byte em
/// Dart custaria caro numa importação de ~4 GB.
class _Crc32 {
  int _crc = 0xFFFFFFFF;

  static final List<Uint32List> _tables = _buildTables();

  static List<Uint32List> _buildTables() {
    final tables = <Uint32List>[Uint32List(256)];
    for (var n = 0; n < 256; n++) {
      var c = n;
      for (var k = 0; k < 8; k++) {
        c = (c & 1) != 0 ? 0xEDB88320 ^ (c >> 1) : c >> 1;
      }
      tables[0][n] = c;
    }
    for (var t = 1; t < 8; t++) {
      final table = Uint32List(256);
      final previous = tables[t - 1];
      for (var n = 0; n < 256; n++) {
        final c = previous[n];
        table[n] = (c >> 8) ^ tables[0][c & 0xFF];
      }
      tables.add(table);
    }
    return tables;
  }

  void add(Uint8List bytes) {
    final tables = _tables;
    final data = ByteData.sublistView(bytes);
    var crc = _crc;
    var i = 0;
    while (i + 8 <= bytes.length) {
      crc ^= data.getUint32(i, Endian.little);
      final next = data.getUint32(i + 4, Endian.little);
      crc = tables[7][crc & 0xFF] ^
          tables[6][(crc >> 8) & 0xFF] ^
          tables[5][(crc >> 16) & 0xFF] ^
          tables[4][(crc >> 24) & 0xFF] ^
          tables[3][next & 0xFF] ^
          tables[2][(next >> 8) & 0xFF] ^
          tables[1][(next >> 16) & 0xFF] ^
          tables[0][(next >> 24) & 0xFF];
      i += 8;
    }
    while (i < bytes.length) {
      crc = tables[0][(crc ^ bytes[i]) & 0xFF] ^ (crc >> 8);
      i++;
    }
    _crc = crc;
  }

  int get value => _crc ^ 0xFFFFFFFF;
}

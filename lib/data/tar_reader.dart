import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package_source.dart';

/// Leitor de TAR sem compressão (o `.tar` de data dos jogos).
///
/// Mesmo papel do leitor ZIP stored: lê só os cabeçalhos e copia a
/// música tocada direto do offset, sem extrair o pacote inteiro.
/// TAR já é sem compressão por natureza, então serve igual.
class TarEntryInfo {
  const TarEntryInfo({
    required this.name,
    required this.size,
    required this.dataOffset,
  });

  final String name;
  final int size;
  final int dataOffset;
}

class TarReader {
  TarReader(File file) : source = FilePackageSource(file);

  TarReader.fromSource(this.source);

  final PackageSource source;
  List<TarEntryInfo>? _entries;

  static const _block = 512;

  /// Teto de nome longo (GNU 'L') e cabeçalho pax ('x'): nome
  /// de música tem dezenas de bytes; acima disso é arquivo
  /// corrompido/hostil tentando estourar a memória.
  static const _maxLongNameSize = 1024 * 1024;

  static FormatException _invalid(String detail) =>
      FormatException('Arquivo TAR inválido: $detail');

  Future<void> close() async {
    _entries = null;
    await source.close();
  }

  /// É TAR de verdade? Cabeçalho ustar ou checksum válido no
  /// primeiro bloco. Serve para distinguir de ZIP renomeado.
  static Future<bool> looksLikeTar(File file) async {
    final source = FilePackageSource(file);
    try {
      return await looksLikeTarSource(source);
    } finally {
      await source.close();
    }
  }

  static Future<bool> looksLikeTarSource(PackageSource source) async {
    if (await source.length() < _block) return false;
    final header = await source.readAt(0, _block);
    if (header.length < _block) return false;
    final magic = _text(header, 257, 6);
    if (magic.startsWith('ustar')) return true;
    return _checksumOk(header);
  }

  /// Checksum do cabeçalho: soma dos 512 bytes com o campo do
  /// checksum como espaços. Aceita também a variante antiga
  /// com bytes sinalizados (Sun), para não recusar TAR válido.
  static bool _checksumOk(List<int> header) {
    final stored = _octal(header, 148, 8);
    if (stored == null) return false;
    var unsigned = 0;
    var signed = 0;
    for (var i = 0; i < _block; i++) {
      final byte = (i >= 148 && i < 156) ? 0x20 : header[i];
      unsigned += byte;
      signed += byte > 127 ? byte - 256 : byte;
    }
    return unsigned == stored || signed == stored;
  }

  Future<List<TarEntryInfo>> entries() async {
    if (_entries != null) return _entries!;
    final length = await source.length();
    final result = <TarEntryInfo>[];
    var offset = 0;
    String? longName;
    while (offset + _block <= length) {
      final header = await source.readAt(offset, _block);
      if (header.length < _block) {
        throw _invalid('cabeçalho truncado no bloco '
            '${offset ~/ _block}.');
      }
      if (header.every((byte) => byte == 0)) {
        // fim do TAR
        offset += _block;
        break;
      }
      // Todo cabeçalho confere o checksum, não só o primeiro:
      // bloco corrompido no meio vira erro, não música errada.
      if (!_checksumOk(header)) {
        throw _invalid('checksum inválido no bloco '
            '${offset ~/ _block} (arquivo corrompido).');
      }
      final size = _size(header);
      if (size == null || size < 0) {
        throw _invalid('tamanho ilegível no bloco ${offset ~/ _block}.');
      }
      final dataOffset = offset + _block;
      if (size > length - dataOffset) {
        throw _invalid('arquivo truncado.');
      }
      final type = header[156];
      if (type == 0x4C) {
        // 'L': nome longo GNU, vale para a próxima entrada.
        longName = await _readText(dataOffset, size);
      } else if (type == 0x78) {
        // 'x': cabeçalho pax, pode trazer path= com nome longo.
        final pax = await _readText(dataOffset, size);
        longName = _paxPath(pax) ?? longName;
      } else if (type == 0 || type == 0x30) {
        // Arquivo comum ('\0' antigo ou '0').
        final name = longName ?? _fullName(header);
        if (name.isNotEmpty && !name.endsWith('/')) {
          result.add(
            TarEntryInfo(name: name, size: size, dataOffset: dataOffset),
          );
        }
        longName = null;
      } else {
        longName = null;
      }
      offset = dataOffset + ((size + _block - 1) ~/ _block) * _block;
    }
    // Padding do último arquivo cortado também é truncamento.
    if (offset > length) throw _invalid('arquivo truncado.');
    // Resíduo depois do fim: blocos zero de padding são
    // normais, mas byte diferente de zero é resto de arquivo
    // truncado/concatenado — pacote parcial não passa calado.
    // Sem blocos de fim, resíduo menor que um bloco idem.
    if (offset < length) {
      await _checkZeroResidue(offset, length);
    }
    if (result.isEmpty) throw _invalid('nenhum arquivo dentro.');
    _entries = result;
    return result;
  }

  /// Confere em blocos que tudo de [start] até [length] é
  /// zero (padding final do TAR).
  Future<void> _checkZeroResidue(int start, int length) async {
    var position = start;
    const chunkSize = 256 * 1024;
    while (position < length) {
      final remaining = length - position;
      final chunk = await source.readAt(
        position,
        remaining < chunkSize ? remaining : chunkSize,
      );
      if (chunk.isEmpty) {
        throw _invalid('arquivo truncado.');
      }
      if (chunk.any((byte) => byte != 0)) {
        throw _invalid(
          'resíduo inesperado no fim do arquivo '
          '(truncado ou corrompido).',
        );
      }
      position += chunk.length;
    }
  }

  Future<String> _readText(int offset, int size) async {
    if (size > _maxLongNameSize) {
      throw _invalid('nome longo/cabeçalho pax grande demais.');
    }
    final bytes = await source.readAt(offset, size);
    if (bytes.length < size) {
      throw _invalid('arquivo truncado.');
    }
    return utf8.decode(bytes, allowMalformed: true).replaceAll('\x00', '');
  }

  static String? _paxPath(String pax) {
    // Registros "NN chave=valor\n"; só interessa path=.
    for (final match in RegExp(r'path=([^\n]+)').allMatches(pax)) {
      return match.group(1)?.trim();
    }
    return null;
  }

  static String _fullName(List<int> header) {
    final name = _text(header, 0, 100);
    final prefix = _text(header, 345, 155);
    return prefix.isEmpty ? name : '$prefix/$name';
  }

  static String _text(List<int> bytes, int start, int length) {
    final slice = bytes.sublist(start, start + length);
    final end = slice.indexOf(0);
    final clean = end < 0 ? slice : slice.sublist(0, end);
    return utf8.decode(clean, allowMalformed: true).trim();
  }

  static int? _octal(List<int> bytes, int start, int length) {
    final text = _text(bytes, start, length);
    if (text.isEmpty) return null;
    return int.tryParse(text, radix: 8);
  }

  /// Tamanho: octal, ou base-256 (GNU) para arquivos gigantes.
  static int? _size(List<int> header) {
    if (header[124] & 0x80 != 0) {
      var value = header[124] & 0x7F;
      for (var i = 125; i < 136; i++) {
        // Sem teto, o deslocamento estoura o int de 64 bits e
        // um tamanho gigante vira negativo/pequeno.
        if (value > (1 << 54)) return null;
        value = (value << 8) | header[i];
      }
      return value;
    }
    return _octal(header, 124, 12) ?? 0;
  }

  /// Copia a entrada para [destination] em blocos.
  Future<File> extractEntry(TarEntryInfo entry, File destination) async {
    final length = await source.length();
    if (entry.dataOffset < 0 ||
        entry.size < 0 ||
        entry.dataOffset > length ||
        entry.size > length - entry.dataOffset) {
      throw _invalid('música truncada dentro do TAR.');
    }
    IOSink? sink;
    try {
      await destination.parent.create(recursive: true);
      sink = destination.openWrite();
      var position = entry.dataOffset;
      var remaining = entry.size;
      var sinceFlush = 0;
      const block = 1024 * 1024;
      while (remaining > 0) {
        final Uint8List chunk = await source.readAt(
          position,
          remaining < block ? remaining : block,
        );
        if (chunk.isEmpty) throw _invalid('leitura interrompida.');
        position += chunk.length;
        sink.add(chunk);
        remaining -= chunk.length;
        sinceFlush += chunk.length;
        // Flush periódico = backpressure, igual ao ZIP: o
        // IOSink não acumula a música inteira na memória.
        if (sinceFlush >= 8 * block) {
          await sink.flush();
          sinceFlush = 0;
        }
      }
      await sink.flush();
      await sink.close();
      sink = null;
    } catch (error) {
      try {
        await sink?.close();
      } catch (_) {}
      // Extração pela metade não fica para trás.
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

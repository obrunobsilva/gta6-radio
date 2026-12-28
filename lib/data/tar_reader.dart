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

  static FormatException _invalid(String detail) =>
      FormatException('Arquivo TAR inválido: $detail');

  /// É TAR de verdade? Cabeçalho ustar ou checksum válido no
  /// primeiro bloco. Serve para distinguir de ZIP renomeado.
  static Future<bool> looksLikeTar(File file) =>
      looksLikeTarSource(FilePackageSource(file));

  static Future<bool> looksLikeTarSource(PackageSource source) async {
    if (await source.length() < _block) return false;
    final header = await source.readAt(0, _block);
    if (header.length < _block) return false;
    final magic = _text(header, 257, 6);
    if (magic.startsWith('ustar')) return true;
    return _checksumOk(header);
  }

  static bool _checksumOk(List<int> header) {
    final stored = _octal(header, 148, 8);
    if (stored == null) return false;
    var sum = 0;
    for (var i = 0; i < _block; i++) {
      sum += (i >= 148 && i < 156) ? 0x20 : header[i];
    }
    return sum == stored;
  }

  Future<List<TarEntryInfo>> entries() async {
    if (_entries != null) return _entries!;
    final length = await source.length();
    final result = <TarEntryInfo>[];
    var offset = 0;
    String? longName;
    while (offset + _block <= length) {
      final header = await source.readAt(offset, _block);
      if (header.length < _block) break;
      if (header.every((byte) => byte == 0)) break; // fim do TAR
      final size = _size(header);
      if (size == null || size < 0) {
        throw _invalid('tamanho ilegível no bloco ${offset ~/ _block}.');
      }
      final dataOffset = offset + _block;
      if (dataOffset + size > length) {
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
    if (result.isEmpty) throw _invalid('nenhum arquivo dentro.');
    _entries = result;
    return result;
  }

  Future<String> _readText(int offset, int size) async {
    final bytes = await source.readAt(offset, size);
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
        value = (value << 8) | header[i];
      }
      return value;
    }
    return _octal(header, 124, 12) ?? 0;
  }

  /// Copia a entrada para [destination] em blocos.
  Future<File> extractEntry(TarEntryInfo entry, File destination) async {
    final length = await source.length();
    if (entry.dataOffset + entry.size > length) {
      throw _invalid('música truncada dentro do TAR.');
    }
    await destination.parent.create(recursive: true);
    final sink = destination.openWrite();
    try {
      var position = entry.dataOffset;
      var remaining = entry.size;
      const block = 1024 * 1024;
      while (remaining > 0) {
        final Uint8List chunk = await source.readAt(
          position,
          remaining < block ? remaining : block,
        );
        position += chunk.length;
        if (chunk.isEmpty) throw _invalid('leitura interrompida.');
        sink.add(chunk);
        remaining -= chunk.length;
      }
      await sink.flush();
    } finally {
      await sink.close();
    }
    return destination;
  }
}

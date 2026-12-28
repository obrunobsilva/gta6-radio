import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

/// Fonte de leitura aleatória do arquivo de data.
///
/// O pacote tem ~5 GB: nada aqui copia o arquivo inteiro. A
/// importação lê só os cabeçalhos e depois cada música direto do
/// offset dela, igual a um arquivo local.
abstract interface class PackageSource {
  String get displayName;

  Future<int> length();

  /// Lê até [count] bytes a partir de [offset]; volta menos no
  /// fim do arquivo.
  Future<Uint8List> readAt(int offset, int count);

  Future<void> close();
}

/// Arquivo comum do aparelho (navegador interno de pastas).
class FilePackageSource implements PackageSource {
  FilePackageSource(this.file);

  final File file;
  RandomAccessFile? _handle;

  @override
  String get displayName => p.basename(file.path);

  Future<RandomAccessFile> _open() async => _handle ??= await file.open();

  @override
  Future<int> length() async => (await _open()).length();

  @override
  Future<Uint8List> readAt(int offset, int count) async {
    final handle = await _open();
    await handle.setPosition(offset);
    final builder = BytesBuilder(copy: false);
    var remaining = count;
    while (remaining > 0) {
      final chunk = await handle.read(remaining);
      if (chunk.isEmpty) break;
      builder.add(chunk);
      remaining -= chunk.length;
    }
    return builder.takeBytes();
  }

  @override
  Future<void> close() async {
    try {
      await _handle?.close();
    } catch (_) {}
    _handle = null;
  }
}

/// Documento escolhido no seletor do sistema (SAF).
///
/// É o caminho que funciona em multimídia fechada: o Android
/// entrega a leitura pela escolha do usuário, sem permissão de
/// armazenamento e sem o app enxergar caminho nenhum. A leitura
/// vai por offset no descritor do documento — sem copiar os
/// ~5 GB para o cache, que era onde o seletor antigo quebrava.
class DocumentPackageSource implements PackageSource {
  DocumentPackageSource({
    required this.uri,
    required this.displayName,
    required this.size,
  });

  static const _channel = MethodChannel('gta6_radio/document');

  final String uri;

  @override
  final String displayName;

  /// Tamanho informado pelo provedor; -1 se ele não souber.
  final int size;

  @override
  Future<int> length() async {
    if (size >= 0) return size;
    final value = await _channel.invokeMethod<int>('length', {'uri': uri});
    return value ?? -1;
  }

  @override
  Future<Uint8List> readAt(int offset, int count) async {
    final bytes = await _channel.invokeMethod<Uint8List>('readAt', {
      'uri': uri,
      'offset': offset,
      'length': count,
    });
    return bytes ?? Uint8List(0);
  }

  @override
  Future<void> close() async {
    try {
      await _channel.invokeMethod<void>('close', {'uri': uri});
    } catch (_) {}
  }
}

/// Abre o seletor de arquivos do sistema em qualquer pasta
/// (memória interna, pendrive, cartão). Volta null se o usuário
/// cancelar; lança [PlatformException] se o aparelho não tiver
/// seletor — aí quem chama cai para o navegador interno.
Future<DocumentPackageSource?> pickPackageDocument() async {
  final result = await DocumentPackageSource._channel
      .invokeMapMethod<String, Object?>('pick');
  if (result == null) return null;
  final uri = result['uri'] as String?;
  if (uri == null || uri.isEmpty) return null;
  return DocumentPackageSource(
    uri: uri,
    displayName: (result['name'] as String?) ?? 'gta6-radio-data.tar',
    size: (result['size'] as num?)?.toInt() ?? -1,
  );
}

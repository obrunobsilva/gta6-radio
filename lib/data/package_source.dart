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

/// ENOSPC (errno 28): armazenamento cheio no meio da escrita.
bool isNoSpaceLeft(Object error) =>
    error is FileSystemException && error.osError?.errorCode == 28;

/// Mensagem exibível para disco cheio, sem errno cru na tela.
const String noSpaceLeftMessage =
    'Espaço insuficiente no aparelho para extrair as músicas. '
    'Libere espaço e tente de novo.';

/// Fila de operações sobre um handle compartilhado.
///
/// `setPosition` + `read` não são atômicos: duas leituras
/// concorrentes no mesmo handle se intercalam e uma lê do
/// offset da outra. Serializar aqui torna [PackageSource.readAt]
/// seguro para chamadores concorrentes (extração + pré-carga).
mixin _SerializedHandle {
  Future<void> _queue = Future<void>.value();

  Future<T> serialized<T>(Future<T> Function() operation) {
    final result = _queue.then((_) => operation());
    // A fila segue mesmo se uma operação falhar; o erro vai
    // só para quem chamou aquela operação.
    _queue = result.then<void>((_) {}, onError: (_) {});
    return result;
  }
}

/// Arquivo comum do aparelho (navegador interno de pastas).
class FilePackageSource with _SerializedHandle implements PackageSource {
  FilePackageSource(this.file);

  final File file;
  RandomAccessFile? _handle;
  Future<RandomAccessFile>? _opening;

  @override
  String get displayName => p.basename(file.path);

  /// Abre uma vez só, mesmo com chamadas concorrentes: sem
  /// guardar o future, dois `_open` simultâneos abriam dois
  /// handles e um vazava sem fechar.
  Future<RandomAccessFile> _open() {
    final handle = _handle;
    if (handle != null) return Future<RandomAccessFile>.value(handle);
    return _opening ??= () async {
      try {
        final opened = await file.open();
        _handle = opened;
        return opened;
      } catch (_) {
        _opening = null; // próxima chamada tenta de novo
        rethrow;
      }
    }();
  }

  @override
  Future<int> length() =>
      serialized(() async => (await _open()).length());

  @override
  Future<Uint8List> readAt(int offset, int count) {
    return serialized(() async {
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
    });
  }

  @override
  Future<void> close() {
    // Na fila: espera leituras em curso terminarem em vez de
    // fechar o handle embaixo delas.
    return serialized(() async {
      try {
        await _handle?.close();
      } catch (_) {}
      _handle = null;
      _opening = null;
    });
  }
}

/// Documento escolhido no seletor do sistema (SAF).
///
/// É o caminho que funciona em multimídia fechada: o Android
/// entrega a leitura pela escolha do usuário, sem permissão de
/// armazenamento e sem o app enxergar caminho nenhum. A leitura
/// vai por offset no descritor do documento — sem copiar os
/// ~5 GB para o cache, que era onde o seletor antigo quebrava.
class DocumentPackageSource
    with _SerializedHandle
    implements PackageSource {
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
  Future<Uint8List> readAt(int offset, int count) {
    // O descritor nativo também é compartilhado por uri:
    // leituras concorrentes serializam igual ao arquivo.
    return serialized(() async {
      final bytes = await _channel.invokeMethod<Uint8List>('readAt', {
        'uri': uri,
        'offset': offset,
        'length': count,
      });
      return bytes ?? Uint8List(0);
    });
  }

  @override
  Future<void> close() {
    return serialized(() async {
      try {
        await _channel.invokeMethod<void>('close', {'uri': uri});
      } catch (_) {}
    });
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

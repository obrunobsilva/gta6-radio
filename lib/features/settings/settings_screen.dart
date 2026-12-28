import 'dart:io';

import 'package:file_picker/file_picker.dart';
// material.dart (não material_ui) p/ compatibilidade com Flutter >= 3.27.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../data/package_importer.dart';
import '../../data/stations_catalog.dart';
import '../../domain/models/app_settings.dart';
import '../../domain/models/station.dart';
import '../../services/radio_controller.dart';

/// Paleta neutra das Configurações: escuro profissional, sem o
/// rosa/azul da tela da rádio. Fonte condensada, a mesma dos
/// nomes de estação/música.
abstract final class _Neutral {
  static const background = Color(0xFF121214);
  static const card = Color(0xFF1C1C1F);
  static const border = Color(0xFF2E2E33);
  static const text = Color(0xFFF2F2F2);
  static const muted = Color(0xFFA8A8AD);
  static const faint = Color(0xFF7C7C82);
  static const error = Color(0xFFEF9A9A);
  static const font = 'sans-serif-condensed';
}

ThemeData _neutralTheme(BuildContext context) {
  final base = Theme.of(context);
  return base.copyWith(
    scaffoldBackgroundColor: _Neutral.background,
    colorScheme: base.colorScheme.copyWith(
      primary: _Neutral.text,
      onPrimary: _Neutral.background,
      secondary: _Neutral.muted,
      surface: _Neutral.card,
      onSurface: _Neutral.text,
    ),
    textTheme: base.textTheme.apply(
      fontFamily: _Neutral.font,
      bodyColor: _Neutral.text,
      displayColor: _Neutral.text,
    ),
    iconTheme: const IconThemeData(color: _Neutral.text),
    sliderTheme: const SliderThemeData(
      activeTrackColor: _Neutral.text,
      inactiveTrackColor: _Neutral.border,
      thumbColor: _Neutral.text,
      overlayColor: Color(0x22FFFFFF),
      valueIndicatorColor: _Neutral.card,
      valueIndicatorTextStyle: TextStyle(
        fontFamily: _Neutral.font,
        color: _Neutral.text,
      ),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? _Neutral.background
            : _Neutral.muted,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? _Neutral.text
            : _Neutral.border,
      ),
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
    ),
    chipTheme: base.chipTheme.copyWith(
      backgroundColor: _Neutral.card,
      selectedColor: _Neutral.text,
      side: const BorderSide(color: _Neutral.border),
      labelStyle: const TextStyle(
        fontFamily: _Neutral.font,
        fontSize: 16,
        color: _Neutral.text,
      ),
      secondaryLabelStyle: const TextStyle(
        fontFamily: _Neutral.font,
        fontSize: 16,
        fontWeight: FontWeight.w700,
        color: _Neutral.background,
      ),
      showCheckmark: false,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: _Neutral.text,
        foregroundColor: _Neutral.background,
        textStyle: const TextStyle(
          fontFamily: _Neutral.font,
          fontSize: 17,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.4,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: _Neutral.text,
        side: const BorderSide(color: _Neutral.border),
        textStyle: const TextStyle(
          fontFamily: _Neutral.font,
          fontSize: 17,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.4,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
        ),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: _Neutral.text,
        textStyle: const TextStyle(
          fontFamily: _Neutral.font,
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
    dialogTheme: const DialogThemeData(
      backgroundColor: _Neutral.card,
      titleTextStyle: TextStyle(
        fontFamily: _Neutral.font,
        fontSize: 22,
        fontWeight: FontWeight.w700,
        color: _Neutral.text,
      ),
      contentTextStyle: TextStyle(
        fontFamily: _Neutral.font,
        fontSize: 17,
        color: _Neutral.muted,
      ),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: _Neutral.text,
      linearTrackColor: _Neutral.border,
    ),
    dividerTheme: const DividerThemeData(color: _Neutral.border),
  );
}

/// Configurações, responsivas (lista no celular; largura máxima e
/// estações em duas colunas na tela larga). Aleatório e começar no
/// meio da música não são configuração: são a identidade do app.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, required this.controller});

  final RadioController controller;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final PackageImporter _importer = PackageImporter();

  int? _internalSize;
  bool _importing = false;
  double _importProgress = 0;
  bool _cancelImport = false;
  String? _importMessage;
  bool _importFailed = false;

  RadioController get controller => widget.controller;
  AppSettings get settings => controller.settings;

  @override
  void initState() {
    super.initState();
    _refreshInternal(cleanStale: true);
  }

  Future<void> _refreshInternal({bool cleanStale = false}) async {
    if (cleanStale) await _importer.cleanStaleTemp();
    final size = await _importer.internalSize();
    if (mounted) setState(() => _internalSize = size);
  }

  Future<void> _requestFilePermissions() async {
    // Multimídia costuma rodar Android antigo: storage cobre até
    // o Android 12, manageExternalStorage é o acesso amplo do
    // Android 11+ e audio é o Android 13+. Cada pedido isolado:
    // um que o aparelho não conhece não cancela os outros.
    for (final permission in [
      Permission.storage,
      Permission.manageExternalStorage,
      Permission.audio,
    ]) {
      try {
        await permission.request();
      } catch (_) {}
    }
  }

  /// Existir e ter tamanho não basta: sem permissão de
  /// armazenamento, o Android deixa ver o arquivo na pasta
  /// Downloads mas nega a abertura (errno 13). Só aceita o
  /// arquivo se der pra ler de verdade.
  Future<bool> _isReadable(File file) async {
    RandomAccessFile? handle;
    try {
      handle = await file.open();
      await handle.readByte();
      return true;
    } catch (_) {
      return false;
    } finally {
      try {
        await handle?.close();
      } catch (_) {}
    }
  }

  void _showImportMessage(String message, {bool failed = false}) {
    if (!mounted) return;
    setState(() {
      _importMessage = message;
      _importFailed = failed;
    });
    // SnackBar também: a mensagem no cartão pode ficar fora da
    // área visível se a lista estiver rolada.
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          message,
          style: const TextStyle(fontFamily: _Neutral.font, fontSize: 16),
        ),
        backgroundColor: _Neutral.card,
        duration: const Duration(seconds: 6),
      ),
    );
  }

  /// Reserva quando o seletor não entrega caminho utilizável: no
  /// Android ele copia o arquivo escolhido para o cache do app, e
  /// com um .tar de ~4 GB essa cópia pode falhar ou voltar vazia.
  /// Com acesso amplo ao armazenamento, o arquivo na pasta
  /// Downloads é lido direto, sem cópia.
  Future<File?> _dataFileInDownloads() async {
    const candidates = [
      '/storage/emulated/0/Download/gta6-radio-data.tar',
      '/storage/emulated/0/Downloads/gta6-radio-data.tar',
      '/sdcard/Download/gta6-radio-data.tar',
    ];
    for (final candidate in candidates) {
      final file = File(candidate);
      try {
        if (await file.exists() &&
            await file.length() > 0 &&
            await _isReadable(file)) {
          return file;
        }
      } catch (_) {}
    }
    // Arquivo existe mas sem permissão de leitura: volta null e
    // o fluxo cai pro seletor de arquivos do sistema, que entrega
    // o acesso pela escolha do usuário.
    return null;
  }

  String _friendlyImportError(Object error) {
    final text = error.toString();
    final denied = text.contains('Permission denied') ||
        text.contains('errno = 13') ||
        (error is FileSystemException && error.osError?.errorCode == 13);
    if (denied) {
      return 'Sem permissão para ler o arquivo de músicas. '
          'Permita o acesso ao armazenamento nas configurações '
          'do aparelho e toque em Carregar músicas de novo.';
    }
    if (error is FileSystemException) {
      return 'Não consegui ler o arquivo de músicas. Confira se '
          'o gta6-radio-data.tar está no aparelho e tente de novo.';
    }
    return text.replaceFirst('FormatException: ', '');
  }

  Future<void> _importPackage() async {
    if (_importing) return;
    try {
      await _requestFilePermissions();
      // Cópia antiga do seletor no cache pode ocupar o tamanho do
      // .tar inteiro; limpa antes pra não lotar o aparelho.
      try {
        await FilePicker.platform.clearTemporaryFiles();
      } catch (_) {}
      // Arquivo já em Downloads é lido direto, sem o seletor copiar
      // ~5 GB para o cache (tar + cópia lotava o emulador).
      File? source = await _dataFileInDownloads();
      if (source == null) {
        try {
          final result = await FilePicker.platform.pickFiles(
            dialogTitle: 'Arquivo de data (gta6-radio-data.tar)',
            type: FileType.custom,
            allowedExtensions: ['tar', 'zip'],
            allowMultiple: false,
            withData: false,
          );
          // Cancelar a seleção volta sem aviso, como esperado.
          if (result == null) return;
          final picked =
              result.files.isEmpty ? null : result.files.first;
          final path = picked?.path;
          if (path != null && path.isNotEmpty) {
            final file = File(path);
            if (await file.exists() && await _isReadable(file)) {
              source = file;
            }
          }
          // Selecionou, mas o seletor não entregou caminho válido
          // (cópia para o cache falhou): tenta o arquivo direto da
          // pasta Downloads antes de desistir.
          source ??= await _dataFileInDownloads();
          if (source == null) {
            _showImportMessage(
              'Não consegui ler o arquivo selecionado. Permita o '
              'acesso ao armazenamento nas configurações do '
              'aparelho, ou copie o gta6-radio-data.tar para a '
              'pasta Downloads e tente de novo.',
              failed: true,
            );
            return;
          }
        } catch (_) {
          // O seletor em si falhou (ex.: sem espaço para copiar o
          // .tar para o cache): mesma reserva da pasta Downloads.
          source = await _dataFileInDownloads();
          if (source == null) {
            _showImportMessage(
              'Não consegui abrir o seletor de arquivos. Copie o '
              'gta6-radio-data.tar para a pasta Downloads do aparelho '
              'e tente de novo.',
              failed: true,
            );
            return;
          }
        }
      }
      final sourceFile = source;
      if (!mounted) return;
      final size = await sourceFile.length();
      if (!mounted) return;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => Theme(
          data: _neutralTheme(context),
          child: AlertDialog(
            title: const Text('Carregar músicas'),
            content: Text(
              'As músicas (${formatBytes(size)}) serão extraídas para '
              'dentro do aplicativo. Depois disso o arquivo .tar pode '
              'ser apagado sem a rádio parar. A extração pode demorar '
              'um pouco.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text('Cancelar'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(context).pop(true),
                child: const Text('Carregar'),
              ),
            ],
          ),
        ),
      );
      if (!mounted) return;
      if (confirmed != true) {
        _showImportMessage('Importação cancelada.');
        return;
      }

      setState(() {
        _importing = true;
        _importProgress = 0;
        _cancelImport = false;
        _importMessage = null;
        _importFailed = false;
      });
      final internal = await _importer.importPackage(
        sourceFile,
        stationIds: kStations.map((station) => station.id).toSet(),
        onProgress: (progress) {
          if (mounted) setState(() => _importProgress = progress);
        },
        isCancelled: () => _cancelImport,
      );
      await controller.updateSettings(
        settings.copyWith(
          sourceType: MusicSourceType.internal,
          sourcePath: internal.path,
        ),
        rescanLibrary: true,
      );
    } catch (e) {
      // Nenhum caminho termina em silêncio: qualquer falha vira
      // mensagem visível na tela, em português e sem erro cru.
      _showImportMessage(_friendlyImportError(e), failed: true);
    } finally {
      if (mounted && _importing) setState(() => _importing = false);
      await _refreshInternal();
    }
  }

  Future<void> _useInternalPackage() async {
    final internal = await _importer.internalDir();
    await controller.updateSettings(
      settings.copyWith(
        sourceType: MusicSourceType.internal,
        sourcePath: internal.path,
      ),
      rescanLibrary: true,
    );
    if (mounted) setState(() {});
  }

  Future<void> _removeInternalPackage() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => Theme(
        data: _neutralTheme(context),
        child: AlertDialog(
          title: const Text('Remover músicas do app'),
          content: const Text(
            'As músicas guardadas dentro do app serão apagadas. '
            'Para ouvir de novo, carregue o arquivo de data outra vez.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Remover'),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true || !mounted) return;
    await _importer.removeInternal();
    if (settings.sourceType == MusicSourceType.internal) {
      await controller.updateSettings(
        settings.copyWith(
          sourceType: MusicSourceType.zipFile,
          sourcePath: '',
        ),
        rescanLibrary: true,
      );
    }
    if (mounted) {
      setState(() {
        _importMessage = 'Músicas removidas do app.';
        _importFailed = false;
      });
    }
    await _refreshInternal();
  }

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: _neutralTheme(context),
      child: Scaffold(
        backgroundColor: _Neutral.background,
        body: SafeArea(
          child: AnimatedBuilder(
            animation: controller,
            builder: (context, _) {
              final width = MediaQuery.sizeOf(context).width;
              final horizontalPadding = width < 600 ? 16.0 : 24.0;
              return Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 880),
                  child: ListView(
                    padding: EdgeInsets.fromLTRB(
                      horizontalPadding,
                      14,
                      horizontalPadding,
                      32,
                    ),
                    children: [
                      _title(context),
                      _section('Som'),
                      _tuningNoiseCard(),
                      _section('Estações na fileira'),
                      _stationsCard(),
                      _section('Equalizador'),
                      _equalizerCard(),
                      // Carregar músicas por último: só se entra
                      // aqui uma vez, na instalação do pacote.
                      _section('Músicas'),
                      _sourceCard(),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _title(BuildContext context) {
    return Row(
      children: [
        IconButton(
          iconSize: 36,
          tooltip: 'Voltar para a rádio',
          icon: const Icon(Icons.arrow_back, color: _Neutral.text),
          onPressed: () => Navigator.of(context).pop(),
        ),
        const SizedBox(width: 8),
        const Expanded(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              'CONFIGURAÇÕES',
              maxLines: 1,
              style: TextStyle(
                fontFamily: _Neutral.font,
                fontSize: 30,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.6,
                color: _Neutral.text,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _section(String text) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 26, 4, 10),
      child: Text(
        text.toUpperCase(),
        style: const TextStyle(
          fontFamily: _Neutral.font,
          fontSize: 19,
          fontWeight: FontWeight.w700,
          letterSpacing: 1.8,
          color: _Neutral.text,
        ),
      ),
    );
  }

  Widget _card(List<Widget> children) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: _Neutral.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _Neutral.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: children,
      ),
    );
  }

  Widget _sourceCard() {
    final internalInUse = settings.sourceType == MusicSourceType.internal;
    return _card([
      _internalPackageSection(internalInUse),
      if (_importMessage != null) ...[
        const SizedBox(height: 12),
        Text(
          _importMessage!,
          style: TextStyle(
            fontFamily: _Neutral.font,
            fontSize: 15,
            color: _importFailed ? _Neutral.error : _Neutral.text,
          ),
        ),
      ],
      if (controller.errorMessage != null && !_importing) ...[
        const SizedBox(height: 12),
        Text(
          controller.errorMessage!,
          style: const TextStyle(
            fontFamily: _Neutral.font,
            fontSize: 15,
            color: _Neutral.error,
          ),
        ),
      ],
    ]);
  }

  /// Pacote guardado dentro do app: importar, tamanho, substituir
  /// e remover. É o caminho recomendado — o arquivo solto no
  /// aparelho pode ser apagado depois da importação.
  Widget _internalPackageSection(bool internalInUse) {
    if (_importing) {
      final percent = (_importProgress * 100).round();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Carregando músicas… $percent%',
            style: const TextStyle(
              fontFamily: _Neutral.font,
              fontSize: 19,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 12),
          LinearProgressIndicator(
            value: _importProgress,
            minHeight: 10,
            borderRadius: BorderRadius.circular(6),
            color: _Neutral.muted,
            backgroundColor: _Neutral.border,
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () => setState(() => _cancelImport = true),
              child: const Text('Cancelar'),
            ),
          ),
        ],
      );
    }
    final size = _internalSize;
    if (size == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FilledButton.icon(
            onPressed: _importPackage,
            icon: const Icon(Icons.download),
            label: const Text('Carregar músicas'),
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
              textStyle: const TextStyle(
                fontFamily: _Neutral.font,
                fontSize: 17,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(height: 10),
          const Text(
            'Escolha o gta6-radio-data.tar: as músicas são '
            'extraídas para dentro do aplicativo. Depois pode '
            'apagar o arquivo .tar sem a rádio parar.',
            style: TextStyle(
              fontFamily: _Neutral.font,
              fontSize: 16,
              color: _Neutral.muted,
            ),
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(
              internalInUse ? Icons.check_circle : Icons.inventory_2,
              color: _Neutral.muted,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Músicas dentro do app: ${formatBytes(size)}'
                '${internalInUse ? ' • em uso' : ' • guardadas'}',
                style: const TextStyle(
                  fontFamily: _Neutral.font,
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        const Text(
          'Guardadas dentro do aplicativo, uma pasta por '
          'estação. O arquivo .tar já pode ser apagado.',
          style: TextStyle(
            fontFamily: _Neutral.font,
            fontSize: 16,
            color: _Neutral.muted,
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 10,
          runSpacing: 8,
          children: [
            if (!internalInUse)
              FilledButton.icon(
                onPressed: _useInternalPackage,
                icon: const Icon(Icons.play_arrow),
                label: const Text('Usar estas músicas'),
                style: FilledButton.styleFrom(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                ),
              ),
            OutlinedButton.icon(
              onPressed: _importPackage,
              icon: const Icon(Icons.swap_horiz),
              label: const Text('Substituir'),
              style: OutlinedButton.styleFrom(
                padding:
                    const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
              ),
            ),
            OutlinedButton.icon(
              onPressed: _removeInternalPackage,
              icon: const Icon(Icons.delete_outline),
              label: const Text('Remover'),
              style: OutlinedButton.styleFrom(
                padding:
                    const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _tuningNoiseCard() {
    return _card([
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text(
          'Chiado de sintonia',
          style: TextStyle(fontFamily: _Neutral.font, fontSize: 19),
        ),
        subtitle: const Text(
          'Chiado de rádio ao arrastar e trocar de estação',
          style: TextStyle(
            fontFamily: _Neutral.font,
            fontSize: 15,
            color: _Neutral.muted,
          ),
        ),
        value: settings.tuningNoiseEnabled,
        onChanged: (enabled) async {
          await controller.updateSettings(
            settings.copyWith(tuningNoiseEnabled: enabled),
          );
          if (mounted) setState(() {});
        },
      ),
    ]);
  }

  Widget _stationTile(Station station) {
    return SwitchListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(
        station.name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontFamily: _Neutral.font, fontSize: 19),
      ),
      subtitle: Text(
        '${station.genre} • ${controller.trackCountOf(station.id)} músicas',
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          fontFamily: _Neutral.font,
          fontSize: 15,
          color: _Neutral.muted,
        ),
      ),
      value: !settings.disabledStationIds.contains(station.id),
      onChanged: (enabled) async {
        final disabled = Set<String>.of(settings.disabledStationIds);
        if (enabled) {
          disabled.remove(station.id);
        } else {
          // Nunca desligar todas: a fileira precisa de pelo menos uma.
          if (disabled.length >= kStations.length - 1) return;
          disabled.add(station.id);
        }
        await controller.updateSettings(
          settings.copyWith(disabledStationIds: disabled),
        );
        if (mounted) setState(() {});
      },
    );
  }

  Widget _stationsCard() {
    return _card([
      LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth >= 720) {
            // Altura do tile acompanha a fonte do sistema.
            final textScale = MediaQuery.textScalerOf(context).scale(1);
            return GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisExtent: 76 * textScale.clamp(1.0, 1.8),
              crossAxisSpacing: 28,
              children: [
                for (final station in kStations) _stationTile(station),
              ],
            );
          }
          return Column(
            children: [
              for (final station in kStations) _stationTile(station),
            ],
          );
        },
      ),
    ]);
  }

  Widget _equalizerCard() {
    const labels = [
      'Graves',
      'Graves-médios',
      'Médios',
      'Médios-agudos',
      'Agudos',
    ];
    return _card([
      Wrap(
        spacing: 10,
        children: [
          for (final preset in kEqPresets.keys)
            ChoiceChip(
              label: Text(preset),
              selected: settings.eqPreset == preset,
              onSelected: (_) async {
                await controller.updateSettings(
                  settings.copyWith(
                    eqPreset: preset,
                    eqGainsDb: List<double>.of(kEqPresets[preset]!),
                  ),
                );
                if (mounted) setState(() {});
              },
            ),
        ],
      ),
      const SizedBox(height: 10),
      for (var i = 0; i < labels.length; i++)
        Row(
          children: [
            SizedBox(
              width: MediaQuery.sizeOf(context).width < 600 ? 88 : 130,
              child: Text(
                labels[i],
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontFamily: _Neutral.font,
                  fontSize: 16,
                  color: _Neutral.muted,
                ),
              ),
            ),
            Expanded(
              child: Slider(
                value: settings.eqGainsDb[i].clamp(-10.0, 10.0).toDouble(),
                min: -10,
                max: 10,
                divisions: 40,
                label: '${settings.eqGainsDb[i].toStringAsFixed(1)} dB',
                onChanged: (value) async {
                  final gains = List<double>.of(settings.eqGainsDb);
                  gains[i] = value;
                  await controller.updateSettings(
                    settings.copyWith(eqPreset: 'Manual', eqGainsDb: gains),
                    persist: false,
                  );
                  if (mounted) setState(() {});
                },
                onChangeEnd: (value) async {
                  final gains = List<double>.of(settings.eqGainsDb);
                  gains[i] = value;
                  await controller.updateSettings(
                    settings.copyWith(eqPreset: 'Manual', eqGainsDb: gains),
                  );
                },
              ),
            ),
            SizedBox(
              width: 64,
              child: Text(
                '${settings.eqGainsDb[i].toStringAsFixed(1)} dB',
                textAlign: TextAlign.right,
                style: const TextStyle(
                  fontFamily: _Neutral.font,
                  fontSize: 16,
                  color: _Neutral.muted,
                ),
              ),
            ),
          ],
        ),
      const Text(
        'O equalizador usa o motor de áudio do Android, dentro do app. '
        'Ajuste uma vez pro seu carro e esqueça.',
        style: TextStyle(
          fontFamily: _Neutral.font,
          color: _Neutral.faint,
          fontSize: 15,
        ),
      ),
    ]);
  }
}

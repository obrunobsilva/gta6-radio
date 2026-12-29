import 'dart:io';

// material.dart (não material_ui) p/ compatibilidade com Flutter >= 3.27.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../data/package_importer.dart';
import '../../data/package_source.dart';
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

  /// Mensagem do carregamento: fica no cartão das músicas e
  /// também sobe como SnackBar, para não passar despercebida.
  void _showImportMessage(String message, {bool failed = false}) {
    if (!mounted) return;
    setState(() {
      _importMessage = message;
      _importFailed = failed;
    });
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  String _friendlyImportError(Object error) {
    if (error is PlatformException) {
      return 'Não consegui ler o arquivo escolhido. Tente de novo '
          'ou use "Procurar nas pastas do aparelho".';
    }
    final text = error.toString();
    final denied = text.contains('Permission denied') ||
        text.contains('errno = 13') ||
        (error is FileSystemException && error.osError?.errorCode == 13);
    if (denied) {
      return 'Sem permissão para ler esse arquivo. Escolha pelo '
          'seletor de arquivos, que libera a leitura em qualquer '
          'pasta, ou permita o acesso ao armazenamento.';
    }
    if (error is FileSystemException) {
      return 'Não consegui ler o arquivo de músicas. Confira se '
          'ele está no aparelho e tente de novo.';
    }
    return text.replaceFirst('FormatException: ', '');
  }

  /// De onde vem o pacote: seletor do sistema (qualquer pasta,
  /// sem permissão e sem copiar o arquivo) ou navegador interno
  /// de pastas, para aparelho sem seletor utilizável.
  Future<PackageSource?> _choosePackageSource() async {
    final choice = await showDialog<String>(
      context: context,
      builder: (context) => Theme(
        data: _neutralTheme(context),
        child: AlertDialog(
          title: const Text('Carregar músicas'),
          content: const Text(
            'Escolha o gta6-radio-data.tar em qualquer pasta do '
            'aparelho, do pendrive ou do cartão.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Cancelar'),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop('browser'),
              child: const Text('Procurar nas pastas'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop('picker'),
              child: const Text('Escolher arquivo'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || choice == null) return null;
    if (choice == 'picker') {
      try {
        return await pickPackageDocument();
      } catch (_) {
        // Multimídia sem seletor do sistema: cai para o navegador
        // interno em vez de terminar em erro.
        if (!mounted) return null;
        _showImportMessage(
          'Este aparelho não abriu o seletor de arquivos. '
          'Procurando nas pastas dele.',
        );
      }
    }
    await _requestFilePermissions();
    if (!mounted) return null;
    final file = await Navigator.of(context).push<File>(
      MaterialPageRoute(
        builder: (context) => Theme(
          data: _neutralTheme(context),
          child: const _FolderBrowserPage(),
        ),
      ),
    );
    return file == null ? null : FilePackageSource(file);
  }

  Future<void> _importPackage() async {
    if (_importing) return;
    PackageSource? source;
    try {
      source = await _choosePackageSource();
      if (source == null || !mounted) return;
      final size = await source.length();
      if (!mounted) return;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => Theme(
          data: _neutralTheme(context),
          child: AlertDialog(
            title: const Text('Carregar músicas'),
            content: Text(
              'As músicas de ${source!.displayName}'
              '${size > 0 ? ' (${formatBytes(size)})' : ''} serão '
              'extraídas para dentro do aplicativo. Depois disso o '
              'arquivo pode ser apagado sem a rádio parar. '
              'A extração pode demorar um pouco.',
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
      final internal = await _importer.importPackageSource(
        source,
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
      _showImportMessage('Músicas carregadas. Pode apagar o arquivo.');
    } catch (e) {
      // Nenhum caminho termina em silêncio: qualquer falha vira
      // mensagem visível na tela, em português e sem erro cru.
      _showImportMessage(_friendlyImportError(e), failed: true);
    } finally {
      await source?.close();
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
    // Tela baixa (celular deitado, multimídia): respiro menor
    // entre seções para não empurrar os controles para longe.
    final short = MediaQuery.sizeOf(context).height < 500;
    return Padding(
      padding: EdgeInsets.fromLTRB(4, short ? 18 : 26, 4, 10),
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
          // 640 alcança o celular deitado (800 de largura viram
          // ~716 úteis dentro do cartão): duas colunas lá também,
          // sem dobrar a rolagem. No celular em pé segue uma.
          if (constraints.maxWidth >= 640) {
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
    Future<void> applyPreset(String preset, List<double> gains) async {
      await controller.updateSettings(
        settings.copyWith(
          eqPreset: preset,
          eqGainsDb: List<double>.of(gains),
        ),
      );
      if (mounted) setState(() {});
    }

    // Mexer num controle vira Personalizada e guarda como a última
    // configuração feita à mão.
    Future<void> applyCustom(
      int band,
      double value, {
      required bool persist,
    }) async {
      final gains = List<double>.of(settings.eqGainsDb);
      gains[band] = value;
      await controller.updateSettings(
        settings.copyWith(
          eqPreset: kEqCustomPreset,
          eqGainsDb: gains,
          eqCustomGainsDb: List<double>.of(gains),
        ),
        persist: persist,
      );
      if (mounted) setState(() {});
    }

    // Vertical estreito: 17 chips comeriam umas 5 linhas e
    // empurrariam os controles para longe, então o preset vira
    // um seletor compacto que abre a lista deslizante por baixo.
    // Horizontal/multimídia têm largura de sobra: chips à vista,
    // troca num toque só.
    final narrow = MediaQuery.sizeOf(context).width < 600;
    return _card([
      if (narrow)
        _presetSelector(applyPreset)
      else
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final preset in kEqPresets.keys)
              ChoiceChip(
                label: Text(preset),
                selected: settings.eqPreset == preset,
                onSelected: (_) => applyPreset(preset, kEqPresets[preset]!),
              ),
            ChoiceChip(
              label: const Text(kEqCustomPreset),
              selected: settings.eqPreset == kEqCustomPreset,
              onSelected: (_) =>
                  applyPreset(kEqCustomPreset, settings.eqCustomGainsDb),
            ),
          ],
        ),
      const SizedBox(height: 10),
      for (var i = 0; i < kEqBandLabels.length; i++)
        Row(
          children: [
            SizedBox(
              width: MediaQuery.sizeOf(context).width < 600 ? 104 : 140,
              child: Text(
                kEqBandLabels[i],
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontFamily: _Neutral.font,
                  fontSize: 16,
                  height: 1.15,
                  color: _Neutral.muted,
                ),
              ),
            ),
            Expanded(
              child: Slider(
                value:
                    settings.eqGainsDb[i].clamp(kEqMinDb, kEqMaxDb).toDouble(),
                min: kEqMinDb,
                max: kEqMaxDb,
                divisions: 20,
                label: '${settings.eqGainsDb[i].round()} dB',
                onChanged: (value) => applyCustom(i, value, persist: false),
                onChangeEnd: (value) => applyCustom(i, value, persist: true),
              ),
            ),
            SizedBox(
              width: 56,
              child: Text(
                '${settings.eqGainsDb[i].round()} dB',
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
        'Mexer nos controles salva como Personalizada, com a última '
        'configuração que você fez.',
        style: TextStyle(
          fontFamily: _Neutral.font,
          color: _Neutral.faint,
          fontSize: 15,
        ),
      ),
    ]);
  }

  /// Seletor de preset do celular em pé: uma linha com o preset
  /// atual; tocar abre a lista deslizante (bottom sheet) com
  /// todos os presets e a Personalizada.
  Widget _presetSelector(
    Future<void> Function(String preset, List<double> gains) applyPreset,
  ) {
    return Row(
      children: [
        const Text(
          'Preset',
          style: TextStyle(
            fontFamily: _Neutral.font,
            fontSize: 16,
            color: _Neutral.muted,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: OutlinedButton(
            onPressed: () => _openPresetSheet(applyPreset),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              alignment: Alignment.centerLeft,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    settings.eqPreset,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const Icon(Icons.expand_more, size: 22),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _openPresetSheet(
    Future<void> Function(String preset, List<double> gains) applyPreset,
  ) async {
    final entries = <(String, List<double>)>[
      for (final preset in kEqPresets.entries) (preset.key, preset.value),
      (kEqCustomPreset, settings.eqCustomGainsDb),
    ];
    String gainsSummary(List<double> gains) => gains
        .map(
          (gain) => gain.round() > 0 ? '+${gain.round()}' : '${gain.round()}',
        )
        .join('  ');
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: _Neutral.card,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (sheetContext) => Theme(
        data: _neutralTheme(sheetContext),
        child: SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.72,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(20, 4, 20, 8),
                  child: Text(
                    'PRESET DO EQUALIZADOR',
                    style: TextStyle(
                      fontFamily: _Neutral.font,
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.4,
                      color: _Neutral.text,
                    ),
                  ),
                ),
                Flexible(
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: entries.length,
                    itemBuilder: (context, index) {
                      final (name, gains) = entries[index];
                      final selected = settings.eqPreset == name;
                      return ListTile(
                        title: Text(
                          name,
                          style: TextStyle(
                            fontFamily: _Neutral.font,
                            fontSize: 18,
                            fontWeight:
                                selected ? FontWeight.w700 : FontWeight.w400,
                            color: _Neutral.text,
                          ),
                        ),
                        subtitle: Text(
                          '${gainsSummary(gains)} dB',
                          style: const TextStyle(
                            fontFamily: _Neutral.font,
                            fontSize: 14,
                            color: _Neutral.faint,
                          ),
                        ),
                        trailing: selected
                            ? const Icon(Icons.check, color: _Neutral.text)
                            : null,
                        onTap: () async {
                          Navigator.of(sheetContext).pop();
                          await applyPreset(name, gains);
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Navegador interno de pastas: reserva para aparelho cujo
/// seletor do sistema não abre. Mostra pastas e arquivos
/// .tar/.zip da memória interna, do pendrive e do cartão.
class _FolderBrowserPage extends StatefulWidget {
  const _FolderBrowserPage();

  @override
  State<_FolderBrowserPage> createState() => _FolderBrowserPageState();
}

class _FolderBrowserPageState extends State<_FolderBrowserPage> {
  Directory? _current;
  List<FileSystemEntity> _entries = const [];
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _openInitial();
  }

  Future<List<Directory>> _roots() async {
    final roots = <Directory>[];
    for (final path in ['/storage/emulated/0', '/sdcard']) {
      final dir = Directory(path);
      if (await dir.exists() &&
          !roots.any((root) => root.path == dir.path)) {
        roots.add(dir);
      }
    }
    try {
      await for (final entity in Directory('/storage').list()) {
        if (entity is Directory &&
            !entity.path.endsWith('/emulated') &&
            !entity.path.endsWith('/self') &&
            !roots.any((root) => root.path == entity.path)) {
          roots.add(entity);
        }
      }
    } catch (_) {}
    return roots;
  }

  Future<void> _openInitial() async {
    final roots = await _roots();
    if (roots.isEmpty) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = 'Não encontrei nenhuma pasta de arquivos '
              'neste aparelho.';
        });
      }
      return;
    }
    await _open(roots.first);
  }

  Future<void> _open(Directory dir) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final entries = <FileSystemEntity>[];
      await for (final entity in dir.list(followLinks: false)) {
        if (entity is Directory) {
          entries.add(entity);
        } else if (entity is File) {
          final lower = entity.path.toLowerCase();
          if (lower.endsWith('.tar') || lower.endsWith('.zip')) {
            entries.add(entity);
          }
        }
      }
      entries.sort((a, b) {
        final aDir = a is Directory;
        final bDir = b is Directory;
        if (aDir != bDir) return aDir ? -1 : 1;
        return a.path.toLowerCase().compareTo(b.path.toLowerCase());
      });
      if (mounted) {
        setState(() {
          _current = dir;
          _entries = entries;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _current = dir;
          _entries = const [];
          _loading = false;
          _error = 'Sem permissão para abrir esta pasta. Permita '
              'o acesso ao armazenamento nas configurações do '
              'aparelho ou escolha o arquivo pelo seletor.';
        });
      }
    }
  }

  String _nameOf(FileSystemEntity entity) {
    final parts = entity.path.split('/').where((part) => part.isNotEmpty);
    return parts.isEmpty ? entity.path : parts.last;
  }

  Future<void> _goUp() async {
    final current = _current;
    if (current == null) return;
    final roots = await _roots();
    if (roots.any((root) => root.path == current.path)) {
      // Na raiz de um volume: oferece os outros volumes, se houver.
      if (roots.length > 1 && mounted) {
        final chosen = await showDialog<Directory>(
          context: context,
          builder: (context) => SimpleDialog(
            title: const Text('Onde procurar'),
            children: [
              for (final root in roots)
                SimpleDialogOption(
                  onPressed: () => Navigator.of(context).pop(root),
                  child: Text(
                    root.path == '/storage/emulated/0' ||
                            root.path == '/sdcard'
                        ? 'Memória do aparelho'
                        : 'Pendrive / cartão (${_nameOf(root)})',
                    style: const TextStyle(
                      fontFamily: _Neutral.font,
                      fontSize: 17,
                    ),
                  ),
                ),
            ],
          ),
        );
        if (chosen != null) await _open(chosen);
      }
      return;
    }
    await _open(current.parent);
  }

  @override
  Widget build(BuildContext context) {
    final current = _current;
    return Scaffold(
      backgroundColor: _Neutral.background,
      appBar: AppBar(
        backgroundColor: _Neutral.background,
        foregroundColor: _Neutral.text,
        title: Text(
          current?.path ?? 'Procurar músicas',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontFamily: _Neutral.font,
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ),
        ),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          tooltip: 'Voltar',
          onPressed: () => Navigator.of(context).pop(),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.drive_folder_upload),
            tooltip: 'Pasta acima / outro volume',
            onPressed: _goUp,
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    _error!,
                    style: const TextStyle(
                      fontFamily: _Neutral.font,
                      fontSize: 17,
                      color: _Neutral.muted,
                    ),
                  ),
                )
              : _entries.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.all(24),
                      child: Text(
                        'Nenhuma pasta ou arquivo .tar/.zip aqui.',
                        style: TextStyle(
                          fontFamily: _Neutral.font,
                          fontSize: 17,
                          color: _Neutral.muted,
                        ),
                      ),
                    )
                  : ListView.builder(
                      itemCount: _entries.length,
                      itemBuilder: (context, index) {
                        final entity = _entries[index];
                        final isDir = entity is Directory;
                        return ListTile(
                          leading: Icon(
                            isDir ? Icons.folder : Icons.inventory_2,
                            color: _Neutral.muted,
                          ),
                          title: Text(
                            _nameOf(entity),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontFamily: _Neutral.font,
                              fontSize: 18,
                              color: _Neutral.text,
                            ),
                          ),
                          subtitle: entity is File
                              ? FutureBuilder<int>(
                                  future: entity.length(),
                                  builder: (context, snapshot) => Text(
                                    snapshot.hasData
                                        ? formatBytes(snapshot.data!)
                                        : '',
                                    style: const TextStyle(
                                      fontFamily: _Neutral.font,
                                      fontSize: 14,
                                      color: _Neutral.faint,
                                    ),
                                  ),
                                )
                              : null,
                          onTap: () {
                            if (entity is Directory) {
                              _open(entity);
                            } else if (entity is File) {
                              Navigator.of(context).pop<File>(entity);
                            }
                          },
                        );
                      },
                    ),
    );
  }
}

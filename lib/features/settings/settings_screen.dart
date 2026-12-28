import 'dart:io';

import 'package:file_picker/file_picker.dart';
// material.dart (não material_ui) p/ compatibilidade com Flutter >= 3.27.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../core/theme/vice_theme.dart';
import '../../data/package_importer.dart';
import '../../data/stations_catalog.dart';
import '../../domain/models/app_settings.dart';
import '../../domain/models/station.dart';
import '../../services/radio_controller.dart';
import '../radio/widgets/vice_background.dart';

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
    try {
      await Permission.manageExternalStorage.request();
      await Permission.audio.request();
    } catch (_) {
    }
  }

  Future<void> _importPackage() async {
    await _requestFilePermissions();
    final result = await FilePicker.platform.pickFiles(
      dialogTitle: 'Arquivo de data (gta6-radio-data.tar)',
      type: FileType.custom,
      allowedExtensions: ['tar', 'zip'],
    );
    final files = result?.files ?? const [];
    final path = files.isEmpty ? null : files.first.path;
    if (path == null || path.isEmpty || !mounted) return;
    final source = File(path);
    final size = await source.exists() ? await source.length() : 0;
    if (!mounted) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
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
    );
    if (confirmed != true || !mounted) return;

    setState(() {
      _importing = true;
      _importProgress = 0;
      _cancelImport = false;
      _importMessage = null;
      _importFailed = false;
    });
    try {
      final internal = await _importer.importPackage(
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
      if (mounted) {
        setState(() {
          _importMessage = 'Músicas carregadas e em uso. '
              'Pode apagar o arquivo .tar original.';
          _importFailed = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _importMessage = e.toString().replaceFirst('FormatException: ', '');
          _importFailed = true;
        });
      }
    } finally {
      if (mounted) setState(() => _importing = false);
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
      builder: (context) => AlertDialog(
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
    return Scaffold(
      body: ViceBackground(
        child: SafeArea(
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
                      _section('Músicas'),
                      _sourceCard(),
                      _section('Estações na fileira'),
                      _stationsCard(),
                      _section('Som'),
                      _soundCard(),
                      _section('Equalizador'),
                      _equalizerCard(),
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
          icon: const Icon(Icons.arrow_back, color: Colors.white),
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
                fontSize: 26,
                fontWeight: FontWeight.w900,
                fontStyle: FontStyle.italic,
                letterSpacing: 1.2,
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
          fontSize: 16,
          fontWeight: FontWeight.w800,
          letterSpacing: 1.4,
          color: ViceColors.neonCyan,
        ),
      ),
    );
  }

  Widget _card(List<Widget> children) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white24),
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
            fontSize: 15,
            color: _importFailed
                ? ViceColors.sunsetOrange
                : ViceColors.neonCyan,
          ),
        ),
      ],
      if (controller.errorMessage != null && !_importing) ...[
        const SizedBox(height: 12),
        Text(
          controller.errorMessage!,
          style: const TextStyle(
            fontSize: 15,
            color: ViceColors.sunsetOrange,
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
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 12),
          LinearProgressIndicator(
            value: _importProgress,
            minHeight: 10,
            borderRadius: BorderRadius.circular(6),
            color: ViceColors.neonCyan,
            backgroundColor: Colors.white24,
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
              backgroundColor: ViceColors.sunsetPink,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
              textStyle: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(height: 10),
          const Text(
            'Escolha o gta6-radio-data.tar (~4 GB): as músicas são '
            'extraídas para dentro do aplicativo. Depois pode '
            'apagar o arquivo .tar sem a rádio parar.',
            style: TextStyle(fontSize: 15, color: Colors.white70),
          ),
        ],
      );
    }
    final stationsWithMusic = kStations
        .where((station) => controller.trackCountOf(station.id) > 0)
        .length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(
              internalInUse ? Icons.check_circle : Icons.inventory_2,
              color: ViceColors.neonCyan,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Músicas dentro do app: ${formatBytes(size)}'
                '${internalInUse ? ' • em uso' : ' • guardadas'}',
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          internalInUse
              ? '${controller.library?.totalTracks ?? 0} músicas em '
                  '$stationsWithMusic estações, guardadas dentro do '
                  'aplicativo. '
                  'O arquivo .tar já pode ser apagado.'
              : 'Guardadas dentro do aplicativo, uma pasta por '
                  'estação. O arquivo .tar já pode ser apagado.',
          style: const TextStyle(fontSize: 15, color: Colors.white70),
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
                  backgroundColor: ViceColors.sunsetPink,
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

  Widget _stationTile(Station station) {
    return SwitchListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(
        station.name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 18),
      ),
      subtitle: Text(
        '${station.genre} • ${controller.trackCountOf(station.id)} músicas',
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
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

  Widget _soundCard() {
    return _card([
      Row(
        children: [
          const Icon(Icons.volume_up, color: Colors.white),
          Expanded(
            child: Slider(
              value: settings.volume.clamp(0.0, 1.0),
              onChanged: (value) async {
                // Ao vivo, sem gravar a cada tick; grava ao soltar.
                await controller.updateSettings(
                  settings.copyWith(volume: value),
                  persist: false,
                );
                if (mounted) setState(() {});
              },
              onChangeEnd: (value) async {
                await controller.updateSettings(
                  settings.copyWith(volume: value),
                );
              },
            ),
          ),
          Text('${(settings.volume * 100).round()}%'),
        ],
      ),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text(
          'Chiado de sintonia ao trocar de estação',
          style: TextStyle(fontSize: 18),
        ),
        value: settings.tuningNoise,
        onChanged: (value) async {
          await controller.updateSettings(
            settings.copyWith(tuningNoise: value),
          );
          if (mounted) setState(() {});
        },
      ),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text(
          'Lembrar última estação ao abrir',
          style: TextStyle(fontSize: 18),
        ),
        value: settings.rememberLastStation,
        onChanged: (value) async {
          await controller.updateSettings(
            settings.copyWith(rememberLastStation: value),
          );
          if (mounted) setState(() {});
        },
      ),
    ]);
  }

  Widget _equalizerCard() {
    const labels = ['Graves', 'Graves-médios', 'Médios', 'Médios-agudos', 'Agudos'];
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
              ),
            ),
          ],
        ),
      const Text(
        'O equalizador usa o motor de áudio do Android, dentro do app. '
        'Ajuste uma vez pro seu carro e esqueça.',
        style: TextStyle(color: Colors.white60, fontSize: 14),
      ),
    ]);
  }
}

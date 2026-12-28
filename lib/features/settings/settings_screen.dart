import 'package:file_picker/file_picker.dart';
// material_ui so existe no Flutter novo (3.47+); manter
// material.dart p/ compatibilidade com Flutter >= 3.27.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../core/theme/vice_theme.dart';
import '../../data/stations_catalog.dart';
import '../../domain/models/app_settings.dart';
import '../../domain/models/station.dart';
import '../../services/radio_controller.dart';
import '../radio/widgets/vice_background.dart';

/// Configurações — tudo dentro do app, alvos grandes.
///
/// Responsivo: no celular é uma lista vertical de largura total;
/// na multimídia/tela larga o conteúdo fica centrado com largura
/// máxima (não estica de ponta a ponta) e as estações vão em
/// duas colunas.
///
/// Botão voltar físico da multimídia aqui retorna para a rádio
/// (pop normal). Aleatório e começar no meio da música NÃO estão
/// aqui: são a identidade do app, não configuração.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, required this.controller});

  final RadioController controller;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final TextEditingController _pathController;

  RadioController get controller => widget.controller;
  AppSettings get settings => controller.settings;

  @override
  void initState() {
    super.initState();
    _pathController = TextEditingController(text: settings.sourcePath);
  }

  @override
  void dispose() {
    _pathController.dispose();
    super.dispose();
  }

  Future<void> _pickSource() async {
    // Pacote mora fora da pasta do app: sem acesso aos arquivos o
    // Android nega a leitura do caminho. Pede antes de escolher;
    // se negar, o seletor ainda abre (e o erro aparece na tela).
    try {
      await Permission.manageExternalStorage.request();
      await Permission.audio.request();
    } catch (_) {
      // Aparelho sem essas permissões: segue para o seletor.
    }
    String? picked;
    if (settings.sourceType == MusicSourceType.folder) {
      picked = await FilePicker.platform.getDirectoryPath(
        dialogTitle: 'Pasta do pacote de músicas',
      );
    } else {
      final result = await FilePicker.platform.pickFiles(
        dialogTitle: 'Arquivo ZIP do pacote de músicas',
        type: FileType.custom,
        allowedExtensions: ['zip'],
      );
      final files = result?.files ?? const [];
      picked = files.isEmpty ? null : files.first.path;
    }
    if (picked == null || picked.isEmpty) return;
    _pathController.text = picked;
    await controller.updateSettings(
      settings.copyWith(sourcePath: picked),
      rescanLibrary: true,
    );
    if (mounted) setState(() {});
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
                      _section('Pacote de músicas'),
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
    final total = controller.library?.totalTracks ?? 0;
    return _card([
      LayoutBuilder(
        builder: (context, constraints) {
          // Tela estreita: sem ícone, só texto — senão o segmento estoura.
          final showIcons = constraints.maxWidth >= 420;
          return SegmentedButton<MusicSourceType>(
            segments: [
              ButtonSegment(
                value: MusicSourceType.zipFile,
                icon: showIcons ? const Icon(Icons.folder_zip) : null,
                label: const Text(
                  'Arquivo ZIP',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              ButtonSegment(
                value: MusicSourceType.folder,
                icon: showIcons ? const Icon(Icons.folder) : null,
                label: const Text(
                  'Pasta',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
            selected: {settings.sourceType},
            onSelectionChanged: (selection) async {
              if (selection.first == settings.sourceType) return;
              // Caminho antigo não serve para o outro tipo (ZIP x pasta):
              // limpa para não varrer o lugar errado e mostrar erro confuso.
              _pathController.clear();
              await controller.updateSettings(
                settings.copyWith(
                  sourceType: selection.first,
                  sourcePath: '',
                ),
              );
              if (mounted) setState(() {});
            },
          );
        },
      ),
      const SizedBox(height: 16),
      LayoutBuilder(
        builder: (context, constraints) {
          final pathField = TextField(
            controller: _pathController,
            style: const TextStyle(fontSize: 16),
            decoration: InputDecoration(
              labelText: settings.sourceType == MusicSourceType.zipFile
                  ? 'Caminho do radios.zip (sem compressão)'
                  : 'Caminho da pasta de músicas',
              border: const OutlineInputBorder(),
            ),
            onSubmitted: (value) async {
              await controller.updateSettings(
                settings.copyWith(sourcePath: value.trim()),
                rescanLibrary: true,
              );
              if (mounted) setState(() {});
            },
          );
          final pickButton = FilledButton.icon(
            onPressed: _pickSource,
            icon: const Icon(Icons.folder_open),
            label: const Text('Escolher'),
            style: FilledButton.styleFrom(
              backgroundColor: ViceColors.sunsetPink,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
            ),
          );
          // Celular estreito: campo e botão empilhados, botão largo.
          if (constraints.maxWidth < 520) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                pathField,
                const SizedBox(height: 12),
                pickButton,
              ],
            );
          }
          return Row(
            children: [
              Expanded(child: pathField),
              const SizedBox(width: 12),
              pickButton,
            ],
          );
        },
      ),
      const SizedBox(height: 12),
      Text(
        controller.errorMessage ??
            (total > 0
                ? '$total músicas encontradas no pacote.'
                : 'Nenhuma música encontrada ainda. '
                    'Veja no README como montar o pacote.'),
        style: TextStyle(
          fontSize: 15,
          color: controller.errorMessage == null
              ? Colors.white70
              : ViceColors.sunsetOrange,
        ),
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
          // Multimídia/tela larga: duas colunas, menos rolagem.
          // Celular: lista vertical de uma coluna.
          if (constraints.maxWidth >= 720) {
            // Altura do tile acompanha a fonte do sistema: fonte grande
            // não pode cortar título/subtítulo.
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

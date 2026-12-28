import 'package:flutter/material.dart';

import '../../core/theme/vice_theme.dart';
import '../../domain/models/station.dart';
import '../../services/radio_controller.dart';
import '../settings/settings_screen.dart';
import 'widgets/station_card.dart';
import 'widgets/vice_background.dart';

/// Tela principal da rádio (multimídia, tela larga, uso dirigindo).
///
/// - Fileira horizontal arrastável de estações, selecionada no centro
///   em destaque. Arrastar = sintonizar (entra no meio da música).
/// - Nome da estação + música tocando embaixo.
/// - Play/pause e anterior/próxima bem grandes.
/// - Engrenagem abre as configurações.
/// - Sem botão de voltar desenhado: ela É a tela inicial. O botão
///   voltar físico da multimídia aqui não fecha a música (PopScope).
class RadioScreen extends StatefulWidget {
  const RadioScreen({super.key, required this.controller});

  final RadioController controller;

  @override
  State<RadioScreen> createState() => _RadioScreenState();
}

class _RadioScreenState extends State<RadioScreen> {
  PageController? _pageController;
  int _page = 0;

  RadioController get controller => widget.controller;

  @override
  void initState() {
    super.initState();
    controller.addListener(_syncPage);
  }

  @override
  void dispose() {
    controller.removeListener(_syncPage);
    _pageController?.dispose();
    super.dispose();
  }

  void _syncPage() {
    final stations = controller.visibleStations;
    final current = controller.currentStation;
    if (current == null || stations.isEmpty) return;
    final index = stations.indexWhere((s) => s.id == current.id);
    if (index < 0 || index == _page) return;
    _page = index;
    if (_pageController?.hasClients ?? false) {
      _pageController!.animateToPage(
        index,
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOut,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      // Botão voltar físico na tela principal: não fecha a música.
      canPop: false,
      child: Scaffold(
        body: ViceBackground(
          child: SafeArea(
            child: AnimatedBuilder(
              animation: controller,
              builder: (context, _) => _buildContent(context),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildContent(BuildContext context) {
    if (controller.loading) {
      return const Center(child: CircularProgressIndicator());
    }
    final stations = controller.visibleStations;
    final current = controller.currentStation;
    final initialPage = current == null
        ? 0
        : stations.indexWhere((s) => s.id == current.id).clamp(0, 999);
    _pageController ??= PageController(
      viewportFraction: 0.30,
      initialPage: initialPage < 0 ? 0 : initialPage,
    );
    _page = initialPage < 0 ? 0 : initialPage;

    return Column(
      children: [
        _header(context),
        if (controller.errorMessage != null) _errorBanner(),
        Expanded(
          child: PageView.builder(
            controller: _pageController,
            itemCount: stations.length,
            onPageChanged: (index) {
              _page = index;
              controller.tune(stations[index]);
            },
            itemBuilder: (context, index) {
              final station = stations[index];
              return GestureDetector(
                onTap: () {
                  _pageController!.animateToPage(
                    index,
                    duration: const Duration(milliseconds: 350),
                    curve: Curves.easeOut,
                  );
                },
                child: StationCard(
                  station: station,
                  selected: station.id == current?.id,
                  trackCount: controller.trackCountOf(station.id),
                ),
              );
            },
          ),
        ),
        _nowPlaying(current),
        _controls(),
        const SizedBox(height: 18),
      ],
    );
  }

  Widget _header(BuildContext context) {
    final total = controller.library?.totalTracks ?? 0;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 14, 12, 0),
      child: Row(
        children: [
          const Text(
            'GTA 6 RÁDIO',
            style: TextStyle(
              fontSize: 26,
              fontWeight: FontWeight.w900,
              fontStyle: FontStyle.italic,
              letterSpacing: 1.2,
              shadows: [Shadow(color: ViceColors.sunsetPink, blurRadius: 14)],
            ),
          ),
          const SizedBox(width: 16),
          if (total > 0)
            Text(
              '$total músicas',
              style: const TextStyle(color: Colors.white70, fontSize: 15),
            ),
          const Spacer(),
          IconButton(
            iconSize: 34,
            tooltip: 'Configurações',
            icon: const Icon(Icons.settings, color: Colors.white),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => SettingsScreen(controller: controller),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _errorBanner() {
    return Container(
      margin: const EdgeInsets.fromLTRB(24, 10, 24, 0),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: ViceColors.sunsetOrange),
      ),
      child: Row(
        children: [
          const Icon(Icons.info_outline, color: ViceColors.sunsetOrange),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              controller.errorMessage!,
              style: const TextStyle(fontSize: 16),
            ),
          ),
        ],
      ),
    );
  }

  Widget _nowPlaying(Station? current) {
    final track = controller.currentTrack;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Column(
        children: [
          Text(
            current?.name ?? '—',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 34,
              fontWeight: FontWeight.w900,
              fontStyle: FontStyle.italic,
              shadows: [Shadow(color: Colors.black87, blurRadius: 10)],
            ),
          ),
          const SizedBox(height: 2),
          Text(
            track == null
                ? (current == null
                    ? ''
                    : 'Sem músicas nesta estação — confira o pacote '
                        'em Configurações')
                : track.title,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 20, color: Colors.white70),
          ),
        ],
      ),
    );
  }

  Widget _controls() {
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          _bigButton(
            icon: Icons.skip_previous,
            size: 64,
            onPressed: controller.previous,
          ),
          const SizedBox(width: 28),
          _bigButton(
            icon: controller.isPlaying ? Icons.pause : Icons.play_arrow,
            size: 84,
            filled: true,
            onPressed: controller.togglePlay,
          ),
          const SizedBox(width: 28),
          _bigButton(
            icon: Icons.skip_next,
            size: 64,
            onPressed: controller.next,
          ),
        ],
      ),
    );
  }

  Widget _bigButton({
    required IconData icon,
    required double size,
    required VoidCallback onPressed,
    bool filled = false,
  }) {
    return Material(
      color: filled
          ? ViceColors.sunsetPink
          : Colors.black.withValues(alpha: 0.45),
      shape: const CircleBorder(
        side: BorderSide(color: Colors.white38, width: 1.5),
      ),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onPressed,
        child: SizedBox(
          width: size,
          height: size,
          child: Icon(icon, color: Colors.white, size: size * 0.52),
        ),
      ),
    );
  }
}

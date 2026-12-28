// material_ui so existe no Flutter novo (3.47+); manter
// material.dart p/ compatibilidade com Flutter >= 3.27.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../core/theme/vice_theme.dart';
import '../../../domain/models/station.dart';
import '../../../services/radio_controller.dart';
import '../../settings/settings_screen.dart';
import 'station_card.dart';

/// Peças compartilhadas pelos três layouts da tela principal
/// (celular em pé, celular deitado e multimídia).
///
/// A lógica é uma só — sintonia, play/pause, anterior/próxima moram no
/// [RadioController]; aqui só muda tamanho/posição conforme o layout.

/// Topo: título, total de músicas e engrenagem de configurações.
class RadioHeader extends StatelessWidget {
  const RadioHeader({
    super.key,
    required this.controller,
    this.compact = false,
  });

  final RadioController controller;

  /// Versão menor para celular (principalmente deitado, altura curta).
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final total = controller.library?.totalTracks ?? 0;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        compact ? 16 : 24,
        compact ? 8 : 14,
        compact ? 4 : 12,
        0,
      ),
      child: Row(
        children: [
          // Flexible+FittedBox: título encolhe em tela estreita/fonte
          // grande em vez de empurrar a engrenagem para fora.
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                'GTA 6 RÁDIO',
                maxLines: 1,
                style: TextStyle(
                  fontSize: compact ? 20 : 26,
                  fontWeight: FontWeight.w900,
                  fontStyle: FontStyle.italic,
                  letterSpacing: 1.2,
                  shadows: const [
                    Shadow(color: ViceColors.sunsetPink, blurRadius: 14),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 14),
          if (total > 0)
            Flexible(
              child: Text(
                '$total músicas',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: Colors.white70,
                  fontSize: compact ? 13 : 15,
                ),
              ),
            ),
          const Spacer(),
          IconButton(
            iconSize: compact ? 28 : 34,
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
}

/// Aviso de erro do pacote de músicas (some quando está tudo certo).
class RadioErrorBanner extends StatelessWidget {
  const RadioErrorBanner({super.key, required this.controller});

  final RadioController controller;

  @override
  Widget build(BuildContext context) {
    final message = controller.errorMessage;
    if (message == null) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.fromLTRB(20, 10, 20, 0),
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
              message,
              // Erro longo não pode comer a tela e espremer a fileira.
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 15),
            ),
          ),
        ],
      ),
    );
  }
}

/// Fileira horizontal arrastável de estações. Arrastar = sintonizar
/// (entra no meio da música); tocar numa vizinha rola até ela.
class StationCarousel extends StatelessWidget {
  const StationCarousel({
    super.key,
    required this.controller,
    required this.pageController,
    required this.onPageChanged,
    required this.onStationTap,
  });

  final RadioController controller;
  final PageController pageController;
  final ValueChanged<int> onPageChanged;
  final ValueChanged<int> onStationTap;

  @override
  Widget build(BuildContext context) {
    final stations = controller.visibleStations;
    final current = controller.currentStation;
    return PageView.builder(
      controller: pageController,
      itemCount: stations.length,
      onPageChanged: onPageChanged,
      itemBuilder: (context, index) {
        final station = stations[index];
        return GestureDetector(
          onTap: () => onStationTap(index),
          child: StationCard(
            station: station,
            selected: station.id == current?.id,
            trackCount: controller.trackCountOf(station.id),
          ),
        );
      },
    );
  }
}

/// Nome da estação + música tocando.
class NowPlaying extends StatelessWidget {
  const NowPlaying({
    super.key,
    required this.controller,
    this.stationFontSize = 34,
    this.trackFontSize = 20,
    this.alignment = CrossAxisAlignment.center,
  });

  final RadioController controller;
  final double stationFontSize;
  final double trackFontSize;
  final CrossAxisAlignment alignment;

  @override
  Widget build(BuildContext context) {
    final Station? current = controller.currentStation;
    final track = controller.currentTrack;
    final textAlign = alignment == CrossAxisAlignment.center
        ? TextAlign.center
        : TextAlign.left;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        crossAxisAlignment: alignment,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            current?.name ?? '—',
            textAlign: textAlign,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: stationFontSize,
              fontWeight: FontWeight.w900,
              fontStyle: FontStyle.italic,
              shadows: const [
                Shadow(color: Colors.black87, blurRadius: 10),
              ],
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
            textAlign: textAlign,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: trackFontSize, color: Colors.white70),
          ),
        ],
      ),
    );
  }
}

/// Anterior / play-pause / próxima, grandes em qualquer layout.
class PlaybackControls extends StatelessWidget {
  const PlaybackControls({
    super.key,
    required this.controller,
    this.playSize = 84,
    this.skipSize = 64,
    this.spacing = 28,
    this.alignment = MainAxisAlignment.center,
  });

  final RadioController controller;
  final double playSize;
  final double skipSize;
  final double spacing;
  final MainAxisAlignment alignment;

  @override
  Widget build(BuildContext context) {
    // FittedBox: em tela muito estreita os botões encolhem juntos
    // em vez de estourar a largura (overflow amarelo/preto).
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        mainAxisAlignment: alignment,
        children: [
        _bigButton(
          icon: Icons.skip_previous,
          size: skipSize,
          onPressed: controller.previous,
        ),
        SizedBox(width: spacing),
        _bigButton(
          icon: controller.isPlaying ? Icons.pause : Icons.play_arrow,
          size: playSize,
          filled: true,
          onPressed: controller.togglePlay,
        ),
        SizedBox(width: spacing),
          _bigButton(
            icon: Icons.skip_next,
            size: skipSize,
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

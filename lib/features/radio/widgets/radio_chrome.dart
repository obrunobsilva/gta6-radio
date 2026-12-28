// material.dart (não material_ui) p/ compatibilidade com Flutter >= 3.27.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../core/theme/vice_theme.dart';
import '../../../domain/models/station.dart';
import '../../../services/radio_controller.dart';
import '../../settings/settings_screen.dart';
import 'station_card.dart';

/// Peças compartilhadas pelos layouts. Lógica no [RadioController];
/// aqui só tamanho/posição.

class RadioHeader extends StatelessWidget {
  const RadioHeader({
    super.key,
    required this.controller,
    this.compact = false,
  });

  final RadioController controller;

  final bool compact;

  @override
  Widget build(BuildContext context) {
    final total = controller.library?.totalTracks ?? 0;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        compact ? 16 : 24,
        compact ? 8 : 12,
        compact ? 12 : 24,
        0,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Logo do ícone (transparente) no topo, como na referência.
          Image.asset(
            'assets/icon/app_icon_transparente.png',
            height: compact ? 54 : 76,
            fit: BoxFit.contain,
            errorBuilder: (_, __, ___) => Text(
              'GTA 6 RÁDIO',
              style: TextStyle(
                fontSize: compact ? 20 : 26,
                fontWeight: FontWeight.w900,
                fontStyle: FontStyle.italic,
              ),
            ),
          ),
          const Spacer(),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              const Text(
                'VICE CITY, LEONIDA',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.4,
                  shadows: [Shadow(color: Colors.black54, blurRadius: 6)],
                ),
              ),
              if (total > 0)
                Text(
                  '$total músicas',
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 12,
                    shadows: [Shadow(color: Colors.black54, blurRadius: 6)],
                  ),
                ),
              const SizedBox(height: 8),
              Material(
                color: Colors.white,
                borderRadius: BorderRadius.circular(4),
                child: InkWell(
                  borderRadius: BorderRadius.circular(4),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => SettingsScreen(controller: controller),
                    ),
                  ),
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: compact ? 12 : 18,
                      vertical: compact ? 7 : 10,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'SETTINGS',
                          style: TextStyle(
                            color: Colors.black87,
                            fontSize: compact ? 12 : 14,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1.2,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Icon(
                          Icons.settings,
                          color: Colors.black54,
                          size: compact ? 16 : 18,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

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

/// Fileira de estações: arrastar sintoniza; tocar na vizinha rola até ela.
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

class NowPlaying extends StatelessWidget {
  const NowPlaying({
    super.key,
    required this.controller,
    this.stationFontSize = 27,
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
            (current?.name ?? '—').toUpperCase(),
            textAlign: textAlign,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: stationFontSize,
              fontWeight: FontWeight.w600,
              fontFamily: 'sans-serif-condensed',
              letterSpacing: 0.6,
              shadows: const [
                Shadow(color: Colors.black87, blurRadius: 6),
              ],
            ),
          ),
          const SizedBox(height: 2),
          // Referência: título da música e, logo abaixo, o artista.
          Text(
            track?.song.toUpperCase() ?? 'SEM MÚSICAS NESTA ESTAÇÃO',
            textAlign: textAlign,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: trackFontSize,
              fontWeight: FontWeight.w600,
              fontFamily: 'sans-serif-condensed',
              letterSpacing: 0.6,
              shadows: const [
                Shadow(color: Colors.black87, blurRadius: 8),
              ],
            ),
          ),
          Text(
            track == null
                ? 'CONFIGURE O PACOTE EM SETTINGS'
                : track.artist.toUpperCase(),
            textAlign: textAlign,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: trackFontSize * 0.88,
              fontWeight: FontWeight.w600,
              fontFamily: 'sans-serif-condensed',
              letterSpacing: 0.6,
              shadows: const [
                Shadow(color: Colors.black87, blurRadius: 8),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class PlaybackControls extends StatelessWidget {
  const PlaybackControls({
    super.key,
    required this.controller,
    this.playSize = 64,
    this.skipSize = 52,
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
    // Botões encolhem juntos em tela estreita, sem overflow.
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
    // Referência: play/pause em quadrado branco, setas soltas.
    return Material(
      color: filled ? Colors.white : Colors.transparent,
      borderRadius: BorderRadius.circular(4),
      child: InkWell(
        borderRadius: BorderRadius.circular(4),
        onTap: onPressed,
        child: SizedBox(
          width: size,
          height: size,
          child: Icon(
            icon,
            color: filled ? Colors.black87 : Colors.white,
            size: size * 0.58,
            shadows: filled
                ? null
                : const [Shadow(color: Colors.black54, blurRadius: 8)],
          ),
        ),
      ),
    );
  }
}

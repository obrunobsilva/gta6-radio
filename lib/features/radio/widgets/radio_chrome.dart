// material.dart (não material_ui) p/ compatibilidade com Flutter >= 3.27.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../core/theme/vice_theme.dart';
import '../../../core/utils/circular_index.dart';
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
    this.portrait = false,
  });

  final RadioController controller;

  final bool compact;

  /// Celular em pé: "VICE CITY, LEONIDA" vai no topo de tudo e
  /// o aviso estica da logo até a engrenagem.
  final bool portrait;

  @override
  Widget build(BuildContext context) {
    final total = controller.library?.totalTracks ?? 0;
    final stretchMessage = portrait && controller.errorMessage != null;
    final row = Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        // Logo do GTA VI (transparente) no topo, sem texto.
        Image.asset(
          'assets/icon/gta_vi_logo.png',
          height: compact ? 48 : 80,
          fit: BoxFit.contain,
          errorBuilder: (_, __, ___) => SizedBox(
            height: compact ? 48 : 80,
          ),
        ),
        // Aviso no espação do topo, entre a logo e as
        // configurações: não ocupa altura da fileira.
        Expanded(
          child: _HeaderMessage(
            controller: controller,
            stretch: stretchMessage,
          ),
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            if (!portrait) ...[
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
              SizedBox(height: compact ? 4 : 8),
            ],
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
                child: SizedBox(
                  width: compact ? 40 : 60,
                  height: compact ? 40 : 60,
                  child: Icon(
                    Icons.settings,
                    color: Colors.black87,
                    size: compact ? 24 : 32,
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
    return Padding(
      padding: EdgeInsets.fromLTRB(
        compact ? 16 : 24,
        compact ? 6 : 12,
        compact ? 12 : 24,
        0,
      ),
      child: portrait
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  total > 0
                      ? 'VICE CITY, LEONIDA · $total músicas'
                      : 'VICE CITY, LEONIDA',
                  textAlign: TextAlign.right,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.4,
                    shadows: [Shadow(color: Colors.black54, blurRadius: 6)],
                  ),
                ),
                const SizedBox(height: 4),
                row,
              ],
            )
          : row,
    );
  }
}

/// Aviso curto centralizado no topo (ex.: nenhum pacote
/// configurado). Encurta a mensagem conhecida; as demais vão
/// como estão, limitadas a 3 linhas.
class _HeaderMessage extends StatelessWidget {
  const _HeaderMessage({required this.controller, this.stretch = false});

  final RadioController controller;

  /// Vertical: margens menores p/ frase caber em menos linhas.
  final bool stretch;

  @override
  Widget build(BuildContext context) {
    final message = controller.errorMessage;
    if (message == null) return const SizedBox.shrink();
    // Vertical: quebra fixa em duas linhas, sem traço.
    final text = message.startsWith('Nenhum pacote')
        ? (stretch
            ? 'Nenhum pacote de músicas.\nCarregue nas Configurações'
            : 'Nenhum pacote de músicas. Carregue nas Configurações')
        : message;
    return Container(
      margin: EdgeInsets.symmetric(horizontal: stretch ? 8 : 16),
      padding: EdgeInsets.symmetric(
        horizontal: stretch ? 10 : 14,
        vertical: 8,
      ),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: ViceColors.sunsetOrange),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(
            Icons.info_outline,
            color: ViceColors.sunsetOrange,
            size: 20,
          ),
          const SizedBox(width: 10),
          Flexible(
            child: Text(
              text,
              textAlign: TextAlign.center,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13.5),
            ),
          ),
        ],
      ),
    );
  }
}

/// Fileira circular de estações: a última encosta na primeira e
/// arrastar nunca bate em fim. Arrastar sintoniza; tocar na
/// vizinha rola até ela. Índice da página é virtual (ver
/// `circular_index.dart`); a estação é `virtual % length`.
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
      // Sem itemCount: fileira infinita nos dois sentidos.
      physics: stations.length <= 1
          ? const NeverScrollableScrollPhysics()
          : null,
      onPageChanged: onPageChanged,
      itemBuilder: (context, virtualPage) {
        final station =
            stations[circularRealIndex(virtualPage, stations.length)];
        return GestureDetector(
          onTap: () => onStationTap(virtualPage),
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
                ? 'CARREGUE AS MÚSICAS NAS CONFIGURAÇÕES'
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

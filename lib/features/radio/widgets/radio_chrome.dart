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

class RadioHeader extends StatefulWidget {
  const RadioHeader({
    super.key,
    required this.controller,
    this.compact = false,
    this.portrait = false,
  });

  final RadioController controller;

  final bool compact;

  /// Celular em pé: título e logo menores, aviso em duas linhas.
  /// "VICE CITY, LEONIDA" vai no topo de tudo, acima da logo,
  /// do título e da engrenagem.
  final bool portrait;

  static const viceStyle = TextStyle(
    color: Colors.white,
    fontSize: 11,
    fontWeight: FontWeight.w700,
    letterSpacing: 1.4,
    shadows: [Shadow(color: Colors.black54, blurRadius: 6)],
  );

  @override
  State<RadioHeader> createState() => _RadioHeaderState();
}

class _RadioHeaderState extends State<RadioHeader> {
  /// Configurações aberta ou abrindo: toque duplo na engrenagem
  /// não empilha duas telas.
  bool _settingsOpen = false;

  RadioController get controller => widget.controller;
  bool get compact => widget.compact;
  bool get portrait => widget.portrait;

  Future<void> _openSettings() async {
    if (_settingsOpen) return;
    _settingsOpen = true;
    try {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => SettingsScreen(controller: controller),
        ),
      );
    } finally {
      _settingsOpen = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final stretchMessage = portrait && controller.errorMessage != null;
    final logoHeight = compact ? 48.0 : 80.0;
    // Compacta 48dp: alvo de toque mínimo, sem passar da altura
    // da logo (48) nem apertar o título em 360dp.
    final gearSize = compact ? 48.0 : 60.0;
    // Logo do GTA VI (transparente) no topo, sem texto.
    // cacheWidth proporcional ao tamanho na tela (teto: os
    // 1280px do arquivo): multimídia fraca não decodifica a
    // imagem inteira para mostrar 63dp.
    final logoCacheWidth =
        (logoHeight * 1280 / 972 * MediaQuery.devicePixelRatioOf(context))
            .round()
            .clamp(1, 1280);
    final logo = Image.asset(
      'assets/icon/gta_vi_logo.png',
      height: logoHeight,
      cacheWidth: logoCacheWidth,
      fit: BoxFit.contain,
      errorBuilder: (_, __, ___) => SizedBox(
        // Mesma largura da logo (1280x972): o aviso não sai do centro.
        width: logoHeight * 1280 / 972,
        height: logoHeight,
      ),
    );
    // Título igual ao da referência, traduzido: "RÁDIO" grande e
    // "O SOM DE LEONIDA" embaixo, na fonte condensada do app.
    // Sempre visível no cabeçalho, mesmo sem músicas carregadas:
    // é a marca da tela principal, acima da engrenagem.
    final titleStyle = TextStyle(
      fontFamily: 'sans-serif-condensed',
      fontSize: compact ? 32 : 48,
      fontWeight: FontWeight.w700,
      height: 0.95,
      letterSpacing: 1.6,
      color: Colors.white,
      shadows: const [Shadow(color: Colors.black54, blurRadius: 6)],
    );
    final subtitleStyle = TextStyle(
      fontFamily: 'sans-serif-condensed',
      fontSize: compact ? 12 : 16,
      fontWeight: FontWeight.w700,
      letterSpacing: 2.2,
      color: Colors.white,
      shadows: const [Shadow(color: Colors.black54, blurRadius: 6)],
    );
    final left = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        logo,
        SizedBox(width: compact ? 10 : 16),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('RÁDIO', style: titleStyle),
            Text('O SOM DE LEONIDA', style: subtitleStyle),
          ],
        ),
      ],
    );
    final gear = Semantics(
      button: true,
      label: 'Configurações',
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(4),
        child: InkWell(
          borderRadius: BorderRadius.circular(4),
          onTap: _openSettings,
          child: SizedBox(
            width: gearSize,
            height: gearSize,
            child: Icon(
              Icons.settings,
              color: Colors.black87,
              size: compact ? 24 : 32,
            ),
          ),
        ),
      ),
    );
    // Deitado e multimídia: "VICE CITY, LEONIDA" logo acima
    // da engrenagem, alinhado à direita, como era antes do
    // redesenho do título. Em pé ele vai no topo de tudo.
    final right = portrait
        ? gear
        : Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'VICE CITY, LEONIDA',
                style: RadioHeader.viceStyle,
              ),
              SizedBox(height: compact ? 4 : 8),
              gear,
            ],
          );
    // Aviso exatamente no centro da tela: reserva igual dos dois
    // lados (a maior entre bloco da esquerda e coluna da
    // direita), então
    // ele não fica puxado pra logo nem sobrepõe logo/engrenagem.
    // Com o título visível em tela estreita não sobra centro:
    // aí o aviso desce para uma linha própria, abaixo do topo.
    // Celular deitado: respiro lateral bem maior dos dois
    // lados, pra engrenagem descolar visivelmente da borda e
    // espelhar a logo. O recorte da câmera ainda empurra um
    // lado pela SafeArea, então o lado sem recorte ganha a
    // diferença. Multimídia (não compacto) segue intocada.
    final horizontalPadding = !compact ? 24.0 : portrait ? 16.0 : 48.0;
    final viewPadding = MediaQuery.viewPaddingOf(context);
    final cutoutDiff = compact && !portrait
        ? viewPadding.left - viewPadding.right
        : 0.0;
    final leftPadding =
        horizontalPadding + (cutoutDiff < 0 ? -cutoutDiff : 0.0);
    final rightPadding =
        horizontalPadding + (cutoutDiff > 0 ? cutoutDiff : 0.0);
    final titleWidth = _textWidth(context, 'RÁDIO', titleStyle);
    final subtitleWidth =
        _textWidth(context, 'O SOM DE LEONIDA', subtitleStyle);
    final leftWidth = logoHeight * 1280 / 972 +
        (compact ? 10 : 16) +
        (titleWidth > subtitleWidth ? titleWidth : subtitleWidth);
    var rightWidth = gearSize;
    if (!portrait) {
      final viceWidth = _textWidth(
        context,
        'VICE CITY, LEONIDA',
        RadioHeader.viceStyle,
      );
      if (viceWidth > rightWidth) rightWidth = viceWidth;
    }
    final side = leftWidth > rightWidth ? leftWidth : rightWidth;
    final reserve = side + (compact ? 8 : 16);
    final safeInset = compact && !portrait
        ? viewPadding.left + viewPadding.right
        : 0.0;
    final available = MediaQuery.sizeOf(context).width -
        safeInset -
        leftPadding -
        rightPadding -
        2 * reserve;
    final messageBelow =
        controller.errorMessage != null && available < 140;
    // Celular em pé com fonte grande do sistema: o bloco
    // logo+título encolhe (scaleDown) em vez de estourar a
    // linha em 360dp. Expanded (não Flexible solto): ocupa
    // toda a sobra e empurra a engrenagem pra borda direita;
    // solto, ela colava no título, quase no meio da tela.
    // Nos outros layouts segue como aprovado.
    final leftBlock = portrait
        ? Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: left,
            ),
          )
        : left;
    final row = Stack(
      alignment: Alignment.center,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            leftBlock,
            if (!portrait) const Spacer(),
            right,
          ],
        ),
        if (controller.errorMessage != null && !messageBelow)
          ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: available < 0 ? 0 : available,
            ),
            child: _HeaderMessage(
              controller: controller,
              stretch: stretchMessage,
            ),
          ),
      ],
    );
    final content = messageBelow
        ? Column(
            children: [
              row,
              const SizedBox(height: 8),
              _HeaderMessage(
                controller: controller,
                stretch: stretchMessage,
              ),
            ],
          )
        : row;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        leftPadding,
        compact ? 6 : 12,
        rightPadding,
        0,
      ),
      child: portrait
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'VICE CITY, LEONIDA',
                  textAlign: TextAlign.right,
                  style: RadioHeader.viceStyle,
                ),
                const SizedBox(height: 4),
                content,
              ],
            )
          : content,
    );
  }

  double _textWidth(BuildContext context, String text, TextStyle style) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final width = painter.width;
    painter.dispose();
    return width;
  }
}

/// Aviso curto no topo (ex.: nenhum pacote configurado), sempre
/// no centro exato da tela. Encurta a mensagem conhecida; as
/// demais vão como estão, limitadas a 3 linhas.
class _HeaderMessage extends StatelessWidget {
  const _HeaderMessage({required this.controller, this.stretch = false});

  final RadioController controller;

  /// Vertical: quebra fixa em duas linhas.
  final bool stretch;

  @override
  Widget build(BuildContext context) {
    final message = controller.errorMessage;
    if (message == null) return const SizedBox.shrink();
    final known = message.startsWith('Nenhum pacote');
    final text = known
        ? (stretch
            ? 'Nenhum pacote de músicas.\nCarregue nas Configurações'
            : 'Nenhum pacote de músicas. Carregue nas Configurações')
        : message;
    const icon = Icon(
      Icons.info_outline,
      color: ViceColors.sunsetOrange,
      size: 20,
    );
    const style = TextStyle(fontSize: 13.5);
    // Vertical: a reserva simétrica estreita a pílula; encolhe só
    // o necessário p/ manter as duas linhas, sem quebrar de novo.
    final content = stretch && known
        ? FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                icon,
                const SizedBox(width: 10),
                Text(
                  text,
                  textAlign: TextAlign.center,
                  softWrap: false,
                  style: style,
                ),
              ],
            ),
          )
        : Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              icon,
              const SizedBox(width: 10),
              Flexible(
                child: Text(
                  text,
                  textAlign: TextAlign.center,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: style,
                ),
              ),
            ],
          );
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: stretch ? 10 : 14,
        vertical: 8,
      ),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: ViceColors.sunsetOrange),
      ),
      child: content,
    );
  }
}

/// Fileira de estações com começo e fim, como no jogo.
/// Arrastar sintoniza; tocar na vizinha rola até ela.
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
      physics: stations.length <= 1
          ? const NeverScrollableScrollPhysics()
          : null,
      onPageChanged: onPageChanged,
      itemBuilder: (context, page) {
        final station = stations[page];
        final trackCount = controller.trackCountOf(station.id);
        // Mesmo padrão dos presets; o onTap vai no Semantics
        // porque o GestureDetector não gera ação acessível, e o
        // visual fica fora da árvore p/ não duplicar o rótulo.
        return Semantics(
          button: true,
          selected: station.id == current?.id,
          label: trackCount == 0
              ? '${station.name}, sem músicas'
              : station.name,
          onTap: () => onStationTap(page),
          child: ExcludeSemantics(
            child: GestureDetector(
              onTap: () => onStationTap(page),
              child: StationCard(
                station: station,
                selected: station.id == current?.id,
                trackCount: trackCount,
              ),
            ),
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
            label: 'Música anterior',
            size: skipSize,
            onPressed: controller.previous,
          ),
          SizedBox(width: spacing),
          _bigButton(
            icon: controller.isPlaying ? Icons.pause : Icons.play_arrow,
            label: controller.isPlaying ? 'Pausar' : 'Tocar',
            size: playSize,
            filled: true,
            onPressed: controller.togglePlay,
          ),
          SizedBox(width: spacing),
          _bigButton(
            icon: Icons.skip_next,
            label: 'Próxima música',
            size: skipSize,
            onPressed: controller.next,
          ),
        ],
      ),
    );
  }

  Widget _bigButton({
    required IconData icon,
    required String label,
    required double size,
    required VoidCallback onPressed,
    bool filled = false,
  }) {
    // Referência: play/pause em quadrado branco, setas soltas.
    // Rótulo acessível no mesmo padrão dos presets.
    return Semantics(
      button: true,
      label: label,
      child: Material(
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
      ),
    );
  }
}

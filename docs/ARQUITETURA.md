# Arquitetura

```
lib/
  main.dart                  # sobe player, foreground service e controller
  app.dart                   # MaterialApp e tema (sem trava de orientação)
  core/
    theme/vice_theme.dart    # cores/fontes Vice City
    layout/responsive_layout.dart # breakpoints: celular em pé/deitado, multimídia
    utils/shuffle_bag.dart   # loop embaralhado sem repetição seguida
    utils/tune_point.dart    # ponto aleatório + estação continua tocando
  domain/models/             # Station, TrackRef, AppSettings (puros)
  data/
    stations_catalog.dart    # TODAS as estações (único arquivo p/ adicionar)
    music_library.dart       # varre as músicas e organiza por estação
    package_importer.dart    # extrai o data (.tar) para dentro do app
    tar_reader.dart          # lê TAR sem compressão (arquivo de data)
    zip_stored_reader.dart   # lê ZIP sem compressão (data em ZIP)
    settings_repository.dart # persistência (shared_preferences)
  services/
    radio_controller.dart    # cérebro: sintonia, loop, memória, settings
    radio_audio_handler.dart # foreground service + notificação de mídia
    equalizer_service.dart   # equalizador do Android dentro do app
    tuning_noise.dart        # chiado contínuo durante o arrasto da fileira
  features/
    radio/                   # tela principal, layouts por breakpoint e widgets
    settings/                # tela de configurações
test/                        # shuffle, ponto aleatório, catálogo, data, layout
tools/                       # scripts p/ montar o data
```

## Decisões

- **Músicas locais, offline.** Spotify some com catálogo quando o contrato
  vence; YouTube/YouTube Music precisa de Premium e extrator quebra;
  servidor em casa exige PC ligado. Local nunca some e nunca quebra.
- **APK + data, igual aos jogos.** As músicas vão num arquivo de
  data `gta6-radio-data.tar` (TAR sem compressão, ~4 GB). Em
  Configurações, **Carregar músicas** extrai o data para o
  armazenamento interno do app, uma pasta por estação, com
  progresso, checagem de espaço e ativação só no fim — depois o
  `.tar` pode ser apagado. Nada de depender de arquivo solto.
- **Transição gapless entre músicas.** A próxima faixa da estação
  já fica enfileirada no player (`ConcatenatingAudioSource`, via
  peek do saco embaralhado): quando a atual termina, a próxima
  entra na hora, sem o delay de carregar só depois do fim. Pular
  também usa a faixa enfileirada.
- **Rádio de verdade, sem opção.** Aleatório e entrar no meio da música
  não são configurações: são a identidade. Quem quer escolher música
  usa o Spotify; quem abre este app quer sintonizar e ouvir.
- **Player separado da tela.** Foreground service (audio_service):
  home/menu da multimídia sai do app e a rádio continua; reabrir volta
  para a estação tocando, sem reiniciar.
- **Sem arte com copyright no APK.** Fundo Vice City e logos são
  desenhados em código (placeholders temáticos). Trocar por arte real
  é opcional e está documentado em `assets/stations/README.md`.

- **Multimídia e celular, layout adaptativo.** Sem trava de orientação:
  o layout é escolhido pelo tamanho disponível (`radioLayoutForSize`),
  não pelo aparelho — celular em pé, celular deitado e multimídia/tela
  larga têm arrumações próprias (`features/radio/layouts/`), reusando as
  mesmas peças e o mesmo controller. Girar o aparelho troca o layout
  sem reiniciar a rádio nem trocar a estação.

# Rádio GTA 6

Aplicativo de rádio offline desenvolvido em **Flutter**, inspirado nas estações do GTA VI, feito para a **multimídia Android do carro** e para o **celular**.

A ideia é simples: sintonizar e ouvir, igual à rádio do jogo. Nada de escolher música, nada de montar playlist, nada de depender de internet ou de catálogo de streaming que some quando os direitos vencem. As músicas ficam no aparelho, e a rádio se comporta como rádio de verdade.

## Funcionalidades

- **22 estações** inspiradas nas rádios do GTA VI, em uma fileira arrastável com a estação selecionada em destaque
- **Comportamento de rádio de verdade**: reprodução aleatória e em loop infinito dentro de cada estação, sem repetir a mesma música em seguida
- **Entra no meio da música** ao sintonizar, em ponto aleatório, igual ao jogo — e a estação continua "tocando sem você" enquanto você ouve outra
- **Chiado de sintonia** ao trocar de estação, com opção de ligar/desligar nas Configurações
- **Abre na última estação** ouvida, como rádio de carro que lembra a frequência
- **Estações ligáveis/desligáveis**: monte a fileira só com as estações que você ouve
- **Equalizador** dentro do app (graves, médios e agudos, com presets)
- **Controles na tela de bloqueio e na notificação**, com nome da música, artista e estação — passar e voltar mexem na música, não trocam de rádio
- **Toca em segundo plano**: sair para o menu da multimídia ou desligar a tela do celular não para a música
- **Layout adaptável**: multimídia em paisagem, celular em pé ou deitado, girando junto com o aparelho sem reiniciar a rádio
- **100% offline** depois de carregar as músicas: sem conta, sem internet, sem servidor

## Estações

Flash FM • Emotion 98.3 • Dirty South Classics • VCRR • Honey FM • Cocoteo FM • Radio La Ola • Vice City FM • V-Rock • The Chamber 106.6 • Gloriana Blues Radio • Leonida Jazz Radio • Kaleidoscope FM • Stockyard FM • CircoLoco Records Radio • AfroBank FM • Back Country Radio • Radio On-U • The Vault Radio • The Sniper of La Perle • Worldwide FM • Symphony FM

## Instalação

1. Baixe o APK na página de [Releases](https://github.com/obrunobsilva/gta6-radio/releases) e instale no celular ou na multimídia Android.
2. Copie o arquivo `gta6-radio-data.tar` com as músicas para o aparelho (pen drive, cabo ou cartão).
3. Abra o app, toque na engrenagem e use **Carregar músicas** para importar o arquivo. As músicas são extraídas para dentro do próprio aplicativo; depois disso, o arquivo `.tar` pode ser apagado sem a rádio parar.

> **Importante:** o pacote de músicas **não acompanha o aplicativo** e não é distribuído neste repositório. O app é só o reprodutor: você carrega o seu próprio arquivo `gta6-radio-data.tar`, montado a partir das suas músicas, com uma pasta por estação (por exemplo, `flash-fm/`, `vcrr/`, `v-rock/`), arquivos nomeados como `Artista - Musica.mp3`.

## Tecnologias

- [Flutter](https://flutter.dev) / Dart
- [just_audio](https://pub.dev/packages/just_audio) — reprodução de áudio e equalizador
- [audio_service](https://pub.dev/packages/audio_service) — reprodução em segundo plano e controles de mídia do sistema
- Gerenciamento de estado nativo do Flutter (`ChangeNotifier`), sem biblioteca de UI pronta

## Como rodar

Pré-requisito: [Flutter SDK](https://docs.flutter.dev/get-started/install) instalado (Flutter 3.27+ / Dart 3.6+).

```bash
git clone https://github.com/obrunobsilva/gta6-radio.git
cd gta6-radio
flutter pub get
flutter run
```

## Build de release

```bash
flutter build apk --release
```

O APK gerado fica em `build/app/outputs/flutter-apk/app-release.apk` e pode ser instalado direto no aparelho.

## Autor

Desenvolvido por **Bruno Silva** — Flutter Developer | AI Engineer.

- Instagram: [@obrunobsilva](https://instagram.com/obrunobsilva)
- LinkedIn: [@obrunobsilva](https://www.linkedin.com/in/obrunobsilva)

---

*Projeto pessoal, sem afiliação com a Rockstar Games. GTA e Grand Theft Auto são marcas da Take-Two Interactive.*

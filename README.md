# GTA 6 Rádio 📻🌴

Rádio do GTA VI para a **multimídia Android do carro e para o celular**: todas as estações,
cara de Vice City (pôr do sol rosa/roxo/laranja, neon, cidade desfocada),
fileira de estações arrastável com a selecionada em destaque no centro —
e comportamento de **rádio de verdade**.

> Projeto pessoal, uso próprio, sem publicação em loja.
> As músicas são **locais e offline**: nada de Spotify (catálogo some),
> nada de YouTube (Premium/extrator que quebra), nada de servidor em casa.

## Como a rádio se comporta (sem opção de desligar)

Numa rádio de verdade você não escolhe nada. Então aqui também não:

- **Loop infinito embaralhado** em cada estação, sem repetir a mesma
  música em seguida. Pode passar o dia na Flash FM que ela não para.
- **Sintonizou, entrou no meio da música**, em ponto aleatório
  (nunca o mesmo segundo, evitando os últimos ~10s). Igual ao jogo.
- **A estação continua tocando sem você**: saiu e voltou, ela andou
  pelo tempo que você ficou fora.
- Aleatório e começar no meio **não são configurações** — são a
  identidade do app.

## Estações

Todas, o mais autêntico possível (catálogo em
`lib/data/stations_catalog.dart` — adicionar estação nova é uma entrada
nesse arquivo):

Flash FM • Emotion 98.3 • Dirty South Classics • VCRR • Honey FM •
Cocoteo FM • Radio La Ola • Vice City FM • V-Rock • The Chamber 106.6 •
Gloriana Blues Radio • Leonida Jazz Radio • Kaleidoscope FM •
Stockyard FM • CircoLoco Records Radio • AfroBank FM •
Back Country Radio • Radio On-U • The Vault Radio (secreta) •
The Sniper of La Perle (secreta) • Worldwide FM • Symphony FM

22 estações, todas de música (as talk The Wipe e WKTT foram removidas
a pedido do Bruno; DJ Stevie J e Bodega the DJ são programas de mix
dentro da VCRR, então as músicas deles ficam na pasta `vcrr/`).

Logos por enquanto são placeholders temáticos desenhados no app.
Para usar os logos reais: `assets/stations/README.md`.

## O arquivo de data (APK + data, igual aos jogos)

O app é leve (~30–50 MB). As músicas moram num arquivo de data
separado, o **`gta6-radio-data.tar`** (TAR sem compressão, uma
pasta por estação), importado **uma única vez**:

- **Recomendado — Carregar músicas:** nas Configurações, o botão
  **Carregar músicas** extrai as músicas para o armazenamento
  interno do próprio aplicativo, uma pasta por estação. Depois
  disso o arquivo `.tar` pode ser apagado sem a rádio parar —
  nada de depender de arquivo solto que alguém exclui por engano.
  A tela mostra o tamanho guardado e tem **Substituir** e
  **Remover**. A extração confere o espaço livre antes, mostra
  progresso e só ativa no fim: interromper no meio não quebra
  nada e o data anterior continua valendo.
- A tela de configurações tem só esse fluxo: **Carregar
  músicas**, estado do pacote (tamanho, estações e músicas),
  **Substituir** e **Remover**.

Estrutura (o nome da pasta é o id da estação):

```
gta6-radio-data.tar  (ou pasta)
├── flash-fm/
│   ├── Artista - Musica.mp3
│   └── ...
├── emotion-98-3/
├── dirty-south-classics/
├── vcrr/
├── honey-fm/
├── cocoteo-fm/
├── radio-la-ola/
├── vice-city-fm/
├── v-rock/
├── the-chamber-106-6/
├── gloriana-blues/
├── leonida-jazz-radio/
├── kaleidoscope-fm/
├── stockyard-fm/
├── circoloco-records-radio/
├── afrobank-fm/
├── back-country-radio/
├── radio-on-u/
├── the-vault/
├── the-sniper-of-la-perle/
├── worldwide-fm/
└── symphony-fm/
```

Formatos aceitos: `.mp3` `.m4a` `.aac` `.ogg` `.flac` `.wav`.
Nomeação livre — `Artista - Musica.mp3` vira o título na tela
(numeração inicial tipo `01 - ` é removida automaticamente).

**Tamanho de referência:** ~792 músicas a 192 kbps ≈ **4 GB**
(192 kbps no carro soa igual a 320; 128 já perde qualidade perceptível).

### Baixar as músicas em lote (lista pronta)

A lista completa por estação está em [`docs/MUSICAS.md`](docs/MUSICAS.md)
(832 músicas nas 22 estações; dados em `tools/musicas.json`).
Para baixar tudo como MP3 192 kbps, já nas pastas certas:

```powershell
# Windows: instalar uma vez, fechar e reabrir o PowerShell
winget install yt-dlp.yt-dlp
winget install Gyan.FFmpeg
# na pasta do projeto:
.\tools\baixar-musicas.ps1 -Destino "D:\musicas-gta6"
```

O script pula o que já existe (pode interromper e rodar de novo) e
anota falhas em `baixar-musicas-falhas.log` para baixar na mão.
Uma estação só: `-Estacao flash-fm`. Linux/macOS:
`./tools/baixar-musicas.sh musicas-gta6`.

### Montar o arquivo de data (.tar)

MP3 já é comprimido, então o data é TAR **sem compressão** —
só junta as pastas num arquivo só. Use os scripts prontos
(o Windows já traz o `tar`, não precisa instalar nada):

```powershell
# Windows (PowerShell)
.\tools\montar-pacote.ps1 -PastaMusicas "D:\musicas-gta6" -Saida "D:\gta6-radio-data.tar"
```

```bash
# Linux/macOS
./tools/montar-pacote.sh /caminho/musicas-gta6 gta6-radio-data.tar
```

Manual: `tar -cf gta6-radio-data.tar -C musicas-gta6 flash-fm vcrr ...`
Nomes com acento vão em UTF-8 e o app lê normalmente.

### Carregar na multimídia

1. Copie o `gta6-radio-data.tar` para a multimídia/celular
   (pen drive, cabo ou cartão — uma vez só). Confira se há
   ~4 GB livres: as músicas vão morar dentro do app.
2. Abra o app → engrenagem → **Carregar músicas** → escolha o
   arquivo `.tar` e confirme. O app pede permissão de acesso
   aos arquivos e de notificação (mídia em segundo plano) —
   aceite as duas. A barra mostra a extração; pode cancelar
   no meio sem quebrar nada.
3. Pronto: as músicas ficam extraídas dentro do aplicativo e
   o arquivo `.tar` pode ser apagado. A rádio toca offline,
   sem internet, sem depender de ninguém.

## Configurações (dentro do app)

- **Músicas:** botão **Carregar músicas** (arquivo de data
  `.tar` extraído para dentro do app), estado do pacote,
  substituir e remover.
- **Estações:** ligar/desligar estações da fileira.
- **Som:** volume é do dispositivo, o app sempre abre na última estação
  e a troca de estação tem chiado de sintonia pré-gerado (leve, sem
  síntese ao vivo).
- **Equalizador:** graves/médios/agudos + presets (Carro, Graves fortes,
  Voz clara, Plano), usando o motor de áudio do Android, sem sair do app.

## Multimídia e celular / navegação

O app funciona nos dois, com layout que se adapta ao espaço —
sem trava de orientação: no celular a tela gira junto com o aparelho
e a arrumação muda na hora, sem reiniciar a rádio.

- **Multimídia / tela larga (paisagem):** fileira de estações em
  destaque com vizinhas visíveis, nome/música embaixo e controles
  bem grandes para usar dirigindo. Configurações centradas com
  largura máxima e estações em duas colunas.
- **Celular em pé (vertical):** estação selecionada grande no centro,
  fileira rolável com cartão largo (vizinhas espiando nas bordas),
  nome/música e controles empilhados embaixo, alvos de polegar.
  Configurações em lista vertical.
- **Celular deitado (horizontal):** meio-termo — fileira de estações
  de um lado, tocando agora + controles do outro, aproveitando a
  largura sem apertar a altura curta.

Navegação (igual nos dois):

- Tela principal **sem botão de voltar** desenhado: ela é a tela inicial.
- **Voltar físico** nas configurações retorna para a rádio; na tela
  principal não fecha a música.
- **Home/menu** sai do app e a rádio **continua tocando** em segundo
  plano (foreground service + notificação de mídia). Reabrir volta
  para a estação que está tocando, sem reiniciar.

## Build e instalação

Pré-requisitos: Flutter 3.27+ / Dart 3.6+.

```bash
flutter pub get
flutter analyze
flutter test
flutter build apk --release
# APK em build/app/outputs/flutter-apk/app-release.apk
```

Instale o APK na multimídia ou no celular (pen drive/ADB), copie o
`gta6-radio-data.tar`, carregue nas configurações e sintonize. 🌴

> Se o `flutter build` reclamar de arquivos de plataforma faltando
> (scaffold manual), rode `flutter create . --platforms=android`
> uma vez na raiz — ele regenera o que falta sem tocar no `lib/`.

## Estrutura do código

Arquitetura modular e separada — detalhes em
[`docs/ARQUITETURA.md`](docs/ARQUITETURA.md):

- `lib/core/` tema Vice City, breakpoints de layout responsivo (celular em pé/deitado, multimídia) + utilidades puras (shuffle, ponto aleatório)
- `lib/domain/` modelos puros (estação, música, configurações)
- `lib/data/` catálogo de estações, biblioteca de músicas, leitor ZIP, persistência
- `lib/services/` controller da rádio, foreground service, equalizador, chiado
- `lib/features/` telas (rádio e configurações) e widgets
- `test/` testes do shuffle, ponto aleatório, catálogo, leitor ZIP e escolha de layout por tamanho de tela

## Pendências conhecidas

- [ ] Logos reais das estações (placeholders temáticos por enquanto)
- [ ] Fonte display "vibe GTA" (sistema por enquanto; ver `vice_theme.dart`)
- [ ] Montar o data com as músicas, carregar e testar na multimídia de verdade
- [x] Ícone do app no estilo do logo do GTA VI (GTA branco, VI com pôr do sol
  Vice City e palmeiras, RÁDIO abaixo) — adaptativo + legados em todas as
  densidades, fonte 1024 em `assets/icon/`. Os PNGs não vão pelo conector do
  GitHub (só texto); para regenerar todos os tamanhos no PC:
  `pip install Pillow` e `python tools/gerar-icone.py`

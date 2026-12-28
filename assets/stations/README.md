# Logos das estações

Por enquanto o app desenha **placeholders temáticos** (nome estilizado +
cores próprias de cada estação). Nenhum logo com copyright vai no APK.

Para usar o logo real de uma estação:

1. Coloque o PNG nesta pasta com o nome do id da estação:
   `flash-fm.png`, `emotion-98-3.png`, `dirty-south-classics.png` etc.
   (lista completa de ids em `lib/data/stations_catalog.dart`).
2. No catálogo, preencha `logoAsset: 'assets/stations/flash-fm.png'`
   na estação correspondente.
3. Recompile. Se o arquivo faltar, o app volta pro placeholder sozinho.

Uso pessoal, no seu carro, sem publicar em loja: tranquilo.
Se um dia for publicar/vender, redesenhar tudo do zero.

#!/usr/bin/env bash
# Monta o radios.zip SEM compressão (stored) a partir da pasta de músicas.
# Uso: ./tools/montar-pacote.sh /caminho/musicas-gta6 [radios.zip]
set -euo pipefail

PASTA="${1:?Informe a pasta de músicas}"
SAIDA="${2:-radios.zip}"

cd "$PASTA"
# -0 = sem compressão (stored). MP3 já é comprimido: o ZIP só junta tudo
# num arquivo só, e o app lê de dentro sem descompactar.
zip -0 -r "$SAIDA" \
  flash-fm emotion-98-3 dirty-south-classics vcrr honey-fm cocoteo-fm \
  radio-la-ola vice-city-fm v-rock the-chamber-106-6 gloriana-blues \
  leonida-jazz-radio kaleidoscope-fm stockyard-fm circoloco-records-radio \
  afrobank-fm back-country-radio radio-on-u the-vault \
  the-sniper-of-la-perle worldwide-fm symphony-fm dj-stevie-j bodega-the-dj
echo "Pronto: $SAIDA (copie para a multimídia e aponte em Configurações)"

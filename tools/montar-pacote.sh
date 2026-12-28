#!/usr/bin/env bash
# Monta o arquivo de data gta6-radio-data.tar (TAR sem compressão,
# uma pasta por estação) a partir da pasta de músicas.
# Uso: ./montar-pacote.sh /caminho/musicas-gta6 [gta6-radio-data.tar]
set -euo pipefail

PASTA="${1:?Informe a pasta de músicas}"
SAIDA="${2:-gta6-radio-data.tar}"

ESTACOES=(
  flash-fm emotion-98-3 dirty-south-classics vcrr honey-fm cocoteo-fm
  radio-la-ola vice-city-fm v-rock the-chamber-106-6 gloriana-blues
  leonida-jazz-radio kaleidoscope-fm stockyard-fm circoloco-records-radio
  afrobank-fm back-country-radio radio-on-u the-vault
  the-sniper-of-la-perle worldwide-fm symphony-fm
)
PRESENTES=()
for estacao in "${ESTACOES[@]}"; do
  if [ -d "$PASTA/$estacao" ]; then
    PRESENTES+=("$estacao")
  else
    echo "Aviso: estação sem pasta, fica fora do data: $estacao" >&2
  fi
done
if [ "${#PRESENTES[@]}" -eq 0 ]; then
  echo "Nenhuma pasta de estação encontrada em $PASTA" >&2
  exit 1
fi

# TAR já é sem compressão: só junta as pastas num arquivo de data só.
# No app, "Carregar músicas" extrai as músicas para dentro dele.
SAIDA_ABSOLUTA="$(cd "$(dirname "$SAIDA")" && pwd)/$(basename "$SAIDA")"
tar -cf "$SAIDA_ABSOLUTA" -C "$PASTA" "${PRESENTES[@]}"
echo "Pronto: $SAIDA_ABSOLUTA"
echo "Copie para a multimídia/celular e use Configurações > Carregar músicas."
echo "Depois de importar, o arquivo .tar pode ser apagado."

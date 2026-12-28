# Monta o radios.zip SEM compressao (stored) a partir da pasta de musicas.
# Uso (PowerShell, na pasta do projeto):
#   .\tools\montar-pacote.ps1 -PastaMusicas "D:\musicas-gta6" -Saida "D:\radios.zip"
# Requer 7-Zip instalado (https://www.7-zip.org).
param(
    [Parameter(Mandatory = $true)][string]$PastaMusicas,
    [string]$Saida = "radios.zip"
)

$sevenZip = "C:\Program Files\7-Zip\7z.exe"
if (-not (Test-Path $sevenZip)) {
    Write-Error "7-Zip nao encontrado em $sevenZip. Instale de https://www.7-zip.org"
    exit 1
}
if (-not (Test-Path $PastaMusicas)) {
    Write-Error "Pasta nao encontrada: $PastaMusicas"
    exit 1
}

# -mx=0 = sem compressao (stored). MP3 ja e comprimido: zipar so junta
# tudo num arquivo so, e o app le de dentro sem descompactar.
Push-Location $PastaMusicas
try {
    & $sevenZip a -tzip -mx=0 $Saida "flash-fm" "emotion-98-3" "dirty-south-classics" `
        "vcrr" "honey-fm" "cocoteo-fm" "radio-la-ola" "vice-city-fm" "v-rock" `
        "the-chamber-106-6" "gloriana-blues" "leonida-jazz-radio" "kaleidoscope-fm" `
        "stockyard-fm" "circoloco-records-radio" "afrobank-fm" "back-country-radio" `
        "radio-on-u" "the-vault" "the-sniper-of-la-perle" "worldwide-fm" `
        "symphony-fm" "dj-stevie-j" "bodega-the-dj"
    Write-Host "Pronto: $Saida (copie para a multimidia e aponte em Configuracoes)"
}
finally {
    Pop-Location
}

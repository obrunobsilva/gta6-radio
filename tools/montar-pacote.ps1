# Monta o arquivo de data gta6-radio-data.tar (TAR sem compressao,
# uma pasta por estacao) a partir da pasta de musicas.
# Uso (PowerShell, na pasta do kit):
#   .\montar-pacote.ps1 -PastaMusicas "D:\musicas-gta6" -Saida "D:\gta6-radio-data.tar"
# Usa o tar que ja vem no Windows 10/11; nao precisa instalar nada.
param(
    [Parameter(Mandatory = $true)][string]$PastaMusicas,
    [string]$Saida = "gta6-radio-data.tar"
)

if (-not (Test-Path $PastaMusicas)) {
    Write-Error "Pasta nao encontrada: $PastaMusicas"
    exit 1
}

$estacoes = @(
    "flash-fm", "emotion-98-3", "dirty-south-classics", "vcrr",
    "honey-fm", "cocoteo-fm", "radio-la-ola", "vice-city-fm", "v-rock",
    "the-chamber-106-6", "gloriana-blues", "leonida-jazz-radio",
    "kaleidoscope-fm", "stockyard-fm", "circoloco-records-radio",
    "afrobank-fm", "back-country-radio", "radio-on-u", "the-vault",
    "the-sniper-of-la-perle", "worldwide-fm", "symphony-fm"
)
$presentes = $estacoes | Where-Object {
    Test-Path (Join-Path $PastaMusicas $_)
}
$faltando = $estacoes | Where-Object { $presentes -notcontains $_ }
if ($faltando) {
    Write-Warning "Estacoes sem pasta (ficam fora do data): $($faltando -join ', ')"
}
if (-not $presentes) {
    Write-Error "Nenhuma pasta de estacao encontrada em $PastaMusicas"
    exit 1
}

# Caminho absoluto: o -C muda a pasta de trabalho do tar.
$saidaAbsoluta = [System.IO.Path]::GetFullPath(
    (Join-Path (Get-Location) $Saida)
)
# TAR ja e sem compressao: so junta as pastas num arquivo de data so.
# No app, "Carregar músicas" extrai as musicas para dentro dele.
& tar -cf $saidaAbsoluta -C $PastaMusicas @presentes
if ($LASTEXITCODE -ne 0) {
    Write-Error "tar falhou (codigo $LASTEXITCODE)"
    exit 1
}
Write-Host "Pronto: $saidaAbsoluta"
Write-Host "Copie para a multimidia/celular e use Configuracoes > Carregar músicas."
Write-Host "Depois de importar, o arquivo .tar pode ser apagado."

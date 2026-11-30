<#
.SYNOPSIS
    Fixa uma versão do projeto: grava no install.ps1 o repositório, a tag e o SHA-256 do script principal.
.DESCRIPTION
    Rode SEMPRE que o Invoke-Win11CeleronStudy.ps1 mudar, antes do commit e da tag. O install.ps1 só executa o
    script se o SHA-256 baixado bater com o que está gravado nele; esta ferramenta mantém os dois em sincronia.

    Passos de um lançamento (exemplo v1.1.0):
        1. Edite o Invoke-Win11CeleronStudy.ps1 (UTF-8 com BOM + CRLF) e teste.
        2. .\tools\Update-Pin.ps1 -Tag v1.1.0 [-Repo usuario/repositorio]
        3. git add -A ; git commit -m "release: v1.1.0"
        4. git tag -a v1.1.0 -m "v1.1.0"
        5. git push origin main --follow-tags

    A tag precisa ficar no MESMO commit que contém o install.ps1 atualizado, e precisa ser enviada ao GitHub:
    o install.ps1 baixa o script dessa tag.
.PARAMETER Tag
    Nome da versão, no formato vX.Y.Z.
.PARAMETER Repo
    Repositório no formato usuario/repositorio. Se omitido, mantém o que já está gravado.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidatePattern('^v\d+\.\d+\.\d+$')][string]$Tag,
    [ValidatePattern('^[A-Za-z0-9._-]+/[A-Za-z0-9._-]+$')][string]$Repo
)
$ErrorActionPreference = 'Stop'

$root      = Split-Path -Parent $PSScriptRoot
$mainPath  = Join-Path $root 'Invoke-Win11CeleronStudy.ps1'
$installer = Join-Path $root 'install.ps1'
$readme    = Join-Path $root 'README.md'
$utf8NoBom = New-Object System.Text.UTF8Encoding($false)

# O hash vale para os bytes exatos que o GitHub vai servir: o .gitattributes marca *.ps1 como "-text" (sem conversão)
$bytes = [IO.File]::ReadAllBytes($mainPath)
if ($bytes.Length -lt 3 -or $bytes[0] -ne 0xEF -or $bytes[1] -ne 0xBB -or $bytes[2] -ne 0xBF) {
    throw 'Invoke-Win11CeleronStudy.ps1 precisa estar em UTF-8 com BOM (o Windows PowerShell 5.1 lê o arquivo errado sem ele).'
}
$bareLf = 0
for ($i = 0; $i -lt $bytes.Length; $i++) { if ($bytes[$i] -eq 0x0A -and ($i -eq 0 -or $bytes[$i - 1] -ne 0x0D)) { $bareLf++ } }
if ($bareLf -gt 0) { throw "Invoke-Win11CeleronStudy.ps1 tem $bareLf quebra(s) de linha só com LF: converta tudo para CRLF." }
$sha = (Get-FileHash -LiteralPath $mainPath -Algorithm SHA256).Hash

# Troca o valor de uma linha "$Nome = '...'" do install.ps1 (mantém a indentação e o alinhamento)
function Set-PinLine ([string]$Text, [string]$Name, [string]$Value) {
    $m = [regex]::Match($Text, "(?m)^(\s*\`$$Name\s*=\s*)'[^']*'")
    if (-not $m.Success) { throw "Linha `$$Name não encontrada em install.ps1." }
    return $Text.Remove($m.Index, $m.Length).Insert($m.Index, $m.Groups[1].Value + "'$Value'")
}

# Atualiza os endereços raw.githubusercontent.com/<usuario>/<repo>/<ref>/install.ps1 (main continua main)
function Update-Urls ([string]$Text, [string]$NewRepo, [string]$NewTag) {
    $pattern = 'raw\.githubusercontent\.com/([^/\s)''"]+)/([^/\s)''"]+)/(main|v\d+\.\d+\.\d+)/install\.ps1'
    $found = [regex]::Matches($Text, $pattern)
    for ($i = $found.Count - 1; $i -ge 0; $i--) {
        $m = $found[$i]
        $ref = if ($m.Groups[3].Value -eq 'main') { 'main' } else { $NewTag }
        $new = "raw.githubusercontent.com/$NewRepo/$ref/install.ps1"
        $Text = $Text.Remove($m.Index, $m.Length).Insert($m.Index, $new)
    }
    return $Text
}

$inst = [IO.File]::ReadAllText($installer, $utf8NoBom)
if (-not $Repo) {
    $m = [regex]::Match($inst, "(?m)^\s*\`$GitHubRepo\s*=\s*'([^']*)'")
    if (-not $m.Success) { throw 'Linha $GitHubRepo não encontrada em install.ps1.' }
    $Repo = $m.Groups[1].Value
}
$inst = Set-PinLine $inst 'GitHubRepo'   $Repo
$inst = Set-PinLine $inst 'PinnedRef'    $Tag
$inst = Set-PinLine $inst 'ScriptSha256' $sha
$inst = Update-Urls $inst $Repo $Tag
[IO.File]::WriteAllText($installer, $inst, $utf8NoBom)

if (Test-Path -LiteralPath $readme) {
    $txt = [IO.File]::ReadAllText($readme, $utf8NoBom)
    [IO.File]::WriteAllText($readme, (Update-Urls $txt $Repo $Tag), $utf8NoBom)
}

Write-Host "Repositório : $Repo"
Write-Host "Versão      : $Tag"
Write-Host "SHA-256     : $sha"
Write-Host ''
Write-Host 'Próximos passos:'
Write-Host "  git add -A ; git commit -m `"release: $Tag`""
Write-Host "  git tag -a $Tag -m `"$Tag`""
Write-Host '  git push origin main --follow-tags'

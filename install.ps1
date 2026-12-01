<#
.SYNOPSIS
    Instalador de uma linha do Win11 Celeron Study (otimizador do Windows 11 para PCs fracos de estudo).
.DESCRIPTION
    Pensado para rodar direto da internet:

        irm https://raw.githubusercontent.com/the-john-anderson/otimizador-windows11/main/install.ps1 | iex

    O que ele faz, nesta ordem:
      1. Confere o ambiente (Windows 11, PowerShell sem modo restrito, espaço em disco, bateria).
      2. Mostra um resumo do que será alterado e pede confirmação (pule com -Yes).
      3. Pede elevação (UAC) e abre o Windows PowerShell 5.1 de 64 bits como administrador.
      4. Baixa o Invoke-Win11CeleronStudy.ps1 da versão fixada, numa pasta protegida (só admin escreve).
      5. Confere o SHA-256 do arquivo contra o valor gravado neste instalador. Se não bater, NADA é executado.
      6. Executa o script e apaga a pasta temporária.

    Para passar opções, use o formato abaixo (com "irm | iex" não dá para passar parâmetros):

        & ([scriptblock]::Create((irm https://raw.githubusercontent.com/the-john-anderson/otimizador-windows11/main/install.ps1))) -Yes -NoReboot

    Este arquivo é UTF-8 SEM BOM de propósito: com BOM, "irm | iex" falha no Windows PowerShell 5.1.
    Os valores $GitHubRepo, $PinnedRef e $ScriptSha256 são atualizados por tools/Update-Pin.ps1 a cada versão.
.PARAMETER Yes
    Não pede confirmação (para automação).
.PARAMETER NoReboot
    Não reinicia o PC ao final (você precisará reiniciar manualmente).
.PARAMETER NonInteractive
    Não pausa o console em nenhum momento (exige -Yes).
.PARAMETER DownloadOnly
    Só baixa e confere o script na pasta atual, sem executar nada, para você ler antes de rodar.
.PARAMETER BaseUrl
    Troca a origem dos arquivos (fork ou testes). O SHA-256 gravado neste instalador continua valendo.
.PARAMETER Elevated
    Uso interno: marca a segunda etapa, já como administrador.
#>
[CmdletBinding()]
param(
    [switch]$Yes,
    [switch]$NoReboot,
    [switch]$NonInteractive,
    [switch]$DownloadOnly,
    [string]$BaseUrl,
    [switch]$Elevated
)

# Tudo roda dentro de um bloco próprio: nada fica na sua sessão do PowerShell e nenhum "exit" fecha o seu terminal.
& {
    $ErrorActionPreference = 'Stop'
    $ProgressPreference    = 'SilentlyContinue'

    # --- Versão fixada (não edite à mão: use tools/Update-Pin.ps1) ---------------------------------------------
    $GitHubRepo   = 'the-john-anderson/otimizador-windows11'
    $PinnedRef    = 'v1.0.0'
    $ScriptSha256 = '790D9D2E3684C6197632FA6A88D815CD37A2314AF33E103DC88227D1CC61DCA8'
    $ScriptName   = 'Invoke-Win11CeleronStudy.ps1'
    # -----------------------------------------------------------------------------------------------------------

    function Write-Info ([string]$Text)  { Write-Host $Text -ForegroundColor Gray }
    function Write-Ok   ([string]$Text)  { Write-Host $Text -ForegroundColor Green }
    function Write-Warn ([string]$Text)  { Write-Host "AVISO: $Text" -ForegroundColor Yellow }

    function Test-IsAdmin {
        $id = [Security.Principal.WindowsIdentity]::GetCurrent()
        return ([Security.Principal.WindowsPrincipal]$id).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    }

    function Test-Environment {
        if (($PSVersionTable.PSVersion.Major -ge 6) -and -not $IsWindows) {
            throw 'Este instalador só funciona no Windows 11.'
        }
        # Controle Inteligente de Aplicativos / App Control deixam o PowerShell em modo restrito: não dá para aplicar nada
        if ($ExecutionContext.SessionState.LanguageMode -ne 'FullLanguage') {
            throw ('O PowerShell está em modo restrito (Controle Inteligente de Aplicativos ou App Control). ' +
                   'Nada foi alterado. Veja a seção "Solução de problemas" do README.')
        }
        $os    = Get-CimInstance -ClassName Win32_OperatingSystem
        $build = [int]$os.BuildNumber
        if ($build -lt 22000) {
            Write-Warn "Windows com build $build detectado (este projeto é para Windows 11, build 22000 ou maior). Parte dos ajustes não terá efeito."
        }
        $drive = New-Object System.IO.DriveInfo ($env:SystemDrive)
        $freeGB = [math]::Round($drive.AvailableFreeSpace / 1GB, 1)
        if ($freeGB -lt 8) {
            Write-Warn "Só há $freeGB GB livres em $($env:SystemDrive). O Windows Update e a limpeza precisam de espaço: libere pelo menos 8 GB antes de continuar."
        }
        $battery = @(Get-CimInstance -ClassName Win32_Battery -ErrorAction SilentlyContinue | Select-Object -First 1)
        if ($battery.Count -gt 0 -and $battery[0].BatteryStatus -eq 1) {
            Write-Warn 'O notebook está na bateria. Ligue na tomada: o processo é longo e uma queda de energia no meio de atualizações pode danificar o Windows.'
        }
    }

    function Show-Summary {
        Write-Host ''
        Write-Host ('=' * 72) -ForegroundColor DarkCyan
        Write-Host " Win11 Celeron Study $PinnedRef" -ForegroundColor Cyan
        Write-Host ('=' * 72) -ForegroundColor DarkCyan
        Write-Host @'
Este instalador vai, neste computador:
  1. Criar um ponto de restauração e um backup (dá para desfazer depois).
  2. Remover apps pré-instalados desnecessários (Xbox, Copilot, Teams, Clima, Notícias, jogos etc.).
  3. Desligar telemetria, anúncios, sugestões, IA (Copilot/Recall) e localização; limpar a tela de bloqueio e remover o ícone de Multitarefa da barra.
  4. Deixar o Microsoft Edge minimalista, com uBlock Origin Lite e DNS seguro (Cloudflare).
  5. Desativar serviços e tarefas de segundo plano desnecessários e ajustar energia e efeitos visuais.
  6. Atualizar os aplicativos (winget) e o Windows (Windows Update).
  7. Limpar componentes antigos do Windows e REINICIAR o PC ao final (aviso de 30 segundos). Se o Windows Update exigir reinicialização, a limpeza final (DISM) termina sozinha no próximo boot.

NÃO é mexido: Windows Defender, Windows Update, Loja, Calculadora, Fotos, Bloco de Notas, Paint,
Ferramenta de Captura, câmera, microfone, áudio, Bluetooth, impressão e conta Microsoft/Office.

Efeitos que você vai notar: notificações do Windows desligadas, localização desligada (o fuso horário
automático deixa de funcionar) e busca do Windows desativada.

Duração: de 30 a 90 minutos em PC fraco. Deixe na tomada e salve seus arquivos antes de continuar.
'@
        Write-Host ''
    }

    function Confirm-Start {
        if ($Yes) { return $true }
        if ($NonInteractive -or -not [Environment]::UserInteractive) {
            throw 'Sem terminal interativo para confirmar. Rode de novo com -Yes para aceitar.'
        }
        $answer = Read-Host 'Digite S para continuar (qualquer outra resposta cancela)'
        return [bool]($answer -match '^\s*(s|sim|y|yes)\s*$')
    }

    function Enable-Download {
        # Windows PowerShell 5.1 pode vir sem TLS 1.2; o proxy do Windows passa a usar as credenciais atuais
        [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
        try { [Net.WebRequest]::DefaultWebProxy.Credentials = [Net.CredentialCache]::DefaultNetworkCredentials } catch { }
    }

    function Get-RemoteFile ([string]$Url, [string]$Path) {
        $lastError = $null
        for ($try = 1; $try -le 3; $try++) {
            try {
                Invoke-WebRequest -UseBasicParsing -Uri $Url -OutFile $Path -TimeoutSec 120
                return
            } catch {
                $lastError = $_.Exception.Message
                if ($try -lt 3) { Start-Sleep -Seconds (2 * $try) }
            }
        }
        throw "Não foi possível baixar $Url ($lastError). Confira a internet, o proxy e se o endereço existe."
    }

    function Assert-Hash ([string]$Path) {
        $actual = (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash
        if ($actual -ne $ScriptSha256) {
            Remove-Item -LiteralPath $Path -Force -ErrorAction SilentlyContinue
            throw ("SHA-256 do script baixado diferente do esperado. NADA foi executado.`n" +
                   "  esperado: $ScriptSha256`n  recebido: $actual")
        }
    }

    function Get-BaseUrl {
        if ($BaseUrl) { return $BaseUrl.TrimEnd('/') }
        if ($GitHubRepo -like 'SEU_*' -or $ScriptSha256 -match '^0+$') {
            throw 'Este instalador ainda não foi configurado para um repositório (rode tools/Update-Pin.ps1 antes de publicar).'
        }
        return "https://raw.githubusercontent.com/$GitHubRepo/$PinnedRef"
    }

    # Etapa 1 (sem privilégios): confere, resume, confirma e abre a etapa 2 como administrador
    function Invoke-Stage1 ([string]$Base) {
        Test-Environment
        Show-Summary

        if ($DownloadOnly) {
            Enable-Download
            $dest = Join-Path (Get-Location).Path $ScriptName
            $tmp  = "$dest.tmp"
            try {
                Get-RemoteFile "$Base/$ScriptName" $tmp
                Assert-Hash $tmp
                Move-Item -LiteralPath $tmp -Destination $dest -Force
            } finally {
                if (Test-Path -LiteralPath $tmp) { Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue }
            }
            Write-Ok "Script baixado e conferido (SHA-256 ok): $dest"
            Write-Info 'Leia o arquivo e, se concordar, execute:'
            Write-Info "  powershell.exe -NoProfile -ExecutionPolicy Bypass -File `"$dest`""
            return
        }

        if (-not (Confirm-Start)) { Write-Info 'Cancelado. Nada foi alterado.'; return }

        # Sempre Windows PowerShell 5.1 de 64 bits (Appx, MMAgent e o registro de 64 bits não funcionam direito em pwsh 7/32 bits)
        $isWow64 = [Environment]::Is64BitOperatingSystem -and -not [Environment]::Is64BitProcess
        $isCore  = $PSVersionTable.PSEdition -eq 'Core'
        if ((Test-IsAdmin) -and -not $isWow64 -and -not $isCore) {
            Invoke-Stage2 $Base
            return
        }

        $psDir = if ($isWow64) { 'Sysnative' } else { 'System32' }
        $psExe = Join-Path $env:SystemRoot "$psDir\WindowsPowerShell\v1.0\powershell.exe"

        if ($PSCommandPath) {
            # Rodando de um arquivo local: a etapa 2 usa o mesmo arquivo (sem aspas simples extras que -File não remove)
            $fileFlags = '-Elevated -Yes'
            if ($NoReboot)       { $fileFlags += ' -NoReboot' }
            if ($NonInteractive) { $fileFlags += ' -NonInteractive' }
            if ($BaseUrl)        { $fileFlags += ' -BaseUrl "' + $BaseUrl.Replace('"', '\"') + '"' }
            $argLine = "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`" $fileFlags"
        } else {
            # Rodando por "irm | iex": a etapa 2 baixa este instalador de novo, da mesma versão fixada
            $encFlags = '-Elevated -Yes'
            if ($NoReboot)       { $encFlags += ' -NoReboot' }
            if ($NonInteractive) { $encFlags += ' -NonInteractive' }
            if ($BaseUrl)        { $encFlags += " -BaseUrl '" + $BaseUrl.Replace("'", "''") + "'" }
            $safeBase = $Base.Replace("'", "''")
            $cmd = "[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12; " +
                   "`$wc = New-Object Net.WebClient; `$wc.Encoding = [Text.Encoding]::UTF8; " +
                   "try { `$wc.Proxy.Credentials = [Net.CredentialCache]::DefaultNetworkCredentials } catch { }; " +
                   "& ([scriptblock]::Create(`$wc.DownloadString('$safeBase/install.ps1'))) $encFlags"
            $b64 = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($cmd))
            $argLine = "-NoProfile -ExecutionPolicy Bypass -EncodedCommand $b64"
        }

        $start = @{ FilePath = $psExe; ArgumentList = $argLine; PassThru = $true }
        if (Test-IsAdmin) { $start.NoNewWindow = $true } else {
            $start.Verb = 'RunAs'
            Write-Info 'Vai aparecer o aviso de permissão do Windows (UAC). Aceite para continuar; o processo continua na janela de administrador.'
        }
        try {
            $proc = Start-Process @start
        } catch {
            throw 'Permissão de administrador (UAC) cancelada ou negada. Nada foi alterado.'
        }
        $null = $proc.Handle
        $proc.WaitForExit()
        if ($null -ne $proc.ExitCode -and $proc.ExitCode -ne 0) { Write-Warn "A etapa de administrador terminou com código $($proc.ExitCode). Veja as mensagens na janela dela." }
    }

    # Etapa 2 (administrador, Windows PowerShell 5.1 de 64 bits): baixa, confere o hash e executa
    function Invoke-Stage2 ([string]$Base) {
        if (-not (Test-IsAdmin)) { throw 'A etapa 2 precisa de administrador.' }
        Enable-Download

        # Pasta com nome aleatório, criada já protegida: só Administradores e SYSTEM escrevem, então ninguém
        # troca o script entre a conferência do hash e a execução como administrador.
        $work = Join-Path $env:ProgramData ('Win11CeleronStudy-instalador-' + [guid]::NewGuid().ToString('N').Substring(0, 12))
        $acl  = New-Object System.Security.AccessControl.DirectorySecurity
        $acl.SetSecurityDescriptorSddlForm('O:BAG:BAD:PAI(A;OICI;FA;;;SY)(A;OICI;FA;;;BA)(A;OICI;0x1200a9;;;BU)(A;OICI;0x1200a9;;;OW)')
        [void][System.IO.Directory]::CreateDirectory($work, $acl)
        try {
            $dest = Join-Path $work $ScriptName
            Write-Info "Baixando $ScriptName ($PinnedRef)..."
            Get-RemoteFile "$Base/$ScriptName" $dest
            Assert-Hash $dest
            Write-Ok 'SHA-256 conferido. Executando o script...'
            Unblock-File -LiteralPath $dest -ErrorAction SilentlyContinue

            $mainArgs = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $dest)
            if ($NoReboot)       { $mainArgs += '-NoReboot' }
            if ($NonInteractive) { $mainArgs += '-NonInteractive' }
            & (Join-Path $PSHOME 'powershell.exe') @mainArgs
            if ($LASTEXITCODE -ne 0) { throw "O script terminou com código $LASTEXITCODE. O log fica em C:\ProgramData\Win11CeleronStudy." }
        } finally {
            Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    try {
        $base = Get-BaseUrl
        if ($Elevated) { Invoke-Stage2 $base } else { Invoke-Stage1 $base }
    } catch {
        Write-Host ''
        Write-Host "ERRO: $($_.Exception.Message)" -ForegroundColor Red
        # Na janela de administrador o erro sumiria junto com a janela: pausa para dar tempo de ler
        if ($Elevated -and -not $NonInteractive) { [void](Read-Host 'Pressione Enter para fechar') }
        if ($Elevated) { exit 1 }
    }
}

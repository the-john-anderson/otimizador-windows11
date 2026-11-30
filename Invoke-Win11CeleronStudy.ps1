#Requires -Version 5.1
<#
.SYNOPSIS
    Otimização "zero touch" do Windows 11 para estudos (PDF, navegador e Office) em hardware
    modesto (4 GB de RAM / Intel Celeron), com ferramentas nativas do Windows e, opcionalmente,
    o Win11Debloat em versão fixa e com hash conferido.
.DESCRIPTION
    - Pede elevação (UAC) sozinho e roda em Windows PowerShell 5.1 de 64 bits.
    - Antes de cada alteração grava o estado anterior (registro, serviços, tarefas, energia) em
      C:\ProgramData\Win11CeleronStudy\backup-<data>, onde também gera Desfazer-Otimizacao.ps1.
    - Preserva Windows Defender, Windows Update, Secure Boot, câmera, microfone, áudio,
      impressão, Bluetooth e a conta Microsoft (ativação do Office).
    - Edge: Modo de Eficiência, bloqueio nativo de anúncios + uBlock Origin Lite instalado pela
      loja oficial do Edge.
.NOTES
    Uso: duplo clique em Executar-Otimizacao.cmd, ou botão direito > "Executar com o PowerShell".
#>
param(
    [switch]$Relaunched,     # uso interno: marca a cópia já relançada pela elevação
    [switch]$NoReboot,       # opcional: ignora a reinicialização automática ao final
    [switch]$NonInteractive  # opcional: não pausa o console ao final
)

# Em modo restrito (Controle Inteligente de Aplicativos ou App Control) o PowerShell não consegue aplicar
# nada e entraria num ciclo de pedidos de elevação: sai antes de mexer em qualquer coisa.
if ($ExecutionContext.SessionState.LanguageMode -ne 'FullLanguage') {
    Write-Warning 'O PowerShell está em modo restrito (Controle Inteligente de Aplicativos ou App Control). Nada foi alterado.'
    if (-not $NonInteractive) { Start-Sleep -Seconds 10 }
    exit 1
}

# ==============================================================================
# CONFIGURAÇÕES
# ==============================================================================
$Config = [ordered]@{
    CreateRestorePoint         = $true        # Ponto de restauração antes de qualquer alteração
    RemoveBloatwareApps        = $true        # Remove apps pré-instalados (etapas 2 e 7; $false mantém todos)
    OneDriveMode               = 'Uninstall'  # 'Uninstall' (só se for seguro) | 'DisableAutostart' | 'Keep'
    DisableWindowsSearch       = $true        # Para a indexação (WSearch)
    DisableSearchHost          = $true        # Desativa SearchHost.exe (~380 MB com WebView2) e oculta a barra de pesquisa (reversível)
    DisableCrossDevice         = $true        # Desativa Continuidade/Vincular ao Celular (políticas + serviço CDPSvc)
    VbsMode                    = 'Auto'       # 'Auto' = desliga VBS/HVCI se RAM <= 6 GB ou CPU sem MBEC | 'Disable' | 'Keep'
    GroupSvchost               = $true        # Agrupa serviços em menos processos svchost (só com <= 6 GB de RAM)
    ConfigureEdgeAdBlocker     = $true        # Bloqueio nativo do Edge + uBlock Origin Lite
    ConfigureEdgeDnsOverHttps  = $true        # DNS criptografado Cloudflare Security no Edge (rápido, sem logs, sem quebrar sites)
    CleanStartupApps           = $true        # Desativa apps de inicialização não essenciais (reversível)
    DisableReservedStorage     = $true        # Libera até ~7 GB de armazenamento reservado em discos <= 128 GB (sem CompactOS)
    EnableStorageSense         = $true        # Limpa temporários e Lixeira a cada 30 dias (nunca apaga Downloads)
    UpdateAppsWithWinget       = $true        # Atualiza os aplicativos restantes via winget upgrade --all
    WingetTimeoutMinutes       = 20           # Tempo-limite para o winget upgrade
    InstallWindowsUpdates      = $true        # Busca, baixa e instala atualizações do Windows via Windows Update nativo
    CleanWinSxS                = $true        # DISM StartComponentCleanup (sem /ResetBase)
    # Win11Debloat (Raphire, licença MIT) como etapa complementar opcional, com versão e hash fixos.
    # Roda após as etapas nativas para não contaminar o backup original (registro.json) e para que o
    # script continue 100% funcional mesmo sem internet. Para não usar: Enabled = $false.
    Win11Debloat           = [ordered]@{
        Enabled        = $true
        Version        = '2026.10.30'
        Sha256         = '6830bf501d2740c3317133ac0ecdc2a3ab80ed7f6c83e7f0f20dc66afbf758a7'
        TimeoutMinutes = 40
        # Ficam de fora de propósito: DisableFastStartup (desligaria a Inicialização Rápida), DisableAnimations
        # (grava outro UserPreferencesMask), ClearStartAllUsers (apaga os atalhos fixados), HideChat (sem efeito)
        # e DisableCopilot (a etapa nativa já cobre; a conferência via winget dá falso erro em PC lento).
        Switches       = @(
            'DisableTelemetry', 'DisableBing', 'DisableSuggestions', 'DisableLockscreenTips', 'DisableSettings365Ads',
            'DisableWidgets', 'DisableRecall', 'DisableAISvcAutoStart', 'DisableEdgeAI',
            'DisableNotepadAI', 'DisableDVR', 'RemoveGamingApps', 'DisableGameBarIntegration',
            'DisableDeliveryOptimization', 'DisableUpdateASAP', 'DisableDeviceAutoAppDownload',
            'DisableTransparency', 'ShowKnownFileExt', 'ExplorerToThisPC', 'HideGallery'
        )
        # Apps da lista do Win11Debloat que a etapa nativa não cobre (IDs do Config\Apps.json). Ficam de fora de
        # propósito: Tradutor, Gravador de Som, Duolingo, Drawboard PDF, Journal, Netflix, Spotify, Família e
        # Assistência Rápida. Lista vazia = a remoção de apps fica só com a etapa nativa.
        Apps           = @(
            'Microsoft.3DBuilder', 'Microsoft.BingFinance', 'Microsoft.BingFoodAndDrink', 'Microsoft.BingHealthAndFitness',
            'Microsoft.BingSports', 'Microsoft.BingTravel', 'Microsoft.Windows.AIHub', 'Microsoft.PCManager', 'Microsoft.MicrosoftPCManager',
            'Microsoft.MicrosoftPowerBIForWindows', 'Microsoft.NetworkSpeedTest', 'Microsoft.Office.Sway',
            'ACGMediaPlayer', 'ActiproSoftwareLLC', 'AdobeSystemsIncorporated.AdobePhotoshopExpress', 'Amazon.com.Amazon',
            'Asphalt8Airborne', 'AutodeskSketchBook', 'CaesarsSlotsFreeCasino', 'COOKINGFEVER',
            'CyberLinkMediaSuiteEssentials', 'FarmVille2CountryEscape', 'Flipboard', 'HiddenCity', 'HULULLC.HULUPLUS',
            'iHeartRadio', 'MarchofEmpires', 'NYTCrossword', 'OneCalendar', 'PandoraMediaInc', 'PhototasticCollage',
            'PicsArt-PhotoStudio', 'PolarrPhotoEditorAcademicEdition', 'flaregamesGmbH.RoyalRevolt',
            'Sidia.LiveWallpaper', 'SlingTV', 'TuneInRadio', 'WinZipUniversal'
        )
    }
    AutoReboot             = $true
    RebootDelaySeconds     = 30           # Para cancelar: shutdown /a
}

# ==============================================================================
# 0. ELEVAÇÃO CONTROLADA: relança como administrador em Windows PowerShell 5.1 64 bits
#    (Appx, MMAgent e o registro de 64 bits não funcionam direito em pwsh 7 ou em 32 bits)
# ==============================================================================
$principal = [Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
$isAdmin   = $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
$isWow64   = [Environment]::Is64BitOperatingSystem -and -not [Environment]::Is64BitProcess
$isCore    = $PSVersionTable.PSEdition -eq 'Core'

if (-not $isAdmin -or $isWow64 -or $isCore) {
    if (-not $PSCommandPath) { Write-Error 'Salve o script como arquivo .ps1 e execute o arquivo.'; exit 1 }
    if ($Relaunched) {
        # A cópia relançada ainda não é um PowerShell 5.1 de 64 bits elevado: para aqui em vez de repetir
        Write-Warning 'Não foi possível abrir o PowerShell 5.1 de 64 bits como administrador. Nada foi alterado.'
        if (-not $NonInteractive) { Start-Sleep -Seconds 10 }
        exit 1
    }
    $psDir  = if ($isWow64) { 'Sysnative' } else { 'System32' }
    $psExe  = Join-Path $env:SystemRoot "$psDir\WindowsPowerShell\v1.0\powershell.exe"
    $psArgs = "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`" -Relaunched"
    if ($NoReboot)       { $psArgs += ' -NoReboot' }
    if ($NonInteractive) { $psArgs += ' -NonInteractive' }
    try {
        Start-Process -FilePath $psExe -ArgumentList $psArgs -Verb RunAs -ErrorAction Stop
    } catch {
        Write-Warning 'Elevação cancelada ou negada. Nenhuma alteração foi feita.'
        if (-not $NonInteractive) { Start-Sleep -Seconds 5 }
        exit 1
    }
    exit 0
}

# ==============================================================================
# INICIALIZAÇÃO: pasta de backup protegida, log e estado
# ==============================================================================
$ErrorActionPreference = 'Continue'
$ProgressPreference    = 'SilentlyContinue'

$RunId = Get-Date -Format 'yyyyMMdd-HHmmss'
# Só Administradores e SYSTEM alteram as pastas do script: o Desfazer e o Win11Debloat rodam como admin a partir
# delas, então um programa comum não pode trocar arquivos ali entre a conferência e a execução. A entrada OW
# (OWNER RIGHTS) tira do dono o direito implícito de mudar permissões dos arquivos que ele criar ali.
# Usa O:BAG:BA (em vez de G:SY) para evitar UnauthorizedAccessException quando SeRestorePrivilege não está ativo.
$ProtectedSddl = 'O:BAG:BAD:PAI(A;OICI;FA;;;SY)(A;OICI;FA;;;BA)(A;OICI;0x1200a9;;;BU)(A;OICI;0x1200a9;;;OW)'
function New-ProtectedDirectory ([string]$Path) {
    $ds = New-Object System.Security.AccessControl.DirectorySecurity
    $ds.SetSecurityDescriptorSddlForm($ProtectedSddl)
    [void][System.IO.Directory]::CreateDirectory($Path, $ds)    # se a pasta já existir, não muda nada
}
function Test-ReparsePoint ([string]$Path) {
    $item = Get-Item -LiteralPath $Path -Force -ErrorAction SilentlyContinue
    return [bool]($item -and ($item.Attributes -band [IO.FileAttributes]::ReparsePoint))
}
$BaseDir = Join-Path $env:ProgramData 'Win11CeleronStudy'
if (Test-ReparsePoint $BaseDir) {
    # Um atalho (junction) no lugar da pasta não é confiável: guarda com outro nome
    Rename-Item -LiteralPath $BaseDir -NewName "Win11CeleronStudy-suspeita-$RunId" -ErrorAction SilentlyContinue
}
try {
    if (Test-ReparsePoint $BaseDir) { throw 'atalho no lugar da pasta' }
    New-ProtectedDirectory $BaseDir
    # Vale também para a pasta de execuções anteriores: dono vira Administradores e só admin/SYSTEM escrevem
    $ds = New-Object System.Security.AccessControl.DirectorySecurity
    $ds.SetSecurityDescriptorSddlForm($ProtectedSddl)
    Set-Acl -LiteralPath $BaseDir -AclObject $ds -ErrorAction Stop
} catch {
    # Sem conseguir proteger a pasta de sempre, usa uma nova, criada já protegida
    try {
        $BaseDir = Join-Path $env:ProgramData ('Win11CeleronStudy-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
        New-ProtectedDirectory $BaseDir
    } catch { }
}
# Sufixo aleatório: ninguém consegue criar a pasta antes para ficar com o controle dela
$BackupDir = Join-Path $BaseDir ("backup-$RunId-" + [guid]::NewGuid().ToString('N').Substring(0, 8))
try { New-ProtectedDirectory $BackupDir } catch { }
if (-not (Test-Path -LiteralPath $BackupDir)) {
    # Sem pasta de backup protegida o script não segue: nada é alterado
    Write-Warning "Não foi possível criar a pasta de backup protegida em $BaseDir. Nada foi alterado."
    if (-not $NonInteractive) { Start-Sleep -Seconds 10 }
    exit 1
}
Start-Transcript -Path (Join-Path $BackupDir 'log.txt') -Force | Out-Null

# Impede que o PC entre em suspensão durante a execução (o DISM demora em um Celeron)
try {
    Add-Type -Namespace W11Study -Name Native -ErrorAction Stop -MemberDefinition '[DllImport("kernel32.dll")] public static extern uint SetThreadExecutionState(uint esFlags);'
    [void][W11Study.Native]::SetThreadExecutionState([uint32]2147483649)   # ES_CONTINUOUS | ES_SYSTEM_REQUIRED
} catch { }

$script:RegBackup  = [System.Collections.Generic.List[object]]::new()
$script:RegSeen    = @{}
$script:SvcBackup  = [System.Collections.Generic.List[object]]::new()
$script:TaskBackup = [System.Collections.Generic.List[object]]::new()
$script:State      = [ordered]@{ RunId = $RunId; RestorePoint = $false }
$script:Warnings   = 0

# Usuário interativo: as configurações "por usuário" vão para o perfil de quem usa o PC,
# mesmo que a elevação tenha sido feita com outra conta de administrador.
$CurrentSid = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
$UserSid    = $CurrentSid
try {
    $explorer = Get-CimInstance -ClassName Win32_Process -Filter "Name='explorer.exe'" -ErrorAction Stop | Select-Object -First 1
    if ($explorer) {
        $ownerSid = (Invoke-CimMethod -InputObject $explorer -MethodName GetOwnerSid).Sid
        if ($ownerSid) { $UserSid = $ownerSid }
    }
} catch { }
$U  = "Registry::HKEY_USERS\$UserSid"
$UC = "Registry::HKEY_USERS\${UserSid}_Classes"
if (-not (Test-Path -LiteralPath $U))  { $U  = 'HKCU:' }
if (-not (Test-Path -LiteralPath $UC)) { $UC = 'HKCU:\Software\Classes' }
$UserProfileDir = (Get-ItemProperty -LiteralPath "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList\$UserSid" -ErrorAction SilentlyContinue).ProfileImagePath

# ==============================================================================
# FUNÇÕES AUXILIARES
# ==============================================================================
function Write-Step ([string]$Message) {
    Write-Host ''
    Write-Host ('=' * 72) -ForegroundColor DarkCyan
    Write-Host " $Message" -ForegroundColor Cyan
    Write-Host ('=' * 72) -ForegroundColor DarkCyan
}

function Write-Warn ([string]$Message) {
    $script:Warnings++
    Write-Warning $Message
}

# Registra o valor original de uma entrada do registro antes da primeira alteração
function Backup-RegValue ([string]$Path, [string]$Name) {
    $id = "$Path|$Name"
    if ($script:RegSeen.ContainsKey($id)) { return }
    $script:RegSeen[$id] = $true
    $old = [ordered]@{ Path = $Path; Name = $Name; Existed = $false; Type = $null; Value = $null }
    $key = Get-Item -LiteralPath $Path -ErrorAction SilentlyContinue
    if ($key -and ($key.GetValueNames() -contains $Name)) {
        $old.Existed = $true
        $old.Type    = $key.GetValueKind($Name).ToString()
        $old.Value   = $key.GetValue($Name, $null, 'DoNotExpandEnvironmentNames')
    }
    $script:RegBackup.Add([pscustomobject]$old)
}

# Grava um valor de registro guardando ANTES o valor original (usado pelo script de desfazer)
function Set-RegValue {
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][string]$Name,
        [Parameter(Mandatory)][AllowEmptyString()]$Value,
        [ValidateSet('String','ExpandString','Binary','DWord','MultiString','QWord')][string]$Type = 'DWord'
    )
    try {
        Backup-RegValue -Path $Path -Name $Name
        if (-not (Test-Path -LiteralPath $Path)) { New-Item -Path $Path -Force -ErrorAction Stop | Out-Null }
        New-ItemProperty -LiteralPath $Path -Name $Name -Value $Value -PropertyType $Type -Force -ErrorAction Stop | Out-Null
    } catch {
        Write-Warn "Registro $Path\$Name : $($_.Exception.Message)"
    }
}

# Desativa entradas na inicialização via StartupApproved (mesmo método do Gerenciador de Tarefas)
function Disable-RunEntriesMatching ([string[]]$Patterns) {
    $startupOff   = [byte[]](3, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0)   # 03 = desativado pelo usuário
    $approvedBase = 'Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved'
    $runSets = @(
        @{ Run = "$U\Software\Microsoft\Windows\CurrentVersion\Run";                Approved = "$U\$approvedBase\Run" }
        @{ Run = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Run';             Approved = "HKLM:\$approvedBase\Run" }
        @{ Run = 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Run'; Approved = "HKLM:\$approvedBase\Run32" }
    )
    foreach ($set in $runSets) {
        $runKey = Get-Item -LiteralPath $set.Run -ErrorAction SilentlyContinue
        if (-not $runKey) { continue }
        foreach ($entryName in $runKey.GetValueNames()) {
            $entryText = "$entryName $($runKey.GetValue($entryName))"
            if ($entryName -and ($Patterns | Where-Object { $entryText -like "*$_*" })) {
                Set-RegValue $set.Approved $entryName $startupOff -Type Binary
                Write-Host "  Inicialização desativada: $entryName" -ForegroundColor Gray
            }
        }
    }
}

# Altera o tipo de inicialização de um serviço guardando o valor original (Start/DelayedAutostart)
function Set-ServiceStartup ([string]$Name, [ValidateSet('Disabled','Automatic','Manual')][string]$Mode) {
    if (-not (Get-Service -Name $Name -ErrorAction SilentlyContinue)) { return }
    $reg = Get-ItemProperty -LiteralPath "HKLM:\SYSTEM\CurrentControlSet\Services\$Name" -ErrorAction SilentlyContinue
    if (-not ($script:SvcBackup | Where-Object { $_.Name -eq $Name })) {
        $script:SvcBackup.Add([pscustomobject]@{ Name = $Name; Start = $reg.Start; Delayed = $reg.DelayedAutostart })
    }
    try {
        Set-Service -Name $Name -StartupType $Mode -ErrorAction Stop
    } catch {
        $scMode = @{ Disabled = 'disabled'; Automatic = 'auto'; Manual = 'demand' }[$Mode]
        sc.exe config $Name start= $scMode | Out-Null
        if ($LASTEXITCODE -ne 0) { Write-Warn "Serviço $Name : não foi possível definir $Mode" }
    }
    if ($Mode -eq 'Disabled') { Stop-Service -Name $Name -Force -NoWait -ErrorAction SilentlyContinue }
}

# Desativa uma tarefa agendada e registra para reativação posterior
function Disable-TaskSafe ([string]$TaskPath, [string]$TaskName) {
    $task = Get-ScheduledTask -TaskPath $TaskPath -TaskName $TaskName -ErrorAction SilentlyContinue
    if (-not $task -or $task.State -eq 'Disabled') { return }
    try {
        Disable-ScheduledTask -TaskPath $TaskPath -TaskName $TaskName -ErrorAction Stop | Out-Null
        $script:TaskBackup.Add([pscustomobject]@{ TaskPath = $TaskPath; TaskName = $TaskName })
    } catch {
        Write-Warn "Tarefa $TaskPath$TaskName : $($_.Exception.Message)"
    }
}

# Desativa um executável específico dentro de SystemApps (ex.: SearchHost.exe / CrossDeviceResume.exe)
# renomeando para *.disabled de forma 100% reversível pelo Desfazer-Otimizacao.ps1.
function Disable-SystemAppExecutable ([string]$PackagePrefix, [string]$ExeName) {
    $pkgDir = Get-ChildItem -LiteralPath "$env:SystemRoot\SystemApps" -Directory -Filter "${PackagePrefix}*" -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $pkgDir) { return $false }
    $full = Join-Path $pkgDir.FullName $ExeName
    $bak  = "$full.disabled"
    if (-not (Test-Path -LiteralPath $full)) { return (Test-Path -LiteralPath $bak) }
    try {
        takeown.exe /f "$full" /a | Out-Null
        icacls.exe "$full" /grant '*S-1-5-32-544:F' | Out-Null
        Get-Process -Name ($ExeName -replace '\.exe$', '') -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
        Start-Sleep -Milliseconds 400
        if (Test-Path -LiteralPath $bak) { Remove-Item -LiteralPath $bak -Force -ErrorAction SilentlyContinue }
        Move-Item -LiteralPath $full -Destination $bak -Force -ErrorAction Stop
        if (-not $script:State.DisabledSystemApps) { $script:State.DisabledSystemApps = @() }
        if ($script:State.DisabledSystemApps -notcontains $full) {
            $script:State.DisabledSystemApps = @($script:State.DisabledSystemApps) + $full
        }
        Write-Host "  SystemApp desativado (reversível): $ExeName" -ForegroundColor Gray
        return $true
    } catch {
        Write-Warn "Não foi possível desativar ${ExeName}: $($_.Exception.Message)"
        return $false
    }
}

# Salva o backup em JSON ao fim de cada etapa (se algo falhar no meio, o que já mudou está registrado)
function Save-Backup {
    $enc = [System.Text.UTF8Encoding]::new($true)
    $sets = [ordered]@{
        'registro.json' = @($script:RegBackup)
        'servicos.json' = @($script:SvcBackup)
        'tarefas.json'  = @($script:TaskBackup)
    }
    foreach ($file in $sets.Keys) {
        $json = ConvertTo-Json -InputObject $sets[$file] -Depth 5
        if (-not $json) { $json = '[]' }
        [IO.File]::WriteAllText((Join-Path $BackupDir $file), $json, $enc)
    }
    [IO.File]::WriteAllText((Join-Path $BackupDir 'estado.json'), (ConvertTo-Json -InputObject $script:State -Depth 5), $enc)
}

$script:State.UserSid = $UserSid
$build = [int](Get-CimInstance -ClassName Win32_OperatingSystem).BuildNumber
$script:State.Build = $build
Write-Host "Usuário alvo: $UserSid | Build: $build | Backup e log: $BackupDir" -ForegroundColor Gray
if ($build -lt 22000) { Write-Warn 'Este script foi feito para Windows 11; em Windows 10 parte dos ajustes não terá efeito.' }

# ==============================================================================
# 1/9 PONTO DE RESTAURAÇÃO
# ==============================================================================
if ($Config.CreateRestorePoint) {
    Write-Step '1/9 - Criando ponto de restauração'
    $srKey  = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\SystemRestore'
    $srName = 'SystemRestorePointCreationFrequency'
    $srOld  = (Get-ItemProperty -Path $srKey -Name $srName -ErrorAction SilentlyContinue).$srName
    try {
        Enable-ComputerRestore -Drive "$env:SystemDrive\" -ErrorAction Stop
        # Libera o limite de 1 ponto a cada 24 h só durante a criação e devolve o valor original logo depois
        New-ItemProperty -Path $srKey -Name $srName -Value 0 -PropertyType DWord -Force | Out-Null
        Checkpoint-Computer -Description "Antes Win11CeleronStudy $RunId" -RestorePointType MODIFY_SETTINGS -ErrorAction Stop
        $script:State.RestorePoint = $true
        Write-Host 'Ponto de restauração criado.' -ForegroundColor Green
    } catch {
        Write-Warn "Ponto de restauração não criado ($($_.Exception.Message)). O backup em $BackupDir continua valendo."
    } finally {
        if ($null -eq $srOld) { Remove-ItemProperty -Path $srKey -Name $srName -ErrorAction SilentlyContinue }
        else { Set-ItemProperty -Path $srKey -Name $srName -Value $srOld }
    }
}

# ==============================================================================
# 2/9 APPS PRÉ-INSTALADOS E ONEDRIVE (lista nativa, com cópia das notas antes de remover)
# ==============================================================================
Write-Step '2/9 - Removendo apps pré-instalados desnecessários'
# Mantidos de propósito: Loja, Calculadora, Fotos, Bloco de Notas, Paint, Ferramenta de Captura,
# Câmera, Gravador de Som, Media Player, WhatsApp e codecs. Teams, To Do, OneNote, Relógio e Sticky Notes também saem.
$AppPatterns = @(
    'Microsoft.549981C3F5F10'                # Cortana
    'Microsoft.BingFinance'
    'Microsoft.BingFoodAndDrink'
    'Microsoft.BingHealthAndFitness'
    'Microsoft.BingNews'
    'Microsoft.BingSearch'
    'Microsoft.BingSports'
    'Microsoft.BingTravel'
    'Microsoft.BingWeather'
    'Microsoft.Copilot'
    'Microsoft.Windows.Ai.Copilot.Provider'
    'Microsoft.Edge.GameAssist'              # Game Assist do Edge (segundo plano no Win11 24H2+)
    'Microsoft.GamingApp'
    'Microsoft.Getstarted'                   # Dicas
    'Microsoft.Messaging'
    'Microsoft.Microsoft3DViewer'
    'Microsoft.MicrosoftOfficeHub'           # Atalho/propaganda do Microsoft 365 (o Office instalado não é afetado)
    'Microsoft.MicrosoftSolitaireCollection'
    'Microsoft.MixedReality.Portal'
    'Microsoft.MSPaint'                      # Paint 3D (o Paint comum é Microsoft.Paint e fica)
    'Microsoft.OneConnect'
    'Microsoft.OutlookForWindows'            # Novo Outlook (o Outlook do pacote Office não é afetado)
    'Microsoft.People'
    'Microsoft.PowerAutomateDesktop'
    'Microsoft.Print3D'
    'Microsoft.SkypeApp'
    'Microsoft.StartExperiencesApp'          # Feeds/experiências extras do Menu Iniciar
    'Microsoft.Wallet'
    'Microsoft.WidgetsPlatformRuntime'       # Widgets (WebView2 em segundo plano)
    'MicrosoftWindows.Client.WebExperience'  # Widgets do Windows 11 (consome 150-300 MB de RAM)
    'MicrosoftWindows.CrossDevice'           # Host de Experiência entre Dispositivos (segundo plano)
    'Microsoft.Windows.DevHome'
    'Microsoft.WindowsFeedbackHub'
    'Microsoft.WindowsMaps'
    'Microsoft.windowscommunicationsapps'    # Email e Calendário (descontinuado)
    'Microsoft.Xbox.TCUI'
    'Microsoft.XboxApp'
    'Microsoft.XboxGameOverlay'
    'Microsoft.XboxGamingOverlay'
    'Microsoft.XboxIdentityProvider'
    'Microsoft.XboxSpeechToTextOverlay'
    'Microsoft.YourPhone'                    # Vincular ao Celular (roda em segundo plano)
    'Microsoft.ZuneVideo'                    # Filmes e TV
    'MicrosoftTeams'                         # Teams pessoal/Chat
    'MSTeams'                                # Teams novo (trabalho/escola)
    'Microsoft.Todos'                        # To Do
    'Microsoft.Office.OneNote'               # OneNote para Windows 10 (o OneNote do Office não é afetado)
    'Microsoft.WindowsAlarms'                # Relógio
    'Microsoft.MicrosoftStickyNotes'         # Sticky Notes
    'Clipchamp.Clipchamp'
    '*CandyCrush*', '*BubbleWitch*', '*king.com*', '*Disney*', '*TikTok*'
    '*Facebook*', '*Instagram*', '*Twitter*', '*LinkedIn*', '*AmazonVideo*'
)

if ($Config.RemoveBloatwareApps) {
    # Encerra processos de Widgets antes de remover o pacote WebExperience para evitar bloqueio de arquivos
    Get-Process -Name '*Widget*' -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue

    # O desinstalador apaga a pasta do app. Copia antes as notas locais do Sticky Notes (somem se não
    # estiverem sincronizadas com a conta Microsoft) e do OneNote para Windows 10 (só leitura desde 2025).
    if ($UserProfileDir) {
        foreach ($pkgDir in 'Microsoft.MicrosoftStickyNotes_8wekyb3d8bbwe', 'Microsoft.Office.OneNote_8wekyb3d8bbwe') {
            $notesDir = Join-Path $UserProfileDir "AppData\Local\Packages\$pkgDir\LocalState"
            if (-not (Test-Path -LiteralPath $notesDir)) { continue }
            $notesSize = (Get-ChildItem -LiteralPath $notesDir -Recurse -File -Force -ErrorAction SilentlyContinue | Measure-Object -Property Length -Sum).Sum
            if ($notesSize -and $notesSize -gt 0 -and $notesSize -le 1GB) {
                Copy-Item -LiteralPath $notesDir -Destination (Join-Path $BackupDir "notas-$pkgDir") -Recurse -Force -ErrorAction SilentlyContinue
                Write-Host "  Notas copiadas para $BackupDir\notas-$pkgDir" -ForegroundColor Gray
            } elseif ($notesSize -gt 1GB) {
                Write-Warn "Notas de $pkgDir com mais de 1 GB não foram copiadas."
            }
        }
    }
    $removedApps = [System.Collections.Generic.List[string]]::new()
    foreach ($pattern in $AppPatterns) {
        foreach ($pkg in @(Get-AppxPackage -AllUsers -Name $pattern -ErrorAction SilentlyContinue)) {
            try {
                Remove-AppxPackage -Package $pkg.PackageFullName -AllUsers -ErrorAction Stop
                $removedApps.Add($pkg.Name)
            } catch {
                try { Remove-AppxPackage -Package $pkg.PackageFullName -ErrorAction Stop; $removedApps.Add($pkg.Name) }
                catch { Write-Warn "App $($pkg.Name): $($_.Exception.Message)" }
            }
        }
    }
    # Consulta pacotes provisionados APÓS Remove-AppxPackage -AllUsers (no Win11 24H2+ o comando acima
    # já costuma desprovisionar o pacote; consultar antes gerava falsos avisos de caminho não encontrado).
    $provisioned = @(Get-AppxProvisionedPackage -Online -ErrorAction SilentlyContinue)
    foreach ($pattern in $AppPatterns) {
        foreach ($prov in @($provisioned | Where-Object { $_.DisplayName -like $pattern })) {
            try {
                Remove-AppxProvisionedPackage -Online -PackageName $prov.PackageName -ErrorAction Stop | Out-Null
                $removedApps.Add($prov.DisplayName)
            } catch { Write-Warn "Provisionado $($prov.DisplayName): $($_.Exception.Message)" }
        }
    }
    # Impede que o Microsoft 365 Apps reinstale o Teams ao instalar ou atualizar o Office
    Set-RegValue 'HKLM:\SOFTWARE\Policies\Microsoft\Office\16.0\common\officeupdate' 'preventteamsinstall' 1
    [string[]]$removedList = @($removedApps | Sort-Object -Unique)
    [IO.File]::WriteAllLines((Join-Path $BackupDir 'apps-removidos.txt'), $removedList)
    Write-Host "Apps removidos: $($removedList.Count) (lista em apps-removidos.txt)" -ForegroundColor Green
}

# OneDrive: só desinstala quando é seguro. Se Área de Trabalho/Documentos/Imagens estiverem
# redirecionados para o OneDrive, desinstalar esconderia arquivos que estão só na nuvem.
$script:State.OneDriveUninstalled = $false
if ($Config.OneDriveMode -ne 'Keep') {
    Write-Step '2/9 - OneDrive'
    # Sempre desativa a inicialização automática (inclusive OneDriveSetup pendente em Windows recém-instalado)
    Disable-RunEntriesMatching @('OneDrive')

    if ($Config.OneDriveMode -eq 'Uninstall') {
        $usf = Get-ItemProperty -LiteralPath "$U\Software\Microsoft\Windows\CurrentVersion\Explorer\User Shell Folders" -ErrorAction SilentlyContinue
        $kfm = @('Desktop', 'Personal', 'My Pictures' | Where-Object { "$($usf.$_)" -match 'OneDrive' })
        $uninst = @(
            "$U\Software\Microsoft\Windows\CurrentVersion\Uninstall\OneDriveSetup.exe"
            'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\OneDriveSetup.exe'
            'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\OneDriveSetup.exe'
        ) | ForEach-Object { (Get-ItemProperty -LiteralPath $_ -ErrorAction SilentlyContinue).UninstallString } |
            Where-Object { $_ } | Select-Object -First 1

        if (-not $uninst) {
            $odInstalled = @(
                (Join-Path $env:ProgramFiles 'Microsoft OneDrive\OneDrive.exe')
                (Join-Path ${env:ProgramFiles(x86)} 'Microsoft OneDrive\OneDrive.exe')
                $(if ($UserProfileDir) { Join-Path $UserProfileDir 'AppData\Local\Microsoft\OneDrive\OneDrive.exe' })
            ) | Where-Object { $_ -and (Test-Path -LiteralPath $_) } | Select-Object -First 1
            if ($odInstalled) {
                $setupExe = @(
                    (Join-Path $env:SystemRoot 'System32\OneDriveSetup.exe')
                    (Join-Path $env:SystemRoot 'SysWOW64\OneDriveSetup.exe')
                ) | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
                if ($setupExe) { $uninst = "`"$setupExe`" /uninstall" }
            }
        }

        if ($kfm.Count -gt 0) {
            Write-Warn 'OneDrive mantido: há pastas do usuário dentro do OneDrive. Só a inicialização automática foi desativada.'
        } elseif ($UserSid -ne $CurrentSid) {
            Write-Warn 'OneDrive mantido: a elevação foi feita com outra conta. Só a inicialização automática foi desativada.'
        } elseif (-not $uninst) {
            Write-Host 'OneDrive não está instalado (inicialização automática/instalador pendente desativados).' -ForegroundColor Gray
        } elseif ($uninst -match '^\s*"?([^"]+?\.exe)"?\s*(.*)$') {
            $odExe  = $Matches[1]
            $odArgs = $Matches[2]
            if ($odArgs -notmatch '/uninstall') { $odArgs = "$odArgs /uninstall" }
            Get-Process -Name OneDrive -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
            $odProc = Start-Process -FilePath $odExe -ArgumentList $odArgs -PassThru -ErrorAction SilentlyContinue
            if ($odProc -and $odProc.WaitForExit(300000)) {
                $script:State.OneDriveUninstalled = $true
                # Remove o ícone órfão do OneDrive na barra lateral do Explorador (reversível)
                Set-RegValue "$UC\CLSID\{018D5C66-4533-4307-9B53-224DE2ED1FE6}" 'System.IsPinnedToNameSpaceTree' 0
                Write-Host 'OneDrive desinstalado (a pasta local e os arquivos baixados foram preservados).' -ForegroundColor Green
            } else {
                Write-Warn 'Desinstalação do OneDrive não confirmada.'
            }
        }
    } else {
        Write-Host 'Inicialização automática do OneDrive desativada (OneDriveMode = DisableAutostart).' -ForegroundColor Gray
    }
}
Save-Backup

# ==============================================================================
# 3/9 PRIVACIDADE: TELEMETRIA, ANÚNCIOS, IA, EXPLORADOR E LOCALIZAÇÃO
#     (substitui O&O ShutUp10++ e WinUtil; cobre também ajustes essenciais offline)
# ==============================================================================
Write-Step '3/9 - Privacidade, anúncios, IA, Explorador e localização'
$P   = 'HKLM:\SOFTWARE\Policies\Microsoft'
$UP  = "$U\Software\Policies\Microsoft"
$CV  = "$U\Software\Microsoft\Windows\CurrentVersion"
$Adv = "$CV\Explorer\Advanced"

# Telemetria (em Home/Pro o nível 0 vira "Obrigatório", o mínimo permitido pelo Windows)
Set-RegValue "$P\Windows\DataCollection" 'AllowTelemetry' 0
Set-RegValue 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\DataCollection' 'AllowTelemetry' 0
Set-RegValue "$P\Windows\DataCollection" 'AllowDeviceNameInTelemetry' 0
Set-RegValue "$P\Windows\DataCollection" 'DoNotShowFeedbackNotifications' 1
Set-RegValue "$P\Windows\DataCollection" 'LimitDiagnosticLogCollection' 1
Set-RegValue "$P\Windows\DataCollection" 'LimitDumpCollection' 1
Set-RegValue "$P\Windows\DataCollection" 'DisableOneSettingsDownloads' 1
Set-RegValue "$P\SQMClient\Windows" 'CEIPEnable' 0
Set-RegValue "$P\Windows\AppCompat" 'AITEnable' 0
Set-RegValue "$P\Windows\Windows Error Reporting" 'Disabled' 1
Set-RegValue "$P\Windows\HandwritingErrorReports" 'PreventHandwritingErrorReports' 1
Set-RegValue "$P\Windows\TabletPC" 'PreventHandwritingDataSharing' 1
Set-RegValue "$U\Software\Microsoft\Siuf\Rules" 'NumberOfSIUFInPeriod' 0
Set-RegValue 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Environment' 'POWERSHELL_TELEMETRY_OPTOUT' '1' -Type String
# Office: só o diagnóstico vai a "Nenhum"; recursos conectados (salvar no OneDrive, Editor) continuam
Set-RegValue "$UP\Office\Common\ClientTelemetry" 'SendTelemetry' 3
Set-RegValue "$UP\Office\16.0\Common\Feedback" 'Enabled' 0

# Histórico de atividades sem coleta nem envio, ID de anúncios, personalização, digitação/voz e
# sincronização da área de transferência na nuvem. O histórico local (Win+V) continua funcionando.
Set-RegValue "$P\Windows\System" 'EnableActivityFeed' 1          # padrão do Windows; com 0 há relatos de Win+V desligado
Set-RegValue "$P\Windows\System" 'PublishUserActivities' 0
Set-RegValue "$P\Windows\System" 'UploadUserActivities' 0
Set-RegValue "$P\Windows\System" 'AllowCrossDeviceClipboard' 0   # só a sincronização entre dispositivos
Set-RegValue "$U\Software\Microsoft\Clipboard" 'EnableClipboardHistory' 1
# Se O&O ShutUp10++, Spybot ou privacy.sexy bloquearam o histórico por política, libera de novo
if ((Get-ItemProperty -Path "$P\Windows\System" -Name 'AllowClipboardHistory' -ErrorAction SilentlyContinue).AllowClipboardHistory -eq 0) {
    Set-RegValue "$P\Windows\System" 'AllowClipboardHistory' 1
}
Set-RegValue "$P\Windows\AdvertisingInfo" 'DisabledByGroupPolicy' 1
Set-RegValue "$CV\AdvertisingInfo" 'Enabled' 0
Set-RegValue "$CV\Privacy" 'TailoredExperiencesWithDiagnosticDataEnabled' 0
Set-RegValue "$U\Control Panel\International\User Profile" 'HttpAcceptLanguageOptOut' 1
Set-RegValue "$U\Software\Microsoft\Input\TIPC" 'Enabled' 0
Set-RegValue "$U\Software\Microsoft\InputPersonalization" 'RestrictImplicitInkCollection' 1
Set-RegValue "$U\Software\Microsoft\InputPersonalization" 'RestrictImplicitTextCollection' 1
Set-RegValue "$U\Software\Microsoft\InputPersonalization\TrainedDataStore" 'HarvestContacts' 0
Set-RegValue "$U\Software\Microsoft\Personalization\Settings" 'AcceptedPrivacyPolicy' 0
Set-RegValue "$U\Software\Microsoft\Speech_OneCore\Settings\OnlineSpeechPrivacy" 'HasAccepted' 0

# Propagandas, dicas, Spotlight, Widgets, Game DVR e Explorador mais rápido
Set-RegValue "$P\Windows\CloudContent" 'DisableWindowsConsumerFeatures' 1
Set-RegValue "$P\Windows\CloudContent" 'DisableSoftLanding' 1
Set-RegValue "$P\Windows\CloudContent" 'DisableCloudOptimizedContent' 1
Set-RegValue "$P\Windows\CloudContent" 'DisableConsumerAccountStateContent' 1
# Políticas de USUÁRIO
Set-RegValue "$UP\Windows\CloudContent" 'DisableTailoredExperiencesWithDiagnosticData' 1
Set-RegValue "$UP\Windows\CloudContent" 'DisableWindowsSpotlightFeatures' 1
Set-RegValue "$UP\Windows\CloudContent" 'DisableWindowsSpotlightOnActionCenter' 1
Set-RegValue "$UP\Windows\CloudContent" 'DisableWindowsSpotlightOnSettings' 1
Set-RegValue "$UP\Windows\CloudContent" 'DisableWindowsSpotlightWindowsWelcomeExperience' 1
Set-RegValue "$UP\Windows\CloudContent" 'DisableSpotlightCollectionOnDesktop' 1
Set-RegValue "$UP\Windows\CloudContent" 'DisableThirdPartySuggestions' 1
Set-RegValue "$P\Dsh" 'AllowNewsAndInterests' 0
# Atenção: no NewsAndInterests.admx oficial do Win11, DisableWidgetsOnLockScreen = 0 HABILITA a política
# "Desabilitar Widgets na Tela de Bloqueio" (1 = permite widgets na tela de bloqueio).
Set-RegValue "$P\Dsh" 'DisableWidgetsOnLockScreen' 0
Set-RegValue "$P\Windows\GameDVR" 'AllowGameDVR' 0
Set-RegValue "$U\System\GameConfigStore" 'GameDVR_Enabled' 0
Set-RegValue "$CV\GameDVR" 'AppCaptureEnabled' 0
Set-RegValue "$U\Software\Microsoft\GameBar" 'UseNexusForGameBarEnabled' 0
Set-RegValue "$CV\UserProfileEngagement" 'ScoobeSystemSettingEnabled' 0
Set-RegValue $Adv 'ShowSyncProviderNotifications' 0
Set-RegValue $Adv 'Start_IrisRecommendations' 0
Set-RegValue $Adv 'Start_AccountNotifications' 0
Set-RegValue $Adv 'Start_TrackProgs' 0
Set-RegValue $Adv 'ShowCopilotButton' 0
Set-RegValue $Adv 'ShowTaskViewButton' 0     # Remove o ícone de Multitarefa (Visão de Tarefas) da barra
Set-RegValue $Adv 'HideFileExt' 0            # Mostra extensões: denuncia golpes como "trabalho.pdf.exe"
Set-RegValue $Adv 'LaunchTo' 1               # Explorador abre em "Este Computador" (mais rápido que "Início")
# Oculta "Galeria" do painel lateral do Explorador (evita varredura de imagens em PC lento)
Set-RegValue "$UC\CLSID\{e88865ea-0e1c-4e20-9aa6-edcd0212c87c}" 'System.IsPinnedToNameSpaceTree' 0

# Tela de bloqueio minimalista: sem transição de fotos (Spotlight/slideshow), sem movimento de fundo,
# sem cartões de clima/widgets e sem notificações de apps (políticas oficiais + equivalentes de usuário p/ Home)
Set-RegValue "$P\Windows\Personalization" 'NoLockScreenSlideshow' 1
Set-RegValue "$P\Windows\Personalization" 'AnimateLockScreenBackground' 1
Set-RegValue "$P\Windows\System" 'DisableLockScreenAppNotifications' 1
Set-RegValue "$UP\Windows\CurrentVersion\PushNotifications" 'NoToastApplicationNotificationOnLockScreen' 1
Set-RegValue "$CV\Lock Screen" 'LockScreenWidgetsEnabled' 0
Set-RegValue "$CV\Lock Screen" 'SlideshowEnabled' 0
Set-RegValue "$CV\Feeds" 'LSWE' 0
Set-RegValue "$CV\PushNotifications" 'LockScreenToastEnabled' 0

'ContentDeliveryAllowed', 'OemPreInstalledAppsEnabled', 'PreInstalledAppsEnabled', 'PreInstalledAppsEverEnabled',
'SilentInstalledAppsEnabled', 'SoftLandingEnabled', 'SystemPaneSuggestionsEnabled', 'RotatingLockScreenEnabled',
'RotatingLockScreenOverlayEnabled', 'SubscribedContent-310093Enabled', 'SubscribedContent-338387Enabled',
'SubscribedContent-338388Enabled', 'SubscribedContent-338389Enabled', 'SubscribedContent-338393Enabled',
'SubscribedContent-353694Enabled', 'SubscribedContent-353696Enabled', 'SubscribedContent-353698Enabled' |
    ForEach-Object { Set-RegValue "$CV\ContentDeliveryManager" $_ 0 }

# Notificações do Windows desligadas (pedido do usuário). ToastEnabled é o botão geral de Configurações >
# Sistema > Notificações e vale para os apps e para o próprio Windows. Sem políticas: o botão continua
# livre para religar. O Defender segue bloqueando ameaças sozinho, mas sem avisar: confira de vez em
# quando Segurança do Windows > Histórico de proteção. O aviso de bateria fraca também some (etapa de energia).
Set-RegValue "$CV\PushNotifications" 'ToastEnabled' 0
Set-RegValue "$CV\Notifications\Settings" 'NOC_GLOBAL_SETTING_ALLOW_TOASTS_ABOVE_LOCK' 0
Set-RegValue "$CV\Notifications\Settings" 'NOC_GLOBAL_SETTING_ALLOW_CRITICAL_TOASTS_ABOVE_LOCK' 0
# Avisos que não passam pelo botão geral: banners da página inicial de Configurações e sugestões do celular
Set-RegValue "$CV\SystemSettings\AccountNotifications" 'EnableAccountNotifications' 0
Set-RegValue "$CV\Mobility" 'OptedIn' 0
# Remetentes de propaganda continuam calados mesmo se as notificações forem religadas um dia
foreach ($sender in 'Windows.ActionCenter.SmartOptOut', 'Windows.SystemToast.BackupReminder', 'Windows.SystemToast.Suggested') {
    Set-RegValue "$CV\Notifications\Settings\$sender" 'Enabled' 0
}

# Busca local sem Bing/web/Cortana/Destaques; Copilot, Recall, Click to Do e IA do Bloco de Notas/Paint desligados
Set-RegValue "$P\Windows\Windows Search" 'AllowCortana' 0
Set-RegValue "$P\Windows\Windows Search" 'CortanaConsent' 0
Set-RegValue "$P\Windows\Windows Search" 'DisableWebSearch' 1
Set-RegValue "$P\Windows\Windows Search" 'ConnectedSearchUseWeb' 0
Set-RegValue "$P\Windows\Windows Search" 'EnableDynamicContentInWSB' 0
Set-RegValue "$UP\Windows\Explorer" 'DisableSearchBoxSuggestions' 1
Set-RegValue "$CV\Search" 'BingSearchEnabled' 0
Set-RegValue "$CV\SearchSettings" 'IsDynamicSearchBoxEnabled' 0
Set-RegValue "$CV\SearchSettings" 'IsMSACloudSearchEnabled' 0
Set-RegValue "$CV\SearchSettings" 'IsAADCloudSearchEnabled' 0
Set-RegValue "$CV\SearchSettings" 'IsDeviceSearchHistoryEnabled' 0
# Desativa a injeção do WebView2 dentro do SearchHost (economiza ~270 MB de RAM mesmo se o SearchHost ficar ativo)
$fmSearch = 'HKLM:\SYSTEM\CurrentControlSet\Control\FeatureManagement\Overrides\8\1694661260'
Set-RegValue $fmSearch 'EnabledState'        1
Set-RegValue $fmSearch 'EnabledStateOptions' 0
Set-RegValue $fmSearch 'Variant'             0
Set-RegValue $fmSearch 'VariantPayload'      0
Set-RegValue $fmSearch 'VariantPayloadKind'  0

Set-RegValue "$P\Windows\WindowsCopilot" 'TurnOffWindowsCopilot' 1
Set-RegValue "$UP\Windows\WindowsCopilot" 'TurnOffWindowsCopilot' 1
Set-RegValue "$P\Windows\WindowsAI" 'DisableAIDataAnalysis' 1
Set-RegValue "$P\Windows\WindowsAI" 'AllowRecallEnablement' 0
Set-RegValue "$P\Windows\WindowsAI" 'TurnOffSavingSnapshots' 1
Set-RegValue "$P\Windows\WindowsAI" 'DisableClickToDo' 1
Set-RegValue "$UP\Windows\WindowsAI" 'DisableAIDataAnalysis' 1
Set-RegValue "$UP\Windows\WindowsAI" 'DisableClickToDo' 1
Set-RegValue 'HKLM:\SOFTWARE\Policies\WindowsNotepad' 'DisableAIFeatures' 1
# Paint sem recursos pesados de IA generativa (mantém o Paint tradicional leve funcionando)
$PaintPol = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Paint'
Set-RegValue $PaintPol 'DisableCocreator'      1
Set-RegValue $PaintPol 'DisableImageCreator'   1
Set-RegValue $PaintPol 'DisableGenerativeFill' 1
# Remove o recurso opcional Recall se vier habilitado (ex.: PCs Copilot+)
try {
    $recallFeat = Get-WindowsOptionalFeature -Online -FeatureName 'Recall' -ErrorAction SilentlyContinue
    if ($recallFeat -and $recallFeat.State -eq 'Enabled') {
        Disable-WindowsOptionalFeature -Online -FeatureName 'Recall' -NoRestart -ErrorAction Stop | Out-Null
        Write-Host '  Recurso opcional Recall desativado.' -ForegroundColor Gray
    }
} catch { Write-Warn "Recall opcional: $($_.Exception.Message)" }

# Continuidade entre dispositivos / Vincular ao Celular (políticas oficiais; não renomeia
# CrossDeviceResume.exe para evitar pop-up de arquivo não encontrado no login do Win11 26xxx)
if ($Config.DisableCrossDevice) {
    Set-RegValue "$P\Windows\System" 'EnableCdp' 0
    Set-RegValue "$CV\CrossDeviceResume\Configuration" 'IsResumeAllowed' 0
    Set-RegValue "$CV\CrossDeviceResume\Configuration" 'IsOneDriveResumeAllowed' 0
    Set-RegValue "$CV\CrossDeviceResume\Configuration\DynamicAppListing\onedrive" 'IsEnabled' 0
}

# Sensor de Armazenamento: limpa temporários e Lixeira a cada 30 dias (0 = nunca apaga Downloads)
if ($Config.EnableStorageSense) {
    $ss = "$P\Windows\StorageSense"
    Set-RegValue $ss 'AllowStorageSenseGlobal'                     1
    Set-RegValue $ss 'ConfigStorageSenseGlobalCadence'             30
    Set-RegValue $ss 'AllowStorageSenseTemporaryFilesCleanup'      1
    Set-RegValue $ss 'ConfigStorageSenseRecycleBinCleanupThreshold' 30
    Set-RegValue $ss 'ConfigStorageSenseDownloadsCleanupThreshold' 0
}

# Windows Update: baixa só via HTTP sem P2P, evita recursos experimentais antecipados e apps acompanhantes
Set-RegValue "$P\Windows\DeliveryOptimization" 'DODownloadMode' 0
Set-RegValue 'HKLM:\SOFTWARE\Microsoft\WindowsUpdate\UX\Settings' 'IsContinuousInnovationOptedIn' 0
Set-RegValue "$P\Windows\Device Metadata" 'PreventDeviceMetadataFromNetwork' 1

# Localização desligada (o fuso horário automático deixa de funcionar: ajuste-o manualmente)
Set-RegValue "$P\Windows\LocationAndSensors" 'DisableLocation' 1
Set-RegValue "$P\Windows\LocationAndSensors" 'DisableLocationScripting' 1
Set-RegValue "$P\Windows\LocationAndSensors" 'DisableWindowsLocationProvider' 1
Set-RegValue "$P\Windows\AppPrivacy" 'LetAppsAccessLocation' 2
$CS = 'SOFTWARE\Microsoft\Windows\CurrentVersion\CapabilityAccessManager\ConsentStore'
Set-RegValue "HKLM:\$CS\location" 'Value' 'Deny' -Type String
Set-RegValue "$U\$CS\location" 'Value' 'Deny' -Type String

# Câmera e microfone continuam liberados para aulas on-line (0 = o usuário decide por app)
foreach ($cap in 'webcam', 'microphone') {
    Set-RegValue "HKLM:\$CS\$cap" 'Value' 'Allow' -Type String
    Set-RegValue "$U\$CS\$cap" 'Value' 'Allow' -Type String
}
Set-RegValue "$P\Windows\AppPrivacy" 'LetAppsAccessCamera' 0
Set-RegValue "$P\Windows\AppPrivacy" 'LetAppsAccessMicrophone' 0

# Apps da Loja não rodam em segundo plano (efeito: apps da Loja fechados não mostram notificações)
Set-RegValue "$P\Windows\AppPrivacy" 'LetAppsRunInBackground' 2
Set-RegValue "$CV\BackgroundAccessApplications" 'GlobalUserDisabled' 1
Set-RegValue 'HKLM:\SOFTWARE\Policies\Google\Chrome' 'BackgroundModeEnabled' 0
Save-Backup

# ==============================================================================
# 4/9 MICROSOFT EDGE LEVE + BLOQUEIO DE ANÚNCIOS + uBLOCK ORIGIN LITE
#     (o Edge não é removido: o uBOL depende dele e o WebView2 do Office/Teams também)
# ==============================================================================
Write-Step '4/9 - Microsoft Edge leve para 4 GB + bloqueio de anúncios'
$Edge = 'HKLM:\SOFTWARE\Policies\Microsoft\Edge'

# Leveza: sem Startup Boost/segundo plano, abas adormecem após 3 min e Modo de Eficiência sempre ativo
Set-RegValue $Edge 'StartupBoostEnabled'   0
Set-RegValue $Edge 'BackgroundModeEnabled' 0
Set-RegValue $Edge 'SleepingTabsEnabled'   1
Set-RegValue $Edge 'SleepingTabsTimeout'   180
Set-RegValue $Edge 'EfficiencyMode'        2       # 2 = sempre ativo (economiza RAM e CPU em Celeron)
Set-RegValue $Edge 'EfficiencyModeOnPower' 1
# Minimalismo e foco: Nova Guia limpa (sem foto rotativa do dia, sem ícones/atalhos, sem feed MSN, sem
# "Pesquisas populares" na barra de endereços, sem mini-menu ao selecionar texto, sem barra lateral/Copilot/IA,
# compras, recomendações, Rewards, Coleções, Espaços de Trabalho, carteira e boas-vindas)
Set-RegValue $Edge 'HubsSidebarEnabled'              0
Set-RegValue $Edge 'StandaloneHubsSidebarEnabled'    0
Set-RegValue $Edge 'EdgeSidebarCustomizeEnabled'     0
Set-RegValue $Edge 'EdgeShoppingAssistantEnabled'    0
Set-RegValue $Edge 'ShowRecommendationsEnabled'      0
Set-RegValue $Edge 'NewTabPageContentEnabled'        0
Set-RegValue $Edge 'NewTabPageAllowedBackgroundTypes' 3      # 3 = desativa todas as fotos de fundo (Imagem do Dia e custom)
Set-RegValue $Edge 'NewTabPageQuickLinksEnabled'     0       # Remove todos os ícones/atalhos rápidos da Nova Guia
Set-RegValue $Edge 'NewTabPageHideDefaultTopSites'   1
Set-RegValue $Edge 'NewTabPageAppLauncherEnabled'    0
Set-RegValue $Edge 'NewTabPageBingChatEnabled'       0
Set-RegValue $Edge 'NewTabPagePrerenderEnabled'      0
Set-RegValue $Edge 'NewTabPageSearchBox'             'redirect' -Type String
Set-RegValue $Edge 'AddressBarTrendingSuggestEnabled' 0      # Remove "Pesquisas populares" ao clicar na barra de endereços
Set-RegValue $Edge 'EdgeWorkspacesEnabled'           0
Set-RegValue $Edge 'QuickSearchShowMiniMenu'         0       # Remove mini-menu flutuante ao selecionar texto em páginas/PDF
Set-RegValue $Edge 'ShowHomeButton'                  0
Set-RegValue $Edge 'ShowPDFDefaultRecommendationsEnabled' 0
Set-RegValue $Edge 'ShowMicrosoftRewards'            0
Set-RegValue $Edge 'EdgeCollectionsEnabled'          0
Set-RegValue $Edge 'WebWidgetAllowed'                0
Set-RegValue $Edge 'PromotionalTabsEnabled'          0
Set-RegValue $Edge 'SpotlightExperiencesAndRecommendationsEnabled' 0
Set-RegValue $Edge 'HideFirstRunExperience'          1
Set-RegValue $Edge 'PersonalizationReportingEnabled' 0
Set-RegValue $Edge 'DiagnosticData'                  0
Set-RegValue $Edge 'MetricsReportingEnabled'         0
Set-RegValue $Edge 'UserFeedbackAllowed'             0
Set-RegValue $Edge 'Edge3PSerpTelemetryEnabled'      0
Set-RegValue $Edge 'PaymentMethodQueryEnabled'       0
Set-RegValue $Edge 'ConfigureDoNotTrack'             1
Set-RegValue $Edge 'DefaultNotificationsSetting'     2       # Bloqueia pedidos de notificação de sites
Set-RegValue $Edge 'VisualSearchEnabled'             0
Set-RegValue $Edge 'TabServicesEnabled'              0
Set-RegValue $Edge 'EdgeFollowEnabled'               0
Set-RegValue $Edge 'CryptoWalletEnabled'             0
Set-RegValue $Edge 'GamerModeEnabled'                0
Set-RegValue $Edge 'EdgeDiscoverEnabled'             0
Set-RegValue $Edge 'ShowAcrobatSubscriptionButton'   0
# IA do Edge desativada nativamente (vale mesmo se o PC estiver sem internet / sem Win11Debloat)
Set-RegValue $Edge 'CopilotPageContext'              0
Set-RegValue $Edge 'CopilotCDPPageContext'           0
Set-RegValue $Edge 'EdgeEntraCopilotPageContext'     0
Set-RegValue $Edge 'Microsoft365CopilotChatIconEnabled' 0
Set-RegValue $Edge 'EdgeHistoryAISearchEnabled'      0
Set-RegValue $Edge 'ComposeInlineEnabled'            0
Set-RegValue $Edge 'GenAILocalFoundationalModelSettings' 1

# DNS criptografado (DoH) no Edge: Cloudflare Security (baixa latência no Brasil, sem logs, bloqueia
# malware/phishing sem quebrar sites de estudo; modo 'automatic' faz fallback em Wi-Fi com portal cativo).
if ($Config.ConfigureEdgeDnsOverHttps) {
    Set-RegValue $Edge 'DnsOverHttpsMode'      'automatic' -Type String
    Set-RegValue $Edge 'DnsOverHttpsTemplates' 'https://security.cloudflare-dns.com/dns-query' -Type String
}

if ($Config.ConfigureEdgeAdBlocker) {
    # Bloqueio nativo: anúncios intrusivos e pop-ups; prevenção de rastreamento Equilibrada (2),
    # porque a Estrita (3) costuma quebrar login de portais de estudo e players de aula
    Set-RegValue $Edge 'AdsSettingForIntrusiveAdsSites' 2
    Set-RegValue $Edge 'TrackingPrevention'             2
    Set-RegValue $Edge 'DefaultPopupsSetting'           2

    # uBlock Origin Lite (MV3) pela loja oficial do Edge. Usa o próximo índice livre da lista
    # para não sobrescrever extensões já forçadas por outra política.
    $uBolId    = 'cimighlppcgcoapaliogpjjdehbnofhn'
    $forceList = "$Edge\ExtensionInstallForcelist"
    $flKey     = Get-Item -LiteralPath $forceList -ErrorAction SilentlyContinue
    $flNames   = @(if ($flKey) { $flKey.GetValueNames() })
    if (-not ($flNames | Where-Object { "$($flKey.GetValue($_))" -like "$uBolId*" })) {
        $i = 1
        while ($flNames -contains "$i") { $i++ }
        Set-RegValue $forceList "$i" "$uBolId;https://edge.microsoft.com/extensionwebstorebase/v1/crx" -Type String
    }

    # Pré-configuração do uBOL: modo Optimal, sem aba de boas-vindas, bloqueio estrito, contador visível
    $uBolPolicy = "$Edge\3rdparty\extensions\$uBolId\policy"
    Set-RegValue $uBolPolicy 'defaultFiltering'    'optimal' -Type String
    Set-RegValue $uBolPolicy 'disableFirstRunPage' 1
    Set-RegValue $uBolPolicy 'strictBlockMode'     1
    Set-RegValue $uBolPolicy 'showBlockedCount'    1
}
Save-Backup

# ==============================================================================
# 5/9 SERVIÇOS, TAREFAS AGENDADAS E INICIALIZAÇÃO
#     Intocados: Defender, Windows Update (wuauserv, UsoSvc, BITS, DoSvc, WaaSMedicSvc), Loja,
#     conta Microsoft, áudio, câmera (FrameServer), impressão (Spooler), Bluetooth e rede.
# ==============================================================================
Write-Step '5/9 - Serviços, tarefas agendadas e inicialização'
$Services = @(
    'DiagTrack'                                  # Telemetria
    'dmwappushservice'                           # Roteamento de mensagens WAP (telemetria)
    'diagnosticshub.standardcollector.service'   # Coletor do Hub de Diagnóstico
    'diagsvc'                                    # Execução de diagnóstico
    'DPS'                                        # Política de diagnóstico (redundante com diagsvc desligado)
    'InventorySvc'                               # Avaliação de inventário e compatibilidade (Win11 24H2+)
    'whesvc'                                     # Integridade e experiências otimizadas (telemetria/testes)
    'TroubleshootingSvc'                         # Solução de problemas automática
    'WerSvc'                                     # Relatório de Erros do Windows
    'PcaSvc'                                     # Assistente de Compatibilidade de Programas
    'lfsvc'                                      # Geolocalização
    'MapsBroker'                                 # Mapas offline
    'TrkWks'                                     # Rastreamento de links distribuídos
    'RetailDemo'                                 # Modo demonstração de loja
    'Fax'
    'RemoteRegistry'                             # Registro remoto (superfície de ataque)
    'wisvc'                                      # Windows Insider
    'WMPNetworkSvc'                              # Compartilhamento do Windows Media Player
    'XblAuthManager', 'XblGameSave', 'XboxNetApiSvc', 'XboxGipSvc'
)
if ($Config.DisableWindowsSearch) { $Services += 'WSearch' }   # Obs.: o Outlook clássico perde a busca indexada
if ($Config.DisableCrossDevice)   { $Services += 'CDPSvc' }    # Plataforma de Dispositivos Conectados / Vincular ao Celular
foreach ($svc in $Services) { Set-ServiceStartup -Name $svc -Mode Disabled }

# Serviço de IA do Windows 11 24H2+: impede inicialização automática no boot (mantém em Manual)
Set-ServiceStartup -Name 'WSAIFabricSvc' -Mode Manual

# SysMain fica ATIVO: a compressão de memória depende dele, e com 4 GB ela evita paginar no disco.
Set-ServiceStartup -Name 'SysMain' -Mode Automatic
Start-Service -Name 'SysMain' -ErrorAction SilentlyContinue

# Tarefas de telemetria/diagnóstico. Atualização do Secure Boot (\PI\Secure-Boot-Update), Defender,
# Windows Update, Otimização de Unidades (TRIM) e o alerta de falha de disco ficam intactos.
@(
    '\Microsoft\Windows\Application Experience\Microsoft Compatibility Appraiser'
    '\Microsoft\Windows\Application Experience\Microsoft Compatibility Appraiser Exp'
    '\Microsoft\Windows\Application Experience\ProgramDataUpdater'
    '\Microsoft\Windows\Application Experience\MareBackup'
    '\Microsoft\Windows\Application Experience\StartupAppTask'
    '\Microsoft\Windows\Autochk\Proxy'
    '\Microsoft\Windows\CloudExperienceHost\CreateObjectTask'
    '\Microsoft\Windows\Customer Experience Improvement Program\Consolidator'
    '\Microsoft\Windows\Customer Experience Improvement Program\UsbCeip'
    '\Microsoft\Windows\Device Information\Device'
    '\Microsoft\Windows\Device Information\Device User'
    '\Microsoft\Windows\Diagnosis\RecommendedTroubleshootingScanner'
    '\Microsoft\Windows\Diagnosis\Scheduled'
    '\Microsoft\Windows\Diagnosis\UnexpectedCodepath'
    '\Microsoft\Windows\DiskDiagnostic\Microsoft-Windows-DiskDiagnosticDataCollector'
    '\Microsoft\Windows\Feedback\Siuf\DmClient'
    '\Microsoft\Windows\Feedback\Siuf\DmClientOnScenarioDownload'
    '\Microsoft\Windows\Flighting\FeatureConfig\BootstrapUsageDataReporting'
    '\Microsoft\Windows\Flighting\FeatureConfig\GovernedFeatureUsageProcessing'
    '\Microsoft\Windows\Flighting\FeatureConfig\UsageDataFlushing'
    '\Microsoft\Windows\Flighting\FeatureConfig\UsageDataReporting'
    '\Microsoft\Windows\Flighting\OneSettings\RefreshCache'
    '\Microsoft\Windows\Maintenance\WinSAT'
    '\Microsoft\Windows\Maps\MapsToastTask'
    '\Microsoft\Windows\Maps\MapsUpdateTask'
    '\Microsoft\Windows\NetTrace\GatherNetworkInfo'
    '\Microsoft\Windows\PI\Sqm-Tasks'
    '\Microsoft\Windows\Power Efficiency Diagnostics\AnalyzeSystem'
    '\Microsoft\Windows\RetailDemo\CleanupOfflineContent'
    '\Microsoft\Windows\Speech\SpeechModelDownloadTask'
    '\Microsoft\Windows\Sustainability\SustainabilityTelemetry'
    '\Microsoft\Windows\Windows Error Reporting\QueueReporting'
    '\Microsoft\XblGameSave\XblGameSaveTask'
) | ForEach-Object {
    $cut = $_.LastIndexOf('\') + 1
    Disable-TaskSafe -TaskPath $_.Substring(0, $cut) -TaskName $_.Substring($cut)
}
Get-ScheduledTask -TaskPath '\Microsoft\Office\' -ErrorAction SilentlyContinue |
    Where-Object { $_.TaskName -like '*Telemetry*' } |
    ForEach-Object { Disable-TaskSafe -TaskPath $_.TaskPath -TaskName $_.TaskName }

# Inicialização: desativa do mesmo jeito que o Gerenciador de Tarefas (StartupApproved). Nada é
# apagado; reative em Gerenciador de Tarefas > Aplicativos de inicialização.
if ($Config.CleanStartupApps) {
    $StartupPatterns = @('MicrosoftEdgeAutoLaunch', 'Teams', 'Spotify', 'Discord', 'Steam', 'EpicGames', 'Skype',
                         'Zoom', 'CCXProcess', 'AdobeAAMUpdater', 'Adobe Creative Cloud', 'iTunesHelper',
                         'Opera Browser Assistant', 'Cortana', 'Messenger', 'Webex')
    if ($Config.OneDriveMode -ne 'Keep') { $StartupPatterns += 'OneDrive' }
    Disable-RunEntriesMatching $StartupPatterns

    # Apps da Loja com tarefa de inicialização (Teams, Spotify, WhatsApp...): State 1 = desativado pelo usuário.
    # Preserva segurança (Defender/SecHealthUI) e utilitários de áudio/touchpad/vídeo do fabricante.
    $StartupKeepRegex = 'SecHealthUI|WindowsDefender|Realtek|Dolby|Waves|Nahimic|Synaptics|ELAN|Alps|Intel.*Graphics|AMD|NVIDIA|B&O|DTS'
    $appData = "$UC\Local Settings\Software\Microsoft\Windows\CurrentVersion\AppModel\SystemAppData"
    Get-ChildItem -LiteralPath $appData -ErrorAction SilentlyContinue | ForEach-Object {
        $pkgName = $_.PSChildName
        if ($pkgName -match $StartupKeepRegex) { return }
        Get-ChildItem -LiteralPath $_.PSPath -ErrorAction SilentlyContinue |
            Where-Object { $_.GetValue('State') -eq 2 } |
            ForEach-Object {
                Set-RegValue $_.PSPath 'State' 1
                Write-Host "  Inicialização desativada: $pkgName" -ForegroundColor Gray
            }
    }
}
Save-Backup

# ==============================================================================
# 6/9 DESEMPENHO: ENERGIA, EFEITOS VISUAIS, MEMÓRIA, VBS, NTFS E DEFENDER
# ==============================================================================
Write-Step '6/9 - Desempenho para 4 GB de RAM + Intel Celeron'
$GuidRx     = '[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}'
$HighPerf   = '8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c'
$BestPerfOv = 'ded574b5-45a0-4f42-8737-46345c09c238'
$Batteries  = @(Get-CimInstance -ClassName Win32_Battery -ErrorAction SilentlyContinue)
$HasBattery = $Batteries.Count -gt 0
$OnAcPower  = (-not $HasBattery) -or ($Batteries[0].BatteryStatus -ne 1)

if (((powercfg.exe /getactivescheme) -join ' ') -match $GuidRx) { $script:State.ActiveScheme = $Matches[0] }
$pwrReg = Get-ItemProperty -Path 'HKLM:\SYSTEM\CurrentControlSet\Control\Power' -ErrorAction SilentlyContinue
$script:State.HibernateEnabled = [bool]$pwrReg.HibernateEnabled
$script:State.HiberFileType    = $pwrReg.HiberFileType

# Energia: "Melhor desempenho" na tomada via API oficial powrprof.dll (no Win11 a chave PowerSchemes no
# registro é protegida para SYSTEM, então gravar direto no registro falha com Acesso Negado). Na bateria
# fica o padrão do Windows para evitar superaquecimento e drenagem rápida em Celeron.
if ($HasBattery) {
    powercfg.exe /setactive SCHEME_BALANCED | Out-Null     # o controle "Modo de energia" só vale no Equilibrado
}
try {
    Add-Type -Namespace W11Study -Name PowerApi -ErrorAction Stop -MemberDefinition @'
[DllImport("powrprof.dll", EntryPoint="PowerSetActiveOverlayScheme")]
public static extern uint PowerSetActiveOverlayScheme(ref Guid OverlaySchemeGuid);
[DllImport("powrprof.dll", EntryPoint="PowerGetActualOverlayScheme")]
public static extern uint PowerGetActualOverlayScheme(out Guid ActualOverlayGuid);
'@
    $curOv = [Guid]::Empty
    if ([W11Study.PowerApi]::PowerGetActualOverlayScheme([ref]$curOv) -eq 0) {
        $script:State.OverlayScheme = $curOv.ToString()
    }
    if ($OnAcPower) {
        $bestGuid = [Guid]$BestPerfOv
        $ovRc = [W11Study.PowerApi]::PowerSetActiveOverlayScheme([ref]$bestGuid)
        if ($ovRc -ne 0) { Write-Warn "Modo de energia (Melhor desempenho): código $ovRc" }
    }
} catch {
    Write-Warn "Modo de energia (API powrprof): $($_.Exception.Message)"
}
if ($HasBattery) {
    # Guarda a ação de bateria crítica atual para o Desfazer (o último valor hexadecimal é o da bateria)
    $batQuery = (powercfg.exe /query SCHEME_CURRENT SUB_BATTERY BATACTIONCRIT) -join ' '
    $script:State.BatActionCritDC = ([regex]::Matches($batQuery, '0x[0-9a-fA-F]{8}') | Select-Object -Last 1).Value
    powercfg.exe /hibernate on | Out-Null
    if ($LASTEXITCODE -ne 0) {
        Write-Warn 'Hibernação indisponível: a Inicialização Rápida não vai funcionar e a bateria crítica fica no padrão do fabricante.'
    } else {
        # Sem notificações, o aviso de bateria fraca some. Na bateria crítica o PC passa a hibernar, sem perder
        # o trabalho aberto. Isso exige o hiberfil.sys completo, recomendado em discos de 32 GB ou mais.
        $sysDrive = Get-CimInstance -ClassName Win32_LogicalDisk -Filter "DeviceID='$env:SystemDrive'" -ErrorAction SilentlyContinue
        if (-not $sysDrive -or $sysDrive.Size -lt 32GB) {
            Write-Warn 'Disco do sistema com menos de 32 GB (ou ilegível): a ação de bateria crítica ficou no padrão do fabricante.'
        } else {
            powercfg.exe /hibernate /type full | Out-Null
            if ($LASTEXITCODE -eq 0) {
                powercfg.exe /setdcvalueindex SCHEME_CURRENT SUB_BATTERY BATACTIONCRIT 2 | Out-Null
                powercfg.exe /setactive SCHEME_CURRENT | Out-Null
            } else {
                Write-Warn 'Não foi possível usar o hiberfil.sys completo (pouco espaço livre?): a ação de bateria crítica ficou no padrão do fabricante.'
            }
        }
    }
} else {
    # Desktop/mini PC: Alto Desempenho (GUID oficial SCHEME_MIN; recriado se o fabricante o removeu)
    if (((powercfg.exe /list) -join ' ') -notmatch $HighPerf) { powercfg.exe /duplicatescheme $HighPerf $HighPerf | Out-Null }
    powercfg.exe /setactive $HighPerf | Out-Null
    if (((powercfg.exe /getactivescheme) -join ' ') -notmatch $HighPerf) { powercfg.exe /setactive SCHEME_BALANCED | Out-Null }
    # hiberfil.sys reduzido (cerca de 20% da RAM): libera disco e mantém a Inicialização Rápida
    powercfg.exe /hibernate on | Out-Null
    if ($LASTEXITCODE -ne 0) {
        Write-Warn 'Hibernação indisponível: a Inicialização Rápida não vai funcionar.'
    } else {
        powercfg.exe /hibernate /type reduced | Out-Null
        if ($LASTEXITCODE -ne 0) { Write-Warn 'hiberfil.sys não foi reduzido (tamanho fixado por outra ferramenta?). A Inicialização Rápida funciona mesmo assim.' }
    }
}
# Inicialização Rápida LIGADA: encurta o boot a frio (a Microsoft mediu 30% a 70% na maioria dos PCs).
# Depois de atualizar drivers ou o Windows, use "Reiniciar": ele sempre faz o boot completo.
Set-RegValue 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Power' 'HiberbootEnabled' 1
# App em primeiro plano (Word, PDF, navegador) com prioridade sobre o segundo plano
Set-RegValue 'HKLM:\SYSTEM\CurrentControlSet\Control\PriorityControl' 'Win32PrioritySeparation' 0x26

# Efeitos visuais em "melhor desempenho", mantendo ClearType e miniaturas.
$Desk = "$U\Control Panel\Desktop"
Set-RegValue $Desk 'UserPreferencesMask' ([byte[]](0x90, 0x12, 0x03, 0x80, 0x10, 0x00, 0x00, 0x00)) -Type Binary
Set-RegValue $Desk 'DragFullWindows'   '0' -Type String
Set-RegValue $Desk 'MenuShowDelay'     '0' -Type String
Set-RegValue $Desk 'FontSmoothing'     '2' -Type String
Set-RegValue $Desk 'FontSmoothingType' 2
Set-RegValue "$Desk\WindowMetrics" 'MinAnimate' '0' -Type String
Set-RegValue $Adv 'ListviewAlphaSelect' 0
Set-RegValue $Adv 'ListviewShadow'      0
Set-RegValue $Adv 'TaskbarAnimations'   0
Set-RegValue $Adv 'IconsOnly'           0
Set-RegValue "$CV\Explorer\VisualEffects" 'VisualFXSetting' 3     # 3 = personalizado (os valores acima)
Set-RegValue "$U\Software\Microsoft\Windows\DWM" 'EnableAeroPeek' 0
Set-RegValue "$CV\Themes\Personalize" 'EnableTransparency' 0
# "Finalizar tarefa" no clique direito da barra de tarefas: fecha app travado sem abrir o Gerenciador
Set-RegValue "$Adv\TaskbarDeveloperSettings" 'TaskbarEndTask' 1

# Memória: compressão LIGADA (evita paginar no eMMC/HDD) e sem pré-carregar apps da Loja
try {
    $mm = Get-MMAgent -ErrorAction Stop
    $script:State.MMAgent = [ordered]@{ MemoryCompression = $mm.MemoryCompression; ApplicationPrelaunch = $mm.ApplicationPrelaunch }
    if (-not $mm.MemoryCompression) { Enable-MMAgent -MemoryCompression -ErrorAction Stop }
    if ($mm.ApplicationPrelaunch)   { Disable-MMAgent -ApplicationPrelaunch -ErrorAction Stop }
} catch { Write-Warn "MMAgent: $($_.Exception.Message)" }

# Arquivo de paginação é obrigatório com 4 GB: só é corrigido se alguém o tiver desativado
$cs = Get-CimInstance -ClassName Win32_ComputerSystem
if (-not $cs.AutomaticManagedPagefile -and -not (Get-CimInstance -ClassName Win32_PageFileSetting -ErrorAction SilentlyContinue)) {
    Set-CimInstance -InputObject $cs -Property @{ AutomaticManagedPagefile = $true } -ErrorAction SilentlyContinue
    $script:State.PagefileReenabled = $true
    Write-Host 'Arquivo de paginação reativado (gerenciado pelo sistema).' -ForegroundColor Yellow
}

# Agrupa serviços em menos processos svchost (o Windows já faz isso sozinho abaixo de 3,5 GB).
# Ganho: dezenas a centenas de MB de RAM. Custo: serviços do mesmo grupo dividem processo (menos isolamento).
if ($Config.GroupSvchost -and $cs.TotalPhysicalMemory -le 6GB) {
    Set-RegValue 'HKLM:\SYSTEM\CurrentControlSet\Control' 'SvcHostSplitThresholdInKB' ([int](8GB / 1KB))
}

# VBS/HVCI ("Integridade da memória"): em 'Auto', desativa VBS e HVCI em PCs com <= 6 GB de RAM
# (economiza ~150-300 MB de RAM não paginável) ou em CPUs sem MBEC (onde HVCI é emulado e muito lento).
# Defender, Firewall, SmartScreen e Windows Update continuam 100% ativos.
$dg = Get-CimInstance -Namespace 'root\Microsoft\Windows\DeviceGuard' -ClassName Win32_DeviceGuard -ErrorAction SilentlyContinue
$vbsOn   = [bool]($dg -and ($dg.VirtualizationBasedSecurityStatus -gt 0))
$hvciOn  = [bool]($dg -and ($dg.SecurityServicesRunning -contains 2))
$hasMbec = [bool]($dg -and ($dg.AvailableSecurityProperties -contains 7))
$lowRam  = [bool]($cs.TotalPhysicalMemory -le 6GB)
$script:State.Vbs = [ordered]@{ Mode = $Config.VbsMode; VbsRunning = $vbsOn; HvciRunning = $hvciOn; Mbec = $hasMbec; LowRam = $lowRam }
$DG = 'HKLM:\SYSTEM\CurrentControlSet\Control\DeviceGuard'
switch ($Config.VbsMode) {
    'Disable' {
        Set-RegValue $DG 'EnableVirtualizationBasedSecurity' 0
        Set-RegValue "$DG\Scenarios\HypervisorEnforcedCodeIntegrity" 'Enabled' 0
        Write-Host 'VBS e HVCI desativados (VbsMode = Disable).' -ForegroundColor Yellow
    }
    'Auto' {
        if (($vbsOn -or $hvciOn) -and ($lowRam -or -not $hasMbec)) {
            Set-RegValue $DG 'EnableVirtualizationBasedSecurity' 0
            Set-RegValue "$DG\Scenarios\HypervisorEnforcedCodeIntegrity" 'Enabled' 0
            $motivo = if ($lowRam -and -not $hasMbec) { 'RAM <= 6 GB e CPU sem MBEC' } elseif ($lowRam) { 'RAM <= 6 GB (economiza ~150-300 MB de RAM)' } else { 'CPU sem MBEC (emulação lenta)' }
            Write-Host "VBS e HVCI desativados ($motivo). Defender e Firewall continuam ativos." -ForegroundColor Yellow
        } else {
            Write-Host 'VBS/HVCI mantidos (já desligados ou hardware com RAM > 6 GB e MBEC).' -ForegroundColor Gray
        }
    }
}

# NTFS: não grava "último acesso" a cada leitura (menos escrita em eMMC/HDD).
# Usa fsutil (grava o bitmask oficial 0x80000001 no Windows 10/11) após registrar o valor original no backup.
$fsKey = 'HKLM:\SYSTEM\CurrentControlSet\Control\FileSystem'
Backup-RegValue -Path $fsKey -Name 'NtfsDisableLastAccessUpdate'
fsutil.exe behavior set disablelastaccess 1 | Out-Null
if ($LASTEXITCODE -ne 0) {
    Set-RegValue $fsKey 'NtfsDisableLastAccessUpdate' (-2147483647)   # 0x80000001
}

# Defender continua com proteção em tempo real; só as verificações agendadas pesam menos no Celeron
try {
    $mp = Get-MpPreference -ErrorAction Stop
    $script:State.Defender = [ordered]@{ ScanAvgCPULoadFactor = $mp.ScanAvgCPULoadFactor; EnableLowCpuPriority = $mp.EnableLowCpuPriority }
    Set-MpPreference -ScanAvgCPULoadFactor 30 -EnableLowCpuPriority $true -ErrorAction Stop
} catch { Write-Warn "Defender (carga das verificações): $($_.Exception.Message)" }

# Armazenamento Reservado: em discos pequenos (<= 128 GB) libera até ~7 GB sem usar CompactOS nem impedir updates
$script:State.ReservedStorageDisabled = $false
if ($Config.DisableReservedStorage) {
    $sysDisk = Get-CimInstance -ClassName Win32_LogicalDisk -Filter "DeviceID='$env:SystemDrive'" -ErrorAction SilentlyContinue
    if ($sysDisk -and $sysDisk.Size -le 128GB) {
        $rsOut = (& "$env:SystemRoot\System32\dism.exe" /Online /Get-ReservedStorageState 2>&1) -join ' '
        if ($rsOut -match 'habilitado|enabled') {
            & "$env:SystemRoot\System32\dism.exe" /Online /Set-ReservedStorageState /State:Disabled | Out-Null
            if ($LASTEXITCODE -eq 0) {
                $script:State.ReservedStorageDisabled = $true
                Write-Host 'Armazenamento reservado desativado (espaço extra liberado no disco do sistema).' -ForegroundColor Green
            } else {
                Write-Warn "Não foi possível desativar o armazenamento reservado (DISM código $LASTEXITCODE)."
            }
        }
    }
}

# Desativa o SearchHost.exe (~380 MB de RAM com WebView2) e oculta a barra de pesquisa na barra de tarefas.
# O Menu Iniciar continua abrindo normalmente; 100% reversível pelo Desfazer-Otimizacao.ps1.
if ($Config.DisableSearchHost) {
    Set-RegValue "$CV\Search" 'SearchboxTaskbarMode' 0
    [void](Disable-SystemAppExecutable -PackagePrefix 'MicrosoftWindows.Client.CBS_' -ExeName 'SearchHost.exe')
}
Save-Backup

# ==============================================================================
# 7/9 WIN11DEBLOAT (OPCIONAL): versão fixa, hash conferido, processo separado com tempo-limite
#     Roda após as etapas nativas para complementar remoção de apps OEM/terceiros e ajustes extras
#     (como stubs ms-gamebar e opção "Show Gallery") sem contaminar o registro.json original.
# ==============================================================================
$WD = $Config.Win11Debloat
$script:State.Win11Debloat = 'desligado'
if ($WD.Enabled) {
    Write-Step "7/9 - Win11Debloat $($WD.Version) (Raphire, licença MIT)"
    $wdDir = Join-Path $BackupDir 'win11debloat'      # pasta onde só administradores escrevem
    $wdZip = Join-Path $wdDir 'Win11Debloat.zip'
    $wdLog = Join-Path $BackupDir 'Win11Debloat.log'
    $wdStarted = $false
    try {
        # Com RemoveBloatwareApps = $false nenhum app é removido, nem pelo Win11Debloat
        $wdSwitches = @($WD.Switches)
        $wdApps     = @($WD.Apps)
        if (-not $Config.RemoveBloatwareApps) {
            $wdSwitches = @($wdSwitches | Where-Object { $_ -notin 'RemoveGamingApps', 'DisableWidgets', 'DisableBing', 'DisableCopilot' })
            $wdApps     = @()
        }
        # Sem nenhuma opção nem app ele abriria a interface gráfica e ficaria esperando alguém
        if ($wdSwitches.Count -eq 0 -and $wdApps.Count -eq 0) { throw 'nenhuma opção nem app configurado.' }

        New-Item -Path $wdDir -ItemType Directory -Force | Out-Null
        [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
        $wdUrl = "https://github.com/Raphire/Win11Debloat/releases/download/$($WD.Version)/Win11Debloat.zip"
        Invoke-WebRequest -Uri $wdUrl -OutFile $wdZip -UseBasicParsing -TimeoutSec 180 -ErrorAction Stop

        if (-not (Test-Path -LiteralPath $wdZip)) { throw 'o arquivo baixado sumiu (antivírus?); nada foi executado.' }
        # Integridade: o hash esperado fica neste script, não no release (que pode ser trocado depois de publicado)
        $wdHash = (Get-FileHash -LiteralPath $wdZip -Algorithm SHA256).Hash
        if ($wdHash -ne $WD.Sha256) { throw "SHA-256 diferente do esperado ($wdHash); nada foi executado." }
        Expand-Archive -LiteralPath $wdZip -DestinationPath $wdDir -Force -ErrorAction Stop
        $wdScript = Get-Item -LiteralPath (Join-Path $wdDir "Win11Debloat-$($WD.Version)\Win11Debloat.ps1") -ErrorAction SilentlyContinue
        if (-not $wdScript) { throw 'Win11Debloat.ps1 não encontrado no pacote.' }

        # Uma opção inexistente faria o Win11Debloat recusar a execução inteira: confere antes e avisa
        $wdParams  = (Get-Command -Name $wdScript.FullName -ErrorAction Stop).Parameters.Keys
        $wdMissing = @($wdSwitches | Where-Object { $wdParams -notcontains $_ })
        if ($wdMissing.Count) { throw "opções que não existem na versão $($WD.Version): $($wdMissing -join ', ')" }

        $wdArgs = @('-NoProfile', '-NonInteractive', '-ExecutionPolicy', 'Bypass', '-File', "`"$($wdScript.FullName)`"",
                    '-Silent', '-SkipExplorerRestart', '-Language', 'en-US', '-LogPath', "`"$BackupDir`"")
        # Com ponto de restauração, dispensa o backup próprio dele (que aborta tudo se uma chave não puder ser
        # lida). Sem ponto de restauração, mantém esse backup: é a única forma de desfazer o que ele mudar.
        if ($script:State.RestorePoint) { $wdArgs += '-SkipRegistryBackup' }
        else { Write-Warn 'Sem ponto de restauração: o Win11Debloat fará o próprio backup do registro.' }
        $wdArgs += @($wdSwitches | ForEach-Object { "-$_" })

        if ($wdApps.Count) {
            # IDs fora do Config\Apps.json são ignorados pelo Win11Debloat sem contar como falha: avisa aqui
            $appsJson = Get-Content -LiteralPath (Join-Path $wdScript.DirectoryName 'Config\Apps.json') -Raw -ErrorAction SilentlyContinue
            $wdUnknown = @($wdApps | Where-Object { $appsJson -notmatch [regex]::Escape("`"$_`"") })
            if ($wdUnknown.Count) { Write-Warn "Apps fora da lista do Win11Debloat (serão ignorados): $($wdUnknown -join ', ')" }
            $wdArgs += @('-RemoveApps', '-Apps', "`"$($wdApps -join ',')`"")
        }

        # Elevado por outra conta (ou rodando como SYSTEM): aponta para o perfil de quem usa o PC
        if ($UserSid -ne $CurrentSid) {
            try {
                $wdUser = ([Security.Principal.SecurityIdentifier]$UserSid).Translate([Security.Principal.NTAccount]).Value.Split('\')[-1]
                $wdArgs += @('-User', "`"$wdUser`"")
            } catch { Write-Warn "Não foi possível resolver o nome da conta $UserSid; o Win11Debloat usará a conta que aprovou o UAC." }
        }

        $wdPs = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
        Write-Host 'Executando o Win11Debloat em uma janela separada (minimizada)...' -ForegroundColor Gray
        $wdProc = Start-Process -FilePath $wdPs -ArgumentList ($wdArgs -join ' ') -WindowStyle Minimized -PassThru -ErrorAction Stop
        $null = $wdProc.Handle    # guarda o handle: sem isso o PowerShell 5.1 pode perder o código de saída
        $wdStarted = $true
        if (-not $wdProc.WaitForExit([int]$WD.TimeoutMinutes * 60000)) {
            taskkill.exe /PID $wdProc.Id /T /F | Out-Null
            throw "passou de $($WD.TimeoutMinutes) minutos e foi encerrado (algum aviso pode ter travado a execução)."
        }

        # Ele sai com código 0 mesmo quando parte falha: o resultado real está nos contadores do log
        $wdLines    = @(if (Test-Path -LiteralPath $wdLog) { Get-Content -LiteralPath $wdLog -ErrorAction SilentlyContinue })
        # O prefixo "WARNING:" sai traduzido no Windows em português; o texto da mensagem é sempre em inglês
        $wdFailures = @($wdLines | Where-Object { $_ -match '\d+ (app removal|feature change)\(s\) failed\.|Unable to verify if all apps were uninstalled' })
        if ($wdProc.ExitCode -ne 0) {
            Write-Warn "Win11Debloat terminou com código $($wdProc.ExitCode). Veja $wdLog"
        } elseif (-not ($wdLines -match 'Script completed!')) {
            Write-Warn "Win11Debloat não chegou ao fim normalmente. Veja $wdLog"
        }
        foreach ($line in $wdFailures) { Write-Warn "Win11Debloat: $line" }
        $script:State.Win11Debloat = "executado (código $($wdProc.ExitCode); $($wdFailures.Count) linha(s) de falha no log)"
        Write-Host "Win11Debloat concluído. Log: $wdLog" -ForegroundColor Green
    } catch {
        if ($wdStarted) {
            $script:State.Win11Debloat = "interrompido: $($_.Exception.Message) (pode ter aplicado parte das mudanças)"
            Write-Warn "Win11Debloat interrompido: $($_.Exception.Message) Parte das mudanças pode ter sido aplicada; o restante do script segue normalmente."
        } else {
            $script:State.Win11Debloat = "não executado: $($_.Exception.Message)"
            Write-Warn "Win11Debloat não executado: $($_.Exception.Message) Os ajustes nativos já foram aplicados normalmente."
        }
    }
    Save-Backup
}

# ==============================================================================
# 8/9 ATUALIZAÇÃO DE APLICATIVOS (WINGET) E DO WINDOWS (WINDOWS UPDATE NATIVO)
#     Roda após a remoção de bloatware (para não atualizar apps removidos) e antes do DISM/reboot.
# ==============================================================================
$script:State.WingetUpgrade  = 'desligado'
$script:State.WindowsUpdate  = 'desligado'
$wuRebootNeeded              = $false
if ($Config.UpdateAppsWithWinget -or $Config.InstallWindowsUpdates) {
    Write-Step '8/9 - Atualizando aplicativos (winget) e o Windows (Windows Update)'
}

if ($Config.UpdateAppsWithWinget) {
    Write-Host 'Verificando atualizações de aplicativos via winget...' -ForegroundColor Gray
    function Find-WingetExe {
        $cmd = Get-Command winget.exe -ErrorAction SilentlyContinue
        if ($cmd) { return $cmd.Source }
        $ownAlias = Join-Path $env:LOCALAPPDATA 'Microsoft\WindowsApps\winget.exe'
        if (Test-Path -LiteralPath $ownAlias) { return $ownAlias }
        # Fallback para o binário real em ProgramFiles\WindowsApps (funciona mesmo ao elevar com outra conta admin/SYSTEM;
        # o alias WindowsApps de outro perfil retorna "Não é possível o acesso ao arquivo pelo sistema").
        $pkgBin = Resolve-Path "$env:ProgramFiles\WindowsApps\Microsoft.DesktopAppInstaller_*_8wekyb3d8bbwe\winget.exe" -ErrorAction SilentlyContinue |
            Sort-Object Path -Descending | Select-Object -First 1
        if ($pkgBin) { return $pkgBin.Path }
        return $null
    }
    $wingetExe = Find-WingetExe
    if (-not $wingetExe) {
        $script:State.WingetUpgrade = 'indisponível (winget.exe não encontrado)'
        Write-Warn 'winget.exe não encontrado neste sistema. Atualização de aplicativos pulada.'
    } else {
        try {
            $wgArgs      = 'upgrade --all --silent --accept-package-agreements --accept-source-agreements --disable-interactivity'
            $wgTimeoutMs = [int]$Config.WingetTimeoutMinutes * 60000
            $wgCode      = 0
            # Até 2 tentativas: quando o próprio AppInstaller/winget se atualiza durante o upgrade,
            # ele encerra com -2147467260 (0x80004004); a 2ª tentativa conclui os pacotes restantes.
            for ($attempt = 1; $attempt -le 2; $attempt++) {
                $wgProc = Start-Process -FilePath $wingetExe -ArgumentList $wgArgs -NoNewWindow -PassThru -ErrorAction Stop
                $null = $wgProc.Handle
                if (-not $wgProc.WaitForExit($wgTimeoutMs)) {
                    taskkill.exe /PID $wgProc.Id /T /F | Out-Null
                    throw "passou de $($Config.WingetTimeoutMinutes) minutos e foi encerrado."
                }
                $wgCode = $wgProc.ExitCode
                if ($wgCode -eq -2147467260 -and $attempt -eq 1) {
                    Write-Host 'winget atualizou a si mesmo (AppInstaller); retomando para concluir os demais aplicativos...' -ForegroundColor Gray
                    Start-Sleep -Seconds 3
                    $newWg = Find-WingetExe
                    if ($newWg) { $wingetExe = $newWg }
                    continue
                }
                break
            }
            # Códigos normais do winget quando não há atualizações pendentes ou pacote já está atualizado
            $wgOkCodes = @(0, -1978335189, -1978335212, -1978335135, -1978335216)
            if ($wgOkCodes -contains $wgCode) {
                $script:State.WingetUpgrade = "concluído (código $wgCode)"
                Write-Host "winget upgrade finalizado com sucesso (código $wgCode)." -ForegroundColor Green
            } else {
                $script:State.WingetUpgrade = "concluído com ressalvas (código $wgCode)"
                Write-Warn "winget upgrade terminou com código $wgCode (algum app pode ter falhado ao atualizar)."
            }
        } catch {
            $script:State.WingetUpgrade = "erro: $($_.Exception.Message)"
            Write-Warn "winget upgrade: $($_.Exception.Message)"
        }
    }
    Save-Backup
}

if ($Config.InstallWindowsUpdates) {
    Write-Host 'Buscando e instalando atualizações do Windows (Windows Update nativo)...' -ForegroundColor Gray
    try {
        Start-Service -Name 'wuauserv' -ErrorAction SilentlyContinue
        $wuSession  = New-Object -ComObject Microsoft.Update.Session
        $wuSearcher = $wuSession.CreateUpdateSearcher()
        $wuSearch   = $wuSearcher.Search('IsInstalled=0 and IsHidden=0')
        $toInstall  = New-Object -ComObject Microsoft.Update.UpdateColl

        foreach ($upd in $wuSearch.Updates) {
            if ($upd.InstallationBehavior -and $upd.InstallationBehavior.CanRequestUserInput) {
                Write-Host "  Pulando atualização interativa: $($upd.Title)" -ForegroundColor Gray
                continue
            }
            if (-not $upd.EulaAccepted) { $upd.AcceptEula() }
            [void]$toInstall.Add($upd)
        }

        if ($toInstall.Count -eq 0) {
            $script:State.WindowsUpdate = 'sistema já atualizado (0 pendentes)'
            Write-Host 'Windows já está atualizado (nenhuma atualização pendente).' -ForegroundColor Green
        } else {
            Write-Host "Atualizações encontradas: $($toInstall.Count)" -ForegroundColor Cyan
            $idx = 0
            $installedOk = 0
            $failedCount = 0
            foreach ($u in $toInstall) {
                $idx++
                Write-Host "  [$idx/$($toInstall.Count)] $($u.Title)" -ForegroundColor Gray
                $single = New-Object -ComObject Microsoft.Update.UpdateColl
                [void]$single.Add($u)
                if (-not $u.IsDownloaded) {
                    $dl = $wuSession.CreateUpdateDownloader()
                    $dl.Updates = $single
                    [void]$dl.Download()
                }
                if (-not $u.IsDownloaded) {
                    $failedCount++
                    Write-Warn "  Falha ao baixar: $($u.Title)"
                    continue
                }
                $inst = $wuSession.CreateUpdateInstaller()
                $inst.Updates = $single
                $res = $inst.Install()
                if ($res.RebootRequired) { $wuRebootNeeded = $true }
                if ($res.ResultCode -in 2, 3) {
                    $installedOk++
                    Write-Host "    -> Instalada (reboot necessário: $($res.RebootRequired))" -ForegroundColor DarkGreen
                } else {
                    $failedCount++
                    Write-Warn "  Falha ao instalar $($u.Title) (código $($res.ResultCode))."
                }
            }
            $script:State.WindowsUpdate = "$installedOk/$($toInstall.Count) instalada(s) (falhas=$failedCount; reboot=$wuRebootNeeded)"
            Write-Host "Windows Update concluído: $installedOk/$($toInstall.Count) instalada(s). Reinicialização necessária: $wuRebootNeeded." -ForegroundColor Green
        }
    } catch {
        $script:State.WindowsUpdate = "erro: $($_.Exception.Message)"
        Write-Warn "Windows Update: $($_.Exception.Message)"
    }
    Save-Backup
}

# ==============================================================================
# 9/9 LIMPEZA, SCRIPT DE DESFAZER E REINICIALIZAÇÃO
# ==============================================================================
Write-Step '9/9 - Limpeza e finalização'
# Temporários com mais de 1 dia (arquivos em uso são ignorados). O Prefetch NÃO é mais apagado:
# apagá-lo deixa o boot e a abertura de programas mais lentos até o Windows recriá-lo.
$tempDirs = @("$env:SystemRoot\Temp", $env:TEMP)
if ($UserProfileDir) { $tempDirs += Join-Path $UserProfileDir 'AppData\Local\Temp' }
$cutoff = (Get-Date).AddDays(-1)
foreach ($dir in ($tempDirs | Select-Object -Unique)) {
    if (-not (Test-Path -LiteralPath $dir)) { continue }
    Get-ChildItem -LiteralPath $dir -Recurse -Force -File -ErrorAction SilentlyContinue |
        Where-Object { $_.LastWriteTime -lt $cutoff } |
        Remove-Item -Force -ErrorAction SilentlyContinue
}

# Se o Windows Update instalou uma atualização cumulativa que exige reinicialização, o DISM não pode
# rodar antes do reboot (erro 0x800f0806) e a atualização pode restaurar o SearchHost.exe durante o reboot.
# Nesse caso agenda uma tarefa única como SYSTEM no próximo boot (que se auto-remove ao terminar).
$cbsPending = Test-Path -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending'
if ($wuRebootNeeded -or $cbsPending) {
    $postPath = Join-Path $BackupDir 'Pos-Update.ps1'
    $postLog  = Join-Path $BackupDir 'pos-update.log'
    $doSearch = if ($Config.DisableSearchHost) { '$true' } else { '$false' }
    $doDism   = if ($Config.CleanWinSxS)       { '$true' } else { '$false' }
    $postCode = @"
Start-Transcript -Path '$postLog' -Force | Out-Null
Start-Sleep -Seconds 15
if ($doSearch) {
    `$pkgDir = Get-ChildItem -LiteralPath "`$env:SystemRoot\SystemApps" -Directory -Filter 'MicrosoftWindows.Client.CBS_*' -ErrorAction SilentlyContinue | Select-Object -First 1
    if (`$pkgDir) {
        `$exe = Join-Path `$pkgDir.FullName 'SearchHost.exe'
        `$bak = "`$exe.disabled"
        if (Test-Path -LiteralPath `$exe) {
            takeown.exe /f "`$exe" /a | Out-Null
            icacls.exe "`$exe" /grant '*S-1-5-32-544:F' | Out-Null
            Get-Process -Name SearchHost -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
            Start-Sleep -Milliseconds 400
            if (Test-Path -LiteralPath `$bak) { Remove-Item -LiteralPath `$bak -Force -ErrorAction SilentlyContinue }
            Move-Item -LiteralPath `$exe -Destination `$bak -Force -ErrorAction SilentlyContinue
            Write-Host 'SearchHost.exe re-desativado após atualização cumulativa.'
        }
    }
}
if ($doDism) {
    & "`$env:SystemRoot\System32\dism.exe" /Online /Cleanup-Image /StartComponentCleanup /NoRestart
    Write-Host "DISM pós-update finalizado (código `$LASTEXITCODE)."
}
Unregister-ScheduledTask -TaskName 'Win11CeleronStudy-PosUpdate' -Confirm:`$false -ErrorAction SilentlyContinue
Stop-Transcript | Out-Null
"@
    [IO.File]::WriteAllText($postPath, $postCode, [System.Text.UTF8Encoding]::new($true))
    try {
        $pAct = New-ScheduledTaskAction -Execute "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -Argument "-NoProfile -ExecutionPolicy Bypass -File `"$postPath`""
        $pTrg = New-ScheduledTaskTrigger -AtStartup
        $pPrn = New-ScheduledTaskPrincipal -UserId 'SYSTEM' -LogonType ServiceAccount -RunLevel Highest
        $pSet = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable
        Register-ScheduledTask -TaskName 'Win11CeleronStudy-PosUpdate' -Action $pAct -Trigger $pTrg -Principal $pPrn -Settings $pSet -Force | Out-Null
        $script:State.PostUpdateTaskScheduled = $true
        Write-Host 'Reinicialização pendente do Windows Update detectada: limpeza DISM e reaplicação do SearchHost agendadas automaticamente para o próximo boot.' -ForegroundColor Cyan
    } catch {
        Write-Warn "Não foi possível agendar limpeza pós-update: $($_.Exception.Message)"
    }
} elseif ($Config.CleanWinSxS) {
    Write-Host 'Limpando componentes antigos (DISM). Em um Celeron pode levar de 10 a 30 minutos...' -ForegroundColor Gray
    & "$env:SystemRoot\System32\dism.exe" /Online /Cleanup-Image /StartComponentCleanup /NoRestart
    Write-Host "DISM finalizado (código $LASTEXITCODE)." -ForegroundColor Gray
}

# Script de desfazer: lê os JSON desta pasta e devolve cada valor ao estado anterior
$undoScript = @'
# Desfazer-Otimizacao.ps1 - gerado por Invoke-Win11CeleronStudy.ps1
# Restaura registro, serviços, tarefas agendadas, plano de energia, MMAgent e Defender.
param(
    [switch]$Relaunched
)
$me      = [Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
$isAdmin = $me.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
$isWow64 = [Environment]::Is64BitOperatingSystem -and -not [Environment]::Is64BitProcess
$isCore  = $PSVersionTable.PSEdition -eq 'Core'
if (-not $isAdmin -or $isWow64 -or $isCore) {
    if ($Relaunched) {
        Write-Warning 'Não foi possível abrir o PowerShell 5.1 de 64 bits como administrador.'
        Start-Sleep -Seconds 10
        exit 1
    }
    $psDir = if ($isWow64) { 'Sysnative' } else { 'System32' }
    $psExe = Join-Path $env:SystemRoot "$psDir\WindowsPowerShell\v1.0\powershell.exe"
    Start-Process -FilePath $psExe -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`" -Relaunched" -Verb RunAs
    exit 0
}

$dir = $PSScriptRoot
function Read-Json ([string]$Name) {
    $file = Join-Path $dir $Name
    if (Test-Path -LiteralPath $file) {
        $data = Get-Content -LiteralPath $file -Raw -Encoding UTF8 | ConvertFrom-Json
        foreach ($item in $data) { $item }
    }
}

Write-Host 'Restaurando registro...' -ForegroundColor Cyan
foreach ($e in (Read-Json 'registro.json')) {
    try {
        if ($e.Existed) {
            if (-not (Test-Path -LiteralPath $e.Path)) { New-Item -Path $e.Path -Force | Out-Null }
            $v = if ($null -eq $e.Value) { '' } else { [string]$e.Value }
            if     ($e.Type -eq 'Binary')      { $v = if ($null -eq $e.Value) { [byte[]]@() } else { [byte[]]@($e.Value) } }
            elseif ($e.Type -eq 'MultiString') { $v = if ($null -eq $e.Value) { [string[]]@() } else { [string[]]@($e.Value) } }
            elseif ($e.Type -eq 'DWord')       { $v = [int]$e.Value }
            elseif ($e.Type -eq 'QWord')       { $v = [long]$e.Value }
            New-ItemProperty -LiteralPath $e.Path -Name $e.Name -Value $v -PropertyType $e.Type -Force | Out-Null
        } else {
            Remove-ItemProperty -LiteralPath $e.Path -Name $e.Name -ErrorAction SilentlyContinue
        }
    } catch { Write-Warning "$($e.Path)\$($e.Name): $($_.Exception.Message)" }
}

Write-Host 'Restaurando serviços...' -ForegroundColor Cyan
foreach ($s in (Read-Json 'servicos.json')) {
    $mode = $null
    switch ([int]$s.Start) {
        2 { $mode = if ($s.Delayed -eq 1) { 'delayed-auto' } else { 'auto' } }
        3 { $mode = 'demand' }
        4 { $mode = 'disabled' }
    }
    if ($mode) { sc.exe config $s.Name start= $mode | Out-Null }
}

Write-Host 'Reativando tarefas agendadas...' -ForegroundColor Cyan
foreach ($t in (Read-Json 'tarefas.json')) {
    Enable-ScheduledTask -TaskPath $t.TaskPath -TaskName $t.TaskName -ErrorAction SilentlyContinue | Out-Null
}

Write-Host 'Restaurando energia, memória e Defender...' -ForegroundColor Cyan
$st = Get-Content -LiteralPath (Join-Path $dir 'estado.json') -Raw -Encoding UTF8 | ConvertFrom-Json
if ($st.BatActionCritDC)  { powercfg.exe /setdcvalueindex SCHEME_BALANCED SUB_BATTERY BATACTIONCRIT ([Convert]::ToInt32($st.BatActionCritDC, 16)) | Out-Null }
if ($st.ActiveScheme)     { powercfg.exe /setactive $st.ActiveScheme | Out-Null }
if ($st.OverlayScheme) {
    try {
        Add-Type -Namespace W11StudyUndo -Name PowerApi -MemberDefinition '[DllImport("powrprof.dll")] public static extern uint PowerSetActiveOverlayScheme(ref Guid OverlaySchemeGuid);'
        $ovGuid = [Guid]$st.OverlayScheme
        [void][W11StudyUndo.PowerApi]::PowerSetActiveOverlayScheme([ref]$ovGuid)
    } catch { }
}
powercfg.exe /hibernate $(if ($st.HibernateEnabled) { 'on' } else { 'off' }) | Out-Null
if ($st.HibernateEnabled -and $st.HiberFileType) {
    $hType = if ([int]$st.HiberFileType -eq 1) { 'reduced' } else { 'full' }
    powercfg.exe /hibernate /type $hType | Out-Null
}
if ($st.MMAgent) {
    if ($st.MMAgent.ApplicationPrelaunch)    { Enable-MMAgent -ApplicationPrelaunch -ErrorAction SilentlyContinue }
    if (-not $st.MMAgent.MemoryCompression)  { Disable-MMAgent -MemoryCompression -ErrorAction SilentlyContinue }
}
if ($st.Defender) {
    Set-MpPreference -ScanAvgCPULoadFactor ([byte]$st.Defender.ScanAvgCPULoadFactor) -EnableLowCpuPriority ([bool]$st.Defender.EnableLowCpuPriority) -ErrorAction SilentlyContinue
}
if ($st.ReservedStorageDisabled) {
    & "$env:SystemRoot\System32\dism.exe" /Online /Set-ReservedStorageState /State:Enabled | Out-Null
}
if ($st.DisabledSystemApps) {
    Unregister-ScheduledTask -TaskName 'Win11CeleronStudy-PosUpdate' -Confirm:$false -ErrorAction SilentlyContinue
    Write-Host 'Restaurando componentes do sistema desativados (SearchHost)...' -ForegroundColor Cyan
    foreach ($origPath in @($st.DisabledSystemApps)) {
        $bakPath = "$origPath.disabled"
        if ((Test-Path -LiteralPath $bakPath) -and -not (Test-Path -LiteralPath $origPath)) {
            try {
                Move-Item -LiteralPath $bakPath -Destination $origPath -Force -ErrorAction Stop
                Write-Host "  Restaurado: $origPath" -ForegroundColor Gray
            } catch { Write-Warning "Não foi possível restaurar ${origPath}: $($_.Exception.Message)" }
        }
    }
}

$appsFile = Join-Path $dir 'apps-removidos.txt'
if ((Test-Path -LiteralPath $appsFile) -and (Get-Content -LiteralPath $appsFile)) {
    Write-Host "`nApps removidos (reinstale pela Microsoft Store se precisar de algum):" -ForegroundColor Yellow
    Get-Content -LiteralPath $appsFile | ForEach-Object { Write-Host "  $_" }
}
if ($st.OneDriveUninstalled) { Write-Host "`nOneDrive: reinstale com 'winget install Microsoft.OneDrive' ou pelo site da Microsoft." -ForegroundColor Yellow }
if ($st.PagefileReenabled)   { Write-Host "`nO arquivo de paginação reativado foi mantido de propósito (sem ele, 4 GB de RAM travam)." -ForegroundColor Yellow }
Write-Host "`nConcluído. Reinicie o computador para aplicar tudo." -ForegroundColor Green
Read-Host 'Pressione Enter para sair'
'@
[IO.File]::WriteAllText((Join-Path $BackupDir 'Desfazer-Otimizacao.ps1'), $undoScript, [System.Text.UTF8Encoding]::new($true))
Save-Backup

Write-Host ''
Write-Host "Concluído com $($script:Warnings) aviso(s). Log e backup: $BackupDir" -ForegroundColor Green
Write-Host "Para desfazer: execute $BackupDir\Desfazer-Otimizacao.ps1. O que o Win11Debloat mudou só volta pelo ponto de restauração." -ForegroundColor Green
if ($script:State.PostUpdateTaskScheduled) {
    Write-Host "Depois do reinício, deixe o PC ligado por 15 a 30 minutos: a limpeza final (DISM) roda sozinha em segundo plano e só então o trabalho termina. Acompanhe em $BackupDir\pos-update.log" -ForegroundColor Cyan
}
try { [void][W11Study.Native]::SetThreadExecutionState([uint32]2147483648) } catch { }   # libera a suspensão
Stop-Transcript | Out-Null

if ($Config.AutoReboot -and -not $NoReboot) {
    Write-Host "Reiniciando em $($Config.RebootDelaySeconds)s (para cancelar: shutdown /a)" -ForegroundColor Yellow
    shutdown.exe /r /t $Config.RebootDelaySeconds /c 'Otimizacao para estudos concluida. Salve seus arquivos: o PC sera reiniciado.'
    if (-not $NonInteractive) {
        Start-Sleep -Seconds ([Math]::Max(5, [int]$Config.RebootDelaySeconds))
    }
} elseif (-not $NonInteractive) {
    Read-Host 'Pressione Enter para sair'
}

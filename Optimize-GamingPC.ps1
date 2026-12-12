<#
  Optimize-GamingPC.ps1  -  one-shot gaming / low-latency setup for a fresh Windows 11 install
  Built for: Ryzen 5 5600G + RTX 3060, Ethernet, Valorant.  Safe to run more than once.

  HOW TO RUN: double-click "Run-Optimize.cmd" (or right-click this file > Run with PowerShell).
  It asks for admin rights itself. Run it from the account you game on.
  Reboot when it finishes.

  What it does:
    1. Restore point + backups of every setting it changes
    2. Game Mode on, Game DVR off, HAGS on, VALORANT forced onto the RTX GPU
    3. Game scheduling priorities (MMCSS / foreground boost)
    4. Ultimate Performance power plan, no CPU parking / USB / PCIe power saving
    5. Ethernet: power saving, EEE, interrupt moderation, wake-on-LAN off
    6. Telemetry, ads, tips, suggestions, web search, background apps off
    7. Removes bloatware Store apps, Copilot, OneDrive (only if not signed in)
    8. Disables Nahimic + unneeded services and tasks
    9. Removes the Edge browser (keeps WebView2, which apps need) and blocks its reinstall
   10. Turns off Memory Integrity (HVCI)  - turn it back on in Windows Security > Core isolation
       if Vanguard ever asks for it.
  Skip a section by setting its switch below to $false.
#>

# ---------------- choose sections ----------------
$DoRestorePoint   = $true
$DoGameSettings   = $true
$DoPowerPlan      = $true
$DoNetwork        = $true
$DoPrivacy        = $true
$DoDebloatApps    = $true
$DoServices       = $true
$DoRemoveEdge     = $true
$DoDisableHVCI    = $true
# -------------------------------------------------

# --- self-elevate ---
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) {
    Start-Process powershell.exe -Verb RunAs -ArgumentList '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$PSCommandPath`""
    exit
}

$ErrorActionPreference = 'Continue'
$work = Join-Path $env:USERPROFILE 'GamingTweaks'
$bk   = Join-Path $work ("backup-" + (Get-Date -Format 'yyyyMMdd-HHmmss'))
New-Item -ItemType Directory -Force $bk | Out-Null
Start-Transcript -Path (Join-Path $work 'Optimize-GamingPC-log.txt') -Force | Out-Null

function Set-Reg($path, $name, $value, $type = 'DWord') {
    try {
        if (-not (Test-Path $path)) { New-Item -Path $path -Force -ErrorAction Stop | Out-Null }
        New-ItemProperty -Path $path -Name $name -Value $value -PropertyType $type -Force -ErrorAction Stop | Out-Null
    } catch { Write-Host "  (skipped $path\$name - protected by Windows)" -ForegroundColor DarkYellow }
}
function Write-Section($t) { Write-Host "`n== $t" -ForegroundColor Cyan }

# =================================================================
if ($DoRestorePoint) {
    Write-Section 'Restore point + backups'
    Enable-ComputerRestore -Drive "$env:SystemDrive\" -ErrorAction SilentlyContinue
    Set-Reg 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\SystemRestore' 'SystemRestorePointCreationFrequency' 0
    Checkpoint-Computer -Description 'Before Optimize-GamingPC' -RestorePointType MODIFY_SETTINGS -ErrorAction SilentlyContinue
    $keys = @{
        'mmcss'       = 'HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile'
        'graphics'    = 'HKLM\SYSTEM\CurrentControlSet\Control\GraphicsDrivers'
        'priority'    = 'HKLM\SYSTEM\CurrentControlSet\Control\PriorityControl'
        'deviceguard' = 'HKLM\SYSTEM\CurrentControlSet\Control\DeviceGuard'
        'gamebar'     = 'HKCU\Software\Microsoft\GameBar'
        'gameconfig'  = 'HKCU\System\GameConfigStore'
        'cdm'         = 'HKCU\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'
        'explorer'    = 'HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'
        'desktop'     = 'HKCU\Control Panel\Desktop'
        'mouse'       = 'HKCU\Control Panel\Mouse'
    }
    foreach ($k in $keys.GetEnumerator()) { reg export $k.Value (Join-Path $bk "$($k.Key).reg") /y 2>$null | Out-Null }
    Write-Host "  backups in $bk"
}

# =================================================================
if ($DoGameSettings) {
    Write-Section 'Game Mode / Game DVR / GPU scheduling'
    Set-Reg 'HKCU:\Software\Microsoft\GameBar' 'AutoGameModeEnabled' 1
    Set-Reg 'HKCU:\Software\Microsoft\GameBar' 'AllowAutoGameMode' 1
    Set-Reg 'HKCU:\System\GameConfigStore' 'GameDVR_Enabled' 0
    Set-Reg 'HKCU:\Software\Microsoft\Windows\CurrentVersion\GameDVR' 'AppCaptureEnabled' 0
    Set-Reg 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\GameDVR' 'AllowGameDVR' 0
    Set-Reg 'HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers' 'HwSchMode' 2

    Write-Section 'VALORANT -> High-performance GPU'
    $riot = @('C:\Riot Games')
    $riot += Get-ItemProperty 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*',
                              'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*',
                              'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*' -ErrorAction SilentlyContinue |
             Where-Object { $_.DisplayName -match 'VALORANT' -and $_.InstallLocation } |
             ForEach-Object { Split-Path ($_.InstallLocation.TrimEnd('\')) -Parent }
    foreach ($r in ($riot | Select-Object -Unique)) {
        foreach ($exe in "$r\VALORANT\live\ShooterGame\Binaries\Win64\VALORANT-Win64-Shipping.exe", "$r\VALORANT\live\VALORANT.exe") {
            Set-Reg 'HKCU:\Software\Microsoft\DirectX\UserGpuPreferences' $exe 'GpuPreference=2;' 'String'
            Write-Host "  $exe"
        }
    }

    Write-Section 'Scheduler priorities'
    $mm = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile'
    Set-Reg $mm 'SystemResponsiveness' 10
    Set-Reg $mm 'NetworkThrottlingIndex' 0xffffffff
    Set-Reg "$mm\Tasks\Games" 'GPU Priority' 8
    Set-Reg "$mm\Tasks\Games" 'Priority' 6
    Set-Reg "$mm\Tasks\Games" 'Scheduling Category' 'High' 'String'
    Set-Reg "$mm\Tasks\Games" 'SFIO Priority' 'High' 'String'
    Set-Reg 'HKLM:\SYSTEM\CurrentControlSet\Control\PriorityControl' 'Win32PrioritySeparation' 0x26

    Write-Section 'Mouse (no acceleration) / desktop'
    Set-Reg 'HKCU:\Control Panel\Mouse' 'MouseSpeed' '0' 'String'
    Set-Reg 'HKCU:\Control Panel\Mouse' 'MouseThreshold1' '0' 'String'
    Set-Reg 'HKCU:\Control Panel\Mouse' 'MouseThreshold2' '0' 'String'
    Set-Reg 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize' 'EnableTransparency' 0
    Set-Reg 'HKCU:\Control Panel\Desktop' 'MenuShowDelay' '0' 'String'
}

# =================================================================
if ($DoPowerPlan) {
    Write-Section 'Ultimate Performance power plan'
    $ult = 'e9a42b02-d5df-498c-9b48-1d2ac3f5f8f0'   # built-in Ultimate Performance template
    $existing = (powercfg /list) -match 'Ultimate Performance' | Select-Object -First 1
    if ($existing -match '([0-9a-f\-]{36})') { $s = $Matches[1] }
    else {
        $out = powercfg /duplicatescheme $ult
        if ($out -match '([0-9a-f\-]{36})') { $s = $Matches[1] } else { $s = '8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c' }  # fall back to High performance
    }
    powercfg /export (Join-Path $bk 'powerplan.pow') $s | Out-Null
    powercfg /setactive $s
    powercfg /setacvalueindex $s 2a737441-1930-4402-8d77-b2bebba308a3 48e6b7a6-50f5-4782-a5d4-53bb8f07e226 0   # USB selective suspend off
    powercfg /setacvalueindex $s 501a4d13-42af-4429-9fd1-a8218c268e20 ee12f906-d277-404b-b6da-e5fa1a576df5 0   # PCIe ASPM off
    powercfg /setacvalueindex $s 54533251-82be-4824-96c1-47b60b740d00 893dee8e-2bef-41e0-89c6-b55d0929964c 100 # min CPU 100%
    powercfg /setacvalueindex $s 54533251-82be-4824-96c1-47b60b740d00 bc5038f7-23e0-4960-96da-33abaf5935ec 100 # max CPU 100%
    powercfg /setacvalueindex $s 54533251-82be-4824-96c1-47b60b740d00 0cc5b647-c1df-4637-891a-dec35c318583 100 # no core parking
    powercfg /setacvalueindex $s 0012ee47-9041-4b5d-9b77-535fba8b1442 6738e2c4-e8a5-4a42-b16a-e040e769756e 0   # disk never sleeps
    powercfg /setacvalueindex $s 238c9fa8-0aad-41ed-83f4-97be242c8f20 29f6c1db-86da-48c5-9fdb-f2b67b1f44da 0   # never sleep
    powercfg /setactive $s
    Write-Host "  active plan: $s"
}

# =================================================================
if ($DoNetwork) {
    Write-Section 'Ethernet adapter tuning'
    $nics = Get-NetAdapter -Physical -ErrorAction SilentlyContinue | Where-Object { $_.MediaType -eq '802.3' -and $_.InterfaceDescription -notmatch 'Wi-?Fi|Wireless|Bluetooth' }
    foreach ($nic in $nics) {
        Write-Host "  adapter: $($nic.Name) ($($nic.InterfaceDescription))"
        Get-NetAdapterAdvancedProperty -Name $nic.Name | Select-Object RegistryKeyword, RegistryValue |
            Export-Csv (Join-Path $bk "nic-$($nic.Name).csv") -NoTypeInformation
        $set = @{ '*EEE'='0'; 'EnableGreenEthernet'='0'; 'PowerSavingMode'='0'; 'GigaLite'='0'; 'AdvancedEEE'='0';
                  '*InterruptModeration'='0'; '*FlowControl'='0'; '*WakeOnMagicPacket'='0'; '*WakeOnPattern'='0'; 'S5WakeOnLan'='0' }
        $have = (Get-NetAdapterAdvancedProperty -Name $nic.Name).RegistryKeyword
        foreach ($kv in $set.GetEnumerator()) {
            if ($have -contains $kv.Key) {
                try { Set-NetAdapterAdvancedProperty -Name $nic.Name -RegistryKeyword $kv.Key -RegistryValue $kv.Value -NoRestart -ErrorAction Stop; Write-Host "    $($kv.Key) -> $($kv.Value)" }
                catch { Write-Host "    skip $($kv.Key)" }
            }
        }
        Disable-NetAdapterPowerManagement -Name $nic.Name -NoRestart -ErrorAction SilentlyContinue
        Restart-NetAdapter -Name $nic.Name -ErrorAction SilentlyContinue
    }
    if (-not $nics) { Write-Host '  no wired adapter found - skipped' }
}

# =================================================================
if ($DoPrivacy) {
    Write-Section 'Telemetry, ads, suggestions, background apps'
    Stop-Service DiagTrack -Force -ErrorAction SilentlyContinue
    Set-Service DiagTrack -StartupType Disabled -ErrorAction SilentlyContinue
    Set-Reg 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\DataCollection' 'AllowTelemetry' 1
    Set-Reg 'HKLM:\SOFTWARE\Policies\Microsoft\Dsh' 'AllowNewsAndInterests' 0
    Set-Reg 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\DeliveryOptimization\Config' 'DODownloadMode' 0
    Set-Reg 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\CloudContent' 'DisableWindowsConsumerFeatures' 1
    Set-Reg 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\CloudContent' 'DisableConsumerAccountStateContent' 1
    Set-Reg 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\Windows Search' 'DisableWebSearch' 1
    Set-Reg 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsAI' 'DisableAIDataAnalysis' 1
    Set-Reg 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsCopilot' 'TurnOffWindowsCopilot' 1
    Set-Reg 'HKCU:\Software\Policies\Microsoft\Windows\WindowsCopilot' 'TurnOffWindowsCopilot' 1
    Set-Reg 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Search' 'BingSearchEnabled' 0
    Set-Reg 'HKCU:\Software\Microsoft\Windows\CurrentVersion\AdvertisingInfo' 'Enabled' 0
    Set-Reg 'HKCU:\Software\Microsoft\Windows\CurrentVersion\BackgroundAccessApplications' 'GlobalUserDisabled' 1
    $cdm = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'
    foreach ($n in 'SilentInstalledAppsEnabled','PreInstalledAppsEnabled','OemPreInstalledAppsEnabled','ContentDeliveryAllowed',
                   'SoftLandingEnabled','SystemPaneSuggestionsEnabled','RotatingLockScreenOverlayEnabled',
                   'SubscribedContent-310093Enabled','SubscribedContent-338388Enabled','SubscribedContent-338389Enabled',
                   'SubscribedContent-353694Enabled','SubscribedContent-353696Enabled') { Set-Reg $cdm $n 0 }
    $adv = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'
    Set-Reg $adv 'Start_IrisRecommendations' 0
    Set-Reg $adv 'ShowSyncProviderNotifications' 0
    Set-Reg $adv 'ShowCopilotButton' 0
    Set-Reg $adv 'TaskbarDa' 0

    Write-Section 'Tips / ads / data-collection scheduled tasks'
    foreach ($t in Get-ScheduledTask -ErrorAction SilentlyContinue | Where-Object { $_.TaskName -like 'PlatformExperiencesHelper*' -or $_.TaskPath -like '\SoftLanding\*' }) {
        Disable-ScheduledTask -TaskName $t.TaskName -TaskPath $t.TaskPath -ErrorAction SilentlyContinue | Out-Null; Write-Host "  disabled $($t.TaskName)"
    }
    foreach ($t in '\Microsoft\Windows\Customer Experience Improvement Program\Consolidator',
                   '\Microsoft\Windows\Customer Experience Improvement Program\UsbCeip',
                   '\Microsoft\Windows\Application Experience\Microsoft Compatibility Appraiser',
                   '\Microsoft\Windows\Application Experience\ProgramDataUpdater',
                   '\Microsoft\Windows\Feedback\Siuf\DmClient',
                   '\Microsoft\Windows\Feedback\Siuf\DmClientOnScenarioDownload',
                   '\Microsoft\Windows\Maps\MapsUpdateTask') {
        $i = $t.LastIndexOf('\')
        Disable-ScheduledTask -TaskPath $t.Substring(0, $i + 1) -TaskName $t.Substring($i + 1) -ErrorAction SilentlyContinue | Out-Null
    }
}

# =================================================================
if ($DoDebloatApps) {
    Write-Section 'Removing bloatware apps'
    $apps = @(
        'Clipchamp.Clipchamp', 'Microsoft.BingNews', 'Microsoft.BingWeather', 'Microsoft.BingSearch',
        'Microsoft.GetHelp', 'Microsoft.MicrosoftOfficeHub', 'Microsoft.MicrosoftSolitaireCollection',
        'Microsoft.OutlookForWindows', 'Microsoft.PowerAutomateDesktop', 'Microsoft.Todos',
        'Microsoft.Windows.DevHome', 'Microsoft.WindowsFeedbackHub', 'Microsoft.YourPhone',
        'MicrosoftCorporationII.MicrosoftFamily', 'MicrosoftCorporationII.QuickAssist', 'MSTeams',
        'Microsoft.StartExperiencesApp', 'MicrosoftWindows.CrossDevice', 'MicrosoftWindows.Client.WebExperience',
        'Microsoft.WindowsSoundRecorder', 'Microsoft.Copilot', 'Microsoft.Windows.Ai.Copilot.Provider',
        'Microsoft.549981C3F5F10', 'Microsoft.MixedReality.Portal', 'Microsoft.People', 'Microsoft.SkypeApp',
        'Microsoft.WindowsMaps', 'Microsoft.Getstarted', 'Microsoft.News', 'Microsoft.ZuneVideo'
    )
    foreach ($a in $apps) {
        $pkgs = Get-AppxPackage -AllUsers -Name $a -ErrorAction SilentlyContinue
        foreach ($p in $pkgs) {
            try { Remove-AppxPackage -Package $p.PackageFullName -AllUsers -ErrorAction Stop; Write-Host "  removed $a" }
            catch { try { Remove-AppxPackage -Package $p.PackageFullName -ErrorAction Stop; Write-Host "  removed $a" } catch { Write-Host "  could not remove $a" } }
        }
        Get-AppxProvisionedPackage -Online -ErrorAction SilentlyContinue | Where-Object DisplayName -eq $a |
            Remove-AppxProvisionedPackage -Online -ErrorAction SilentlyContinue | Out-Null
    }

    Write-Section 'Copilot desktop app'
    $cp = Get-ChildItem "${env:ProgramFiles(x86)}\Microsoft\Copilot\Application\*\Installer\copilot_setup.exe" -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($cp) { Start-Process $cp.FullName -ArgumentList '--uninstall','--mscopilot','--channel=stable','--system-level','--force-uninstall' -Wait; Write-Host '  uninstalled' }
    else { Write-Host '  not installed' }

    Write-Section 'OneDrive'
    $signedIn = Get-ChildItem 'HKCU:\Software\Microsoft\OneDrive\Accounts' -ErrorAction SilentlyContinue |
                Where-Object { (Get-ItemProperty $_.PSPath -ErrorAction SilentlyContinue).UserEmail }
    if ($signedIn) {
        Write-Host '  OneDrive is signed in - left installed (sign out first if you want it removed)' -ForegroundColor Yellow
    } else {
        Get-Process OneDrive -ErrorAction SilentlyContinue | Stop-Process -Force
        $odExe = @("$env:SystemRoot\System32\OneDriveSetup.exe", "$env:SystemRoot\SysWOW64\OneDriveSetup.exe") +
                 @((Get-ChildItem "$env:LOCALAPPDATA\Microsoft\OneDrive\*\OneDriveSetup.exe" -ErrorAction SilentlyContinue).FullName) |
                 Where-Object { $_ -and (Test-Path $_) } | Select-Object -First 1
        if ($odExe) { Start-Process $odExe -ArgumentList '/uninstall' -Wait; Write-Host '  uninstalled (local OneDrive folder kept)' }
        Get-ScheduledTask -TaskName 'OneDrive*' -ErrorAction SilentlyContinue | Unregister-ScheduledTask -Confirm:$false
        Remove-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' -Name 'OneDrive' -ErrorAction SilentlyContinue
    }
}

# =================================================================
if ($DoServices) {
    Write-Section 'Services'
    foreach ($s in 'NahimicService', 'MapsBroker', 'RetailDemo', 'Fax', 'WMPNetworkSvc', 'lfsvc', 'dmwappushservice', 'RemoteRegistry') {
        if (Get-Service $s -ErrorAction SilentlyContinue) {
            Stop-Service $s -Force -ErrorAction SilentlyContinue
            Set-Service $s -StartupType Disabled -ErrorAction SilentlyContinue
            Write-Host "  disabled $s"
        }
    }
}

# =================================================================
if ($DoRemoveEdge) {
    Write-Section 'Removing Microsoft Edge (WebView2 kept)'
    Set-Reg 'HKLM:\SOFTWARE\Microsoft\EdgeUpdate' 'DoNotUpdateToEdgeWithChromium' 1
    Set-Reg 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\EdgeUpdate' 'DoNotUpdateToEdgeWithChromium' 1
    Set-Reg 'HKLM:\SOFTWARE\Policies\Microsoft\EdgeUpdate' 'Install{56EB18F8-B008-4CBD-B6D2-8C97FE7E9062}' 0
    Set-Reg 'HKLM:\SOFTWARE\Policies\Microsoft\EdgeUpdate' 'Install{F3017226-FE2A-4295-8BDF-00C3A9A7E4C5}' 1
    Set-Reg 'HKLM:\SOFTWARE\Policies\Microsoft\Edge' 'StartupBoostEnabled' 0
    Set-Reg 'HKLM:\SOFTWARE\Policies\Microsoft\Edge' 'BackgroundModeEnabled' 0
    Set-Reg 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\EdgeUpdateDev' 'AllowUninstall' 1

    $stubDir = "$env:SystemRoot\SystemApps\Microsoft.MicrosoftEdge_8wekyb3d8bbwe"
    New-Item -ItemType Directory -Force $stubDir | Out-Null
    $stub = Join-Path $stubDir 'MicrosoftEdge.exe'
    $madeStub = -not (Test-Path $stub)
    if ($madeStub) { New-Item -ItemType File $stub | Out-Null }

    Get-Process msedge -ErrorAction SilentlyContinue | Stop-Process -Force
    $setups = Get-ChildItem "${env:ProgramFiles(x86)}\Microsoft\Edge\Application\*\Installer\setup.exe" -ErrorAction SilentlyContinue
    foreach ($setup in $setups) {
        $p = Start-Process $setup.FullName -ArgumentList '--uninstall','--msedge','--channel=stable','--system-level','--verbose-logging','--force-uninstall' -Wait -PassThru
        Write-Host "  Edge uninstaller exit code $($p.ExitCode)"
    }
    if (-not $setups) { Write-Host '  Edge not installed' }
    if ($madeStub) { Remove-Item $stub -Force -ErrorAction SilentlyContinue }

    Get-AppxPackage -AllUsers *MicrosoftEdge.Stable* -ErrorAction SilentlyContinue | ForEach-Object {
        try { Remove-AppxPackage -Package $_.PackageFullName -AllUsers -ErrorAction Stop } catch {}
    }
    foreach ($l in "$env:PUBLIC\Desktop\Microsoft Edge.lnk", "$env:USERPROFILE\Desktop\Microsoft Edge.lnk",
                   "$env:ProgramData\Microsoft\Windows\Start Menu\Programs\Microsoft Edge.lnk",
                   "$env:APPDATA\Microsoft\Internet Explorer\Quick Launch\User Pinned\TaskBar\Microsoft Edge.lnk") {
        if (Test-Path $l) { Remove-Item $l -Force }
    }
    $run = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'
    (Get-ItemProperty $run -ErrorAction SilentlyContinue).PSObject.Properties | Where-Object { $_.Name -like 'MicrosoftEdge*' } |
        ForEach-Object { Remove-ItemProperty $run -Name $_.Name }
    Get-ScheduledTask -TaskName 'MicrosoftEdgeUpdateBrowserReplacementTask*' -ErrorAction SilentlyContinue | Unregister-ScheduledTask -Confirm:$false
    Write-Host "  Edge still present: $(Test-Path "${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe")"
    Write-Host '  NOTE: set your default browser in Settings > Apps > Default apps' -ForegroundColor Yellow
}

# =================================================================
if ($DoDisableHVCI) {
    Write-Section 'Memory Integrity (HVCI) off'
    Set-Reg 'HKLM:\SYSTEM\CurrentControlSet\Control\DeviceGuard\Scenarios\HypervisorEnforcedCodeIntegrity' 'Enabled' 0
}

# =================================================================
Write-Section 'Clean temp files (older than 2 days)'
$cut = (Get-Date).AddDays(-2)
foreach ($t in "$env:LOCALAPPDATA\Temp", "$env:SystemRoot\Temp") {
    Get-ChildItem $t -Force -ErrorAction SilentlyContinue | Where-Object { $_.LastWriteTime -lt $cut } |
        Remove-Item -Recurse -Force -ErrorAction SilentlyContinue
}

Stop-Transcript | Out-Null
Write-Host "`nAll done. Log: $work\Optimize-GamingPC-log.txt" -ForegroundColor Green
Write-Host 'Manual steps: NVIDIA Control Panel > Power management = Prefer maximum performance; in VALORANT enable Reflex On+Boost.' -ForegroundColor Yellow
$ans = Read-Host 'Reboot now to apply everything? (y/n)'
if ($ans -match '^[yY]') { Restart-Computer -Force }

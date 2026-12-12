# Entry point. In zenith.ps1 every function and embedded resource is defined above this code;
# in dev mode scripts/start.ps1 loads them from disk first. $Config/$Run/$NoUI/$Force/$Reboot come from
# the param block of zenith.ps1 (or start.ps1); they are empty with irm | iex.

$ErrorActionPreference = 'Stop'
$script:ZAppConfig = ConvertFrom-ZJsonHash (Get-ZResource 'config/app.json')
if (-not $script:ZUrl) {
    $script:ZUrl = if ($env:ZENITH_URL) { $env:ZENITH_URL } else { $script:ZAppConfig.url }
}

Import-ZLanguage (Get-ZSetting 'language' (Get-ZDefaultLanguage))

Write-Host @'

  ____ ____ _  _ _ ___ _  _
    /  |___ |\ | |  |  |__|
   /__ |___ | \| |  |  |  |   OPTIMIZATION

'@ -ForegroundColor Yellow

# WPF needs an STA thread; the elevated relaunch always passes -STA.
$isSta = [Threading.Thread]::CurrentThread.GetApartmentState() -eq 'STA'
if (-not (Test-ZAdmin) -or -not $isSta) {
    Write-Host (Get-ZString 'console.elevating')
    try {
        $cli = Get-ZCliArgument -Config $Config -Run:$Run -NoUI:$NoUI -Force:$Force -Reboot:$Reboot
        Start-ZElevated -ScriptPath $script:ZEntryPath -Url $script:ZUrl -Arguments $cli
    }
    catch { Write-Warning ((Get-ZString 'console.elevationFailed') -f $_) }
    return
}

$logFile = Initialize-ZLog
Start-Transcript -Path ($logFile -replace '\.log$', '.transcript.txt') -ErrorAction SilentlyContinue | Out-Null
$script:ZOSInfo = Get-ZOSInfo
Write-ZLog ("Zenith {0} on Windows {1} build {2}.{3} {4}, PowerShell {5}, language {6}" -f $script:ZVersion,
    $script:ZOSInfo.Major, $script:ZOSInfo.Build, $script:ZOSInfo.UBR, $script:ZOSInfo.Arch, $PSVersionTable.PSVersion, $script:ZLang)
Write-Host ((Get-ZString 'console.logFile') -f $logFile)

if ($PSVersionTable.PSVersion -lt [version]'5.1') { Write-Warning (Get-ZString 'console.oldPowerShell'); return }
if ($script:ZOSInfo.Build -lt 19045) { Write-Warning ((Get-ZString 'console.oldBuild') -f $script:ZOSInfo.Build) }
if ($script:ZOSInfo.Arch -notin 'X64', 'Arm64') { Write-Warning ((Get-ZString 'console.unsupportedArch') -f $script:ZOSInfo.Arch) }
if (-not (Get-Command winget -ErrorAction SilentlyContinue)) {
    Write-ZLog 'winget not found' -Level WARN
    Write-Warning (Get-ZString 'console.noWinget')
}

# ---- Command line: -Config <preset> [-Run] [-NoUI] [-Force] [-Reboot]
if ($NoUI -and -not ($Config -and $Run)) { Write-Warning (Get-ZString 'cli.noUiNeedsRun'); Stop-Transcript -ErrorAction SilentlyContinue | Out-Null; return }
if ($Config) {
    try { $preset = Resolve-ZPresetArgument $Config }
    catch {
        Write-Host "$($_.Exception.Message)" -ForegroundColor Red
        Stop-Transcript -ErrorAction SilentlyContinue | Out-Null
        exit 2
    }
    if ($Run) {
        $code = Invoke-ZPresetHeadless $preset -Force:$Force -Reboot:$Reboot
        Write-ZLog 'Zenith closed (headless)'
        Stop-Transcript -ErrorAction SilentlyContinue | Out-Null
        exit $code
    }
    $script:ZStartupPreset = $preset   # opened in the window, selected but not applied
}

try {
    Show-ZMainWindow
}
catch {
    Write-ZLog "UI error: $($_ | Out-String)" -Level ERROR
    Write-Host ((Get-ZString 'console.uiError') -f $_) -ForegroundColor Red
    Read-Host (Get-ZString 'console.pressEnter') | Out-Null
}
finally {
    Write-ZLog 'Zenith closed'
    Stop-Transcript -ErrorAction SilentlyContinue | Out-Null
}

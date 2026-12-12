# Windows Update: pause with an end date, repair, block the upgrade to a new Windows version.
# Runspace-safe: no script-scope variables are read here.

function Get-ZWuPausePath { 'HKLM:\SOFTWARE\Microsoft\WindowsUpdate\UX\Settings' }
function Get-ZWuPauseName {
    'PauseUpdatesStartTime', 'PauseUpdatesExpiryTime', 'PauseFeatureUpdatesStartTime',
    'PauseFeatureUpdatesEndTime', 'PauseQualityUpdatesStartTime', 'PauseQualityUpdatesEndTime'
}

function Suspend-ZWindowsUpdate {
    # Same values the Settings app writes. Windows caps a pause at 35 days.
    param([Parameter(Mandatory)][datetime]$Until)
    $now = Get-Date
    if ($Until -le $now) { throw (Get-ZString 'wu.pauseInPast') }
    if ($Until -gt $now.AddDays(35)) { $Until = $now.AddDays(35) }
    $fmt = 'yyyy-MM-ddTHH:mm:ssZ'
    $start = $now.ToUniversalTime().ToString($fmt)
    $end = $Until.ToUniversalTime().ToString($fmt)
    $path = Get-ZWuPausePath
    foreach ($n in Get-ZWuPauseName) {
        Backup-ZRegistryValue $path $n
        Set-ZRegValue $path $n 'String' $(if ($n -like '*Start*') { $start } else { $end })
    }
    Write-ZLog "Windows Update paused until $end"
    $Until
}

function Resume-ZWindowsUpdate {
    $path = Get-ZWuPausePath
    foreach ($n in Get-ZWuPauseName) { Backup-ZRegistryValue $path $n; Remove-ZRegValue $path $n }
    Write-ZLog 'Windows Update resumed'
}

function Get-ZWindowsUpdatePause {
    # Local end date of the current pause, or $null.
    $v = (Get-ZRegValue (Get-ZWuPausePath) 'PauseUpdatesExpiryTime').Value
    if (-not $v) { return $null }
    $d = [datetime]::MinValue
    if ([datetime]::TryParse($v, [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::AdjustToUniversal, [ref]$d)) {
        $local = $d.ToLocalTime()
        if ($local -gt (Get-Date)) { return $local }
    }
    $null
}

function Repair-ZWindowsUpdate {
    # Stops the update services, renames (never deletes) the caches, restarts the services.
    param([hashtable]$Sync = @{})
    $Sync.Status = Get-ZString 'wu.repairing'
    $services = 'wuauserv', 'bits', 'cryptsvc', 'msiserver'
    Stop-Service -Name $services -Force -ErrorAction SilentlyContinue
    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
    foreach ($dir in "$env:SystemRoot\SoftwareDistribution", "$env:SystemRoot\System32\catroot2") {
        if (Test-Path -LiteralPath $dir) {
            Rename-Item -LiteralPath $dir -NewName "$(Split-Path $dir -Leaf).zenith-$stamp" -ErrorAction Stop
            Write-ZLog "Renamed $dir"
        }
    }
    Start-Service -Name 'cryptsvc', 'bits', 'wuauserv' -ErrorAction SilentlyContinue
    $Sync.Percent = 100
    $true
}

function Set-ZTargetRelease {
    # Stays on the current Windows version (monthly updates of that version still install).
    $os = Get-ZCurrentOS
    $path = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate'
    foreach ($n in 'TargetReleaseVersion', 'ProductVersion', 'TargetReleaseVersionInfo') { Backup-ZRegistryValue $path $n }
    Set-ZRegValue $path 'TargetReleaseVersion' 'DWord' 1
    Set-ZRegValue $path 'ProductVersion' 'String' "Windows $($os.Major)"
    Set-ZRegValue $path 'TargetReleaseVersionInfo' 'String' $os.DisplayVersion
}

function Clear-ZTargetRelease {
    $path = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate'
    foreach ($n in 'TargetReleaseVersion', 'ProductVersion', 'TargetReleaseVersionInfo') {
        Backup-ZRegistryValue $path $n
        Remove-ZRegValue $path $n -RemoveEmptyKey
    }
}

function Test-ZTargetRelease { (Get-ZRegValue 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate' 'TargetReleaseVersion').Value -eq 1 }

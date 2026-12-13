# Driver updates: detect the components, then ask Windows Update (Microsoft's catalogue of signed drivers published by
# the manufacturers) for newer drivers matching this exact hardware. Runspace-safe: no script-scope state.

function Get-ZHardwareSummary {
    foreach ($c in Get-CimInstance Win32_Processor -ErrorAction SilentlyContinue) {
        [pscustomobject]@{ Kind = 'CPU'; Name = "$($c.Name)".Trim(); Driver = ''; Date = '' }
    }
    foreach ($g in Get-CimInstance Win32_VideoController -ErrorAction SilentlyContinue) {
        $date = if ($g.DriverDate) { ([datetime]$g.DriverDate).ToString('yyyy-MM-dd') } else { '' }
        [pscustomobject]@{ Kind = 'GPU'; Name = $g.Name; Driver = $g.DriverVersion; Date = $date }
    }
    $b = Get-CimInstance Win32_BaseBoard -ErrorAction SilentlyContinue
    if ($b) { [pscustomobject]@{ Kind = 'Board'; Name = "$($b.Manufacturer) $($b.Product)".Trim(); Driver = ''; Date = '' } }
}

function Find-ZDriverUpdate {
    # Driver updates offered by Windows Update for this PC and not installed yet (COM objects).
    $searcher = (New-Object -ComObject Microsoft.Update.Session).CreateUpdateSearcher()
    $searcher.Search("IsInstalled=0 and Type='Driver'").Updates
}

function Get-ZDriverReport {
    # { Hardware = [{Kind, Name, Driver, Date}]; Updates = [{Id, Title, Class, Date, SizeMB}] }
    param([hashtable]$Sync = @{})
    $Sync.Status = Get-ZString 'drivers.searching'
    $hardware = @(Get-ZHardwareSummary)
    $updates = foreach ($u in Find-ZDriverUpdate) {
        [pscustomobject]@{
            Id     = $u.Identity.UpdateID
            Title  = $u.Title
            Class  = "$($u.DriverClass)"
            Date   = if ($u.DriverVerDate) { ([datetime]$u.DriverVerDate).ToString('yyyy-MM-dd') } else { '' }
            SizeMB = [math]::Round($u.MaxDownloadSize / 1MB, 1)
        }
    }
    $Sync.Percent = 100
    Write-ZLog "Driver search: $(@($updates).Count) update(s), $($hardware.Count) component(s)"
    [pscustomobject]@{ Hardware = $hardware; Updates = @($updates) }
}

function Install-ZDriverUpdate {
    # Downloads and installs the chosen driver updates. Returns { Ok, Reboot, Code } (Code 2 = succeeded, 3 = partly).
    param([Parameter(Mandatory)][string[]]$Ids, [hashtable]$Sync = @{})
    try { [void](New-ZRestorePoint -Description 'Zenith Optimization (drivers)') } catch { Write-ZLog "No restore point: $($_.Exception.Message)" -Level Warn }
    $todo = New-Object -ComObject Microsoft.Update.UpdateColl
    foreach ($u in Find-ZDriverUpdate) { if ($Ids -contains $u.Identity.UpdateID) { [void]$todo.Add($u) } }
    if ($todo.Count -eq 0) { throw (Get-ZString 'drivers.none') }
    $session = New-Object -ComObject Microsoft.Update.Session
    $Sync.Status = (Get-ZString 'drivers.downloading') -f $todo.Count
    $dl = $session.CreateUpdateDownloader(); $dl.Updates = $todo; [void]$dl.Download()
    $Sync.Status = Get-ZString 'drivers.installing'
    $inst = $session.CreateUpdateInstaller(); $inst.Updates = $todo
    $res = $inst.Install()
    Write-ZLog "Driver install: result $($res.ResultCode), reboot $($res.RebootRequired)"
    $Sync.Percent = 100
    [pscustomobject]@{ Ok = $res.ResultCode -in 2, 3; Reboot = [bool]$res.RebootRequired; Code = [int]$res.ResultCode }
}

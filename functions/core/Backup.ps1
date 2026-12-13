# Every value Zenith touches is saved here first; Restore-ZBackup puts the originals back.
# Session file: %LOCALAPPDATA%\Zenith\backup\<yyyyMMdd-HHmmss>.json = array of entries:
#   { Kind: "Registry", Path, Name, KeyExisted, Exists, Type, Value }   (Binary values stored as base64)
#   { Kind: "Service",  Name, StartType }                                (Automatic | Manual | Disabled)
#   { Kind: "Task",     Path, Enabled }                                  (full task path, e.g. \Microsoft\Windows\X\Y)
#   { Kind: "Power",    Path: scheme guid, Name: "subgroup|setting", AC, DC }
#   { Kind: "Dns",      Path: interface index, Name: alias, IPv4: [], IPv6: [] }   (empty list = DHCP)
#   { Kind: "NetAdvanced", Path: adapter name, Name: registry keyword, Value }

$script:ZSession = $null

function Start-ZSession {
    $id = '{0:yyyyMMdd-HHmmss}' -f (Get-Date)
    $dir = Join-Path (Get-ZDataDir) 'backup'
    New-Item -ItemType Directory -Path $dir -Force | Out-Null
    $script:ZSession = [pscustomobject]@{
        Id      = $id
        File    = Join-Path $dir "$id.json"
        Entries = [System.Collections.Generic.List[object]]::new()
    }
    $script:ZSession
}

function Get-ZScheduledTask {
    param([Parameter(Mandatory)][string]$Path)
    $i = $Path.LastIndexOf('\')
    Get-ScheduledTask -TaskPath $Path.Substring(0, $i + 1) -TaskName $Path.Substring($i + 1) -ErrorAction SilentlyContinue
}

function Test-ZTaskDisabled {
    # $true / $false, or $null if the task is missing or unreadable. Task Scheduler COM: ~1 ms vs seconds for Get-ScheduledTask.
    param([Parameter(Mandatory)][string]$Path)
    try {
        $s = New-Object -ComObject Schedule.Service
        $s.Connect()
        $i = $Path.LastIndexOf('\')
        $folder = if ($i -le 0) { '\' } else { $Path.Substring(0, $i) }
        -not $s.GetFolder($folder).GetTask($Path.Substring($i + 1)).Enabled
    }
    catch { $null }
}

function Add-ZBackupEntry {
    # Only the first backup of an item in a session is the true original.
    param([Parameter(Mandatory)][hashtable]$Entry)
    if (-not $script:ZSession) { Start-ZSession | Out-Null }
    $id = '{0}|{1}|{2}' -f $Entry.Kind, $Entry.Path, $Entry.Name
    if ($script:ZSession.Entries | Where-Object { $_.Id -eq $id }) { return }
    $Entry.Id = $id
    $script:ZSession.Entries.Add([pscustomobject]$Entry)
    ConvertTo-Json -InputObject $script:ZSession.Entries.ToArray() -Depth 5 |
        Set-Content -LiteralPath $script:ZSession.File -Encoding UTF8
}

function Backup-ZRegistryValue {
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][AllowEmptyString()][string]$Name
    )
    $cur = Get-ZRegValue $Path $Name
    $value = if ($cur.Value -is [byte[]]) { [Convert]::ToBase64String($cur.Value) } else { $cur.Value }
    Add-ZBackupEntry @{ Kind = 'Registry'; Path = $Path; Name = $Name; KeyExisted = $cur.KeyExists
        Exists = $cur.Exists; Type = $cur.Type; Value = $value }
}

function Backup-ZServiceState {
    param([Parameter(Mandatory)][string]$Name)
    $svc = Get-Service -Name $Name -ErrorAction SilentlyContinue
    if ($svc) { Add-ZBackupEntry @{ Kind = 'Service'; Name = $Name; StartType = $svc.StartType.ToString() } }
}

function Backup-ZTaskState {
    param([Parameter(Mandatory)][string]$Path)
    $task = Get-ZScheduledTask $Path
    if ($task) { Add-ZBackupEntry @{ Kind = 'Task'; Path = $Path; Enabled = $task.State -ne 'Disabled' } }
}

function Get-ZLatestBackup {
    $dir = Join-Path (Get-ZDataDir) 'backup'
    Get-ChildItem -LiteralPath $dir -Filter *.json -ErrorAction SilentlyContinue | Sort-Object Name -Descending | Select-Object -First 1
}

function Restore-ZBackup {
    # Returns the number of entries that could not be restored (0 = all good).
    param([Parameter(Mandatory)][string]$File, [hashtable]$Sync = @{})
    $failed = 0
    # No @() here: PS 5.1 ConvertFrom-Json emits the whole array as one object; foreach unrolls it.
    $entries = Get-Content -LiteralPath $File -Raw -Encoding UTF8 | ConvertFrom-Json
    $Sync.Status = Get-ZString 'job.restoring'
    foreach ($e in $entries) {
        try {
            switch ($e.Kind) {
                'Registry' {
                    if ($e.Exists) { Set-ZRegValue $e.Path $e.Name $e.Type $e.Value }
                    else { Remove-ZRegValue $e.Path $e.Name -RemoveEmptyKey:(-not $e.KeyExisted) }
                }
                'Service' { Set-Service -Name $e.Name -StartupType $e.StartType -ErrorAction Stop }
                'Task' {
                    $task = Get-ZScheduledTask $e.Path
                    if ($e.Enabled) { $task | Enable-ScheduledTask -ErrorAction Stop | Out-Null }
                    else { $task | Disable-ScheduledTask -ErrorAction Stop | Out-Null }
                }
                'Power' {
                    $sub, $setting = $e.Name -split '\|'
                    Set-ZPowerIndex $sub $setting $e.AC $e.DC $e.Path
                }
                'Dns' { Set-ZDnsServer -InterfaceIndex $e.Path -IPv4 @($e.IPv4) -IPv6 @($e.IPv6) }
                'NetAdvanced' {
                    Set-NetAdapterAdvancedProperty -Name $e.Path -RegistryKeyword $e.Name -RegistryValue $e.Value -NoRestart -ErrorAction Stop
                }
            }
        }
        catch {
            $failed++
            Write-ZLog "Restore failed for $($e.Id): $_" -Level ERROR
        }
    }
    $Sync.Percent = 100
    Write-ZLog "Restored backup $File ($failed failure(s))"
    $failed
}

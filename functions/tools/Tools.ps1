# Cleanup, repair, drivers, reports. Runspace-safe: no script-scope variables are read here.

function Get-ZTreeFile {
    # Files under a folder, never following junctions or symlinks (a junction to C:\ must not be emptied).
    param([Parameter(Mandatory)][string]$Path, [string]$Filter = '*', [int]$OlderThanDays = 0)
    if (-not [IO.Directory]::Exists($Path)) { return }
    $limit = (Get-Date).AddDays(-$OlderThanDays)
    $stack = [System.Collections.Generic.Stack[string]]::new()
    $stack.Push($Path)
    while ($stack.Count) {
        $dir = $stack.Pop()
        try { $entries = [IO.Directory]::GetFileSystemEntries($dir) } catch { continue }
        foreach ($e in $entries) {
            try { $info = [IO.FileInfo]::new($e) } catch { continue }
            if ($info.Attributes -band [IO.FileAttributes]::ReparsePoint) { continue }
            if ($info.Attributes -band [IO.FileAttributes]::Directory) { $stack.Push($e); continue }
            if ($info.Name -like $Filter -and ($OlderThanDays -eq 0 -or $info.LastWriteTime -lt $limit)) { $info }
        }
    }
}

function Remove-ZTreeFile {
    # Deletes the files Get-ZTreeFile finds (locked ones are skipped). Returns bytes freed.
    param([Parameter(Mandatory)][string]$Path, [string]$Filter = '*', [int]$OlderThanDays = 0)
    $freed = 0L
    foreach ($f in Get-ZTreeFile $Path $Filter $OlderThanDays) {
        try { $len = $f.Length; $f.Delete(); $freed += $len } catch { Write-Verbose "Skipped locked file $($f.FullName)" }
    }
    $freed
}

function Get-ZCleanupTarget {
    # id -> folders and filters. "special" targets have their own command.
    @(
        [pscustomobject]@{ Id = 'temp'; Paths = @($env:TEMP, "$env:SystemRoot\Temp"); Filter = '*'; Days = 1 }
        [pscustomobject]@{ Id = 'wu'; Paths = @("$env:SystemRoot\SoftwareDistribution\Download"); Filter = '*'; Days = 0 }
        [pscustomobject]@{ Id = 'do'; Paths = @("$env:SystemRoot\ServiceProfiles\NetworkService\AppData\Local\Microsoft\Windows\DeliveryOptimization\Cache"); Filter = '*'; Days = 0 }
        [pscustomobject]@{ Id = 'recycle'; Paths = @(); Filter = '*'; Days = 0 }
        [pscustomobject]@{ Id = 'thumbs'; Paths = @("$env:LOCALAPPDATA\Microsoft\Windows\Explorer"); Filter = 'thumbcache_*.db'; Days = 0 }
        [pscustomobject]@{ Id = 'logs'; Paths = @("$env:SystemRoot\Logs"); Filter = '*.log'; Days = 7 }
        [pscustomobject]@{ Id = 'windowsold'; Paths = @("$env:SystemDrive\Windows.old"); Filter = '*'; Days = 0 }
        [pscustomobject]@{ Id = 'dism'; Paths = @(); Filter = '*'; Days = 0 }
        [pscustomobject]@{ Id = 'dismReset'; Paths = @(); Filter = '*'; Days = 0 }
    )
}

function Measure-ZCleanup {
    # Estimated bytes per target ($null when it cannot be estimated, e.g. DISM).
    param([hashtable]$Sync = @{})
    $Sync.Status = Get-ZString 'tools.measuring'
    foreach ($t in Get-ZCleanupTarget) {
        $bytes = if ($t.Id -eq 'recycle') {
            try { (New-Object -ComObject Shell.Application).NameSpace(10).Items() | ForEach-Object { $_.Size } | Measure-Object -Sum | ForEach-Object Sum } catch { $null }
        }
        elseif ($t.Paths) { ($t.Paths | ForEach-Object { Get-ZTreeFile $_ $t.Filter $t.Days } | Measure-Object Length -Sum).Sum }
        else { $null }
        [pscustomobject]@{ Id = $t.Id; Bytes = $bytes }
    }
    $Sync.Percent = 100
}

function Get-ZFreeSpace { (Get-PSDrive -Name $env:SystemDrive.TrimEnd(':')).Free }

function Invoke-ZCleanup {
    # Returns the free space gained on the system drive (bytes).
    param([Parameter(Mandatory)][string[]]$Ids, [hashtable]$Sync = @{})
    $before = Get-ZFreeSpace
    $targets = @(Get-ZCleanupTarget | Where-Object { $Ids -contains $_.Id })
    for ($i = 0; $i -lt $targets.Count; $i++) {
        $t = $targets[$i]
        $Sync.Percent = [int](100 * $i / $targets.Count)
        $Sync.Status = (Get-ZString 'tools.cleaning') -f (Get-ZString "tools.clean.$($t.Id)")
        try {
            switch ($t.Id) {
                'wu' {
                    Stop-Service -Name wuauserv, bits -Force -ErrorAction SilentlyContinue
                    $null = Remove-ZTreeFile $t.Paths[0]
                    Start-Service -Name bits, wuauserv -ErrorAction SilentlyContinue
                }
                'do' { Delete-DeliveryOptimizationCache -Force -ErrorAction Stop }
                'recycle' { Clear-RecycleBin -Force -ErrorAction SilentlyContinue }
                'windowsold' { Invoke-ZCleanMgr 'Previous Installations' }
                'dism' { Invoke-ZDism '/StartComponentCleanup' }
                'dismReset' { Invoke-ZDism '/StartComponentCleanup', '/ResetBase' }
                default { foreach ($p in $t.Paths) { $null = Remove-ZTreeFile $p $t.Filter $t.Days } }
            }
            Write-ZLog "Cleanup $($t.Id) done"
        }
        catch { Write-ZLog "Cleanup $($t.Id) failed: $_" -Level WARN }
    }
    $Sync.Percent = 100
    [math]::Max(0, (Get-ZFreeSpace) - $before)
}

function Invoke-ZCleanMgr {
    # Windows' own Disk Cleanup for items Zenith should not delete by hand (Windows.old needs special rights).
    param([Parameter(Mandatory)][string]$Handler)
    $key = "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\VolumeCaches\$Handler"
    if (-not (Test-Path -LiteralPath $key)) { return }
    Set-ZRegValue $key 'StateFlags0099' 'DWord' 2
    try { Start-Process -FilePath cleanmgr.exe -ArgumentList '/sagerun:99' -Wait }
    finally { Remove-ZRegValue $key 'StateFlags0099' }
}

function Invoke-ZDism {
    param([Parameter(Mandatory)][string[]]$Arguments)
    $out = & dism.exe /Online /Cleanup-Image @Arguments 2>&1 | Out-String
    Write-ZLog "dism $($Arguments -join ' ') -> $LASTEXITCODE ($(($out -split "`r?`n" | Where-Object { $_.Trim() } | Select-Object -Last 2) -join ' | '))"
    if ($LASTEXITCODE -ne 0) { throw "DISM exited with $LASTEXITCODE" }
}

function Invoke-ZRepair {
    # Returns { Ok, Code, Reboot }.
    param([Parameter(Mandatory)][ValidateSet('sfc', 'dism', 'chkdsk', 'iconcache', 'store', 'explorer')][string]$Action, [hashtable]$Sync = @{})
    $Sync.Status = Get-ZString "tools.repair.$Action"
    $code = 0
    $reboot = $false
    switch ($Action) {
        'sfc' { $null = & sfc.exe /scannow 2>&1; $code = $LASTEXITCODE }
        'dism' { $out = & dism.exe /Online /Cleanup-Image /RestoreHealth 2>&1 | Out-String; $code = $LASTEXITCODE; Write-ZLog ($out -split "`r?`n" | Select-Object -Last 3) }
        'chkdsk' { $null = & chkntfs.exe /c $env:SystemDrive 2>&1; $code = $LASTEXITCODE; $reboot = $true }
        'iconcache' {
            Stop-Process -Name explorer -Force -ErrorAction SilentlyContinue
            Start-Sleep -Milliseconds 800
            $null = Remove-ZTreeFile "$env:LOCALAPPDATA\Microsoft\Windows\Explorer" 'iconcache_*.db'
            Remove-Item -LiteralPath "$env:LOCALAPPDATA\IconCache.db" -Force -ErrorAction SilentlyContinue
            if (-not (Get-Process -Name explorer -ErrorAction SilentlyContinue)) { Start-Process explorer.exe }
        }
        'store' { $p = Start-Process -FilePath wsreset.exe -Wait -PassThru; $code = $p.ExitCode }
        'explorer' { Stop-Process -Name explorer -Force -ErrorAction SilentlyContinue }
    }
    Write-ZLog "Repair $Action -> $code"
    $Sync.Percent = 100
    [pscustomobject]@{ Ok = $code -eq 0; Code = $code; Reboot = $reboot }
}

function Get-ZGpuVendor {
    # nvidia | amd | intel for each display adapter (duplicates removed).
    @(Get-CimInstance Win32_VideoController -ErrorAction SilentlyContinue | ForEach-Object {
            switch -Regex ($_.Name) { 'NVIDIA' { 'nvidia' } 'AMD|Radeon' { 'amd' } 'Intel' { 'intel' } }
        } | Sort-Object -Unique)
}

function Get-ZDriverUrl {
    param([Parameter(Mandatory)][ValidateSet('nvidia', 'amd', 'intel')][string]$Vendor)
    @{
        nvidia = 'https://www.nvidia.com/Download/index.aspx'
        amd    = 'https://www.amd.com/en/support/download/drivers.html'
        intel  = 'https://www.intel.com/content/www/us/en/download-center/home.html'
    }[$Vendor]
}

function Export-ZDriver {
    # Copies every third-party driver to a folder (to reinstall after a clean Windows install).
    param([Parameter(Mandatory)][string]$Destination, [hashtable]$Sync = @{})
    $Sync.Status = Get-ZString 'tools.exportingDrivers'
    New-Item -ItemType Directory -Path $Destination -Force | Out-Null
    $n = @(Export-WindowsDriver -Online -Destination $Destination -ErrorAction Stop).Count
    Write-ZLog "Exported $n driver(s) to $Destination"
    $n
}

function New-ZBatteryReport {
    $path = Join-Path ([Environment]::GetFolderPath('MyDocuments')) ('battery-report-{0:yyyyMMdd-HHmmss}.html' -f (Get-Date))
    powercfg /batteryreport /output $path | Out-Null
    if (-not (Test-Path -LiteralPath $path)) { throw (Get-ZString 'tools.noBattery') }
    $path
}

function New-ZSystemReport {
    # Plain HTML summary of the PC, every value HTML-encoded.
    $os = Get-ZCurrentOS
    $cs = Get-CimInstance Win32_ComputerSystem
    $rows = [ordered]@{
        'Windows'      = "Windows $($os.Major) $($os.Edition) $($os.DisplayVersion) (build $($os.Build).$($os.UBR), $($os.Arch))"
        'CPU'          = (Get-CimInstance Win32_Processor | Select-Object -First 1).Name
        'GPU'          = (@(Get-CimInstance Win32_VideoController).Name -join ', ')
        'RAM'          = '{0:N1} GB' -f ($cs.TotalPhysicalMemory / 1GB)
        'Disks'        = (@(Get-PhysicalDisk -ErrorAction SilentlyContinue | ForEach-Object { '{0} ({1}, {2:N0} GB)' -f $_.FriendlyName, $_.MediaType, ($_.Size / 1GB) }) -join ', ')
        'Uptime'       = ((Get-Date) - (Get-CimInstance Win32_OperatingSystem).LastBootUpTime).ToString('d\.hh\:mm')
        'Power plan'   = (powercfg /getactivescheme | Out-String).Trim()
        'Startup apps' = @(Get-ZStartupItem | Where-Object Enabled).Count
    }
    $enc = { param($s) [Net.WebUtility]::HtmlEncode([string]$s) }
    $body = ($rows.GetEnumerator() | ForEach-Object { "<tr><th>$(& $enc $_.Key)</th><td>$(& $enc $_.Value)</td></tr>" }) -join "`n"
    $html = "<!DOCTYPE html><html><head><meta charset=`"utf-8`"><title>Zenith Optimization</title><style>body{font-family:Segoe UI,sans-serif;margin:32px;color:#0F172A}th{text-align:left;padding:6px 16px 6px 0;color:#64748B}td{padding:6px 0}</style></head><body><h1>Zenith Optimization</h1><p>$(& $enc (Get-Date).ToString('F'))</p><table>$body</table></body></html>"
    $path = Join-Path ([Environment]::GetFolderPath('MyDocuments')) ('zenith-report-{0:yyyyMMdd-HHmmss}.html' -f (Get-Date))
    [IO.File]::WriteAllText($path, $html, [Text.UTF8Encoding]::new($false))
    $path
}

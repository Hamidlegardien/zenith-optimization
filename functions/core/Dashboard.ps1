function Get-ZDashboard {
    # Everything the Home page shows, read in the job runspace (CIM and powercfg can take seconds).
    param([hashtable]$Sync = @{})
    $Sync.Status = Get-ZString 'home.loading'
    $os = Get-ZCurrentOS
    $cs = Get-CimInstance Win32_ComputerSystem -ErrorAction SilentlyContinue
    $sysDrive = Get-CimInstance Win32_LogicalDisk -Filter "DeviceID='$env:SystemDrive'" -ErrorAction SilentlyContinue
    $tpm = Get-CimInstance -Namespace root/cimv2/Security/MicrosoftTpm -ClassName Win32_Tpm -ErrorAction SilentlyContinue
    $secureBoot = try { Confirm-SecureBootUEFI -ErrorAction Stop } catch { $null }
    $plan = if ((powercfg /getactivescheme | Out-String) -match '\((.+)\)') { $Matches[1] } else { '' }
    $license = Get-ZLicenseInfo
    $recoverable = (Measure-ZCleanup | Where-Object { $_.Id -in 'temp', 'wu', 'recycle', 'thumbs' } | Measure-Object Bytes -Sum).Sum
    $Sync.Percent = 100
    [pscustomobject]@{
        Windows     = "Windows $($os.Major) $($os.Edition) $($os.DisplayVersion) ($($os.Build).$($os.UBR), $($os.Arch))"
        Cpu         = (Get-CimInstance Win32_Processor -ErrorAction SilentlyContinue | Select-Object -First 1).Name
        Gpu         = (@(Get-CimInstance Win32_VideoController -ErrorAction SilentlyContinue).Name -join ', ')
        Ram         = if ($cs) { '{0:N0} GB' -f ($cs.TotalPhysicalMemory / 1GB) } else { '' }
        Disks       = (@(Get-PhysicalDisk -ErrorAction SilentlyContinue | ForEach-Object { '{0} ({1})' -f $_.FriendlyName, $_.MediaType }) -join ', ')
        SystemFree  = if ($sysDrive) { '{0:N0} / {1:N0} GB' -f ($sysDrive.FreeSpace / 1GB), ($sysDrive.Size / 1GB) } else { '' }
        Tpm         = if ($tpm) { [string]$tpm.SpecVersion.Split(',')[0] } else { $null }
        SecureBoot  = $secureBoot
        Uptime      = ((Get-Date) - (Get-CimInstance Win32_OperatingSystem).LastBootUpTime)
        Activated   = $license.Status -eq 1
        PowerPlan   = $plan
        Dns         = (@(Get-ZCurrentDnsConfig | ForEach-Object { $_.Servers }) | Select-Object -Unique) -join ', '
        Startup     = @(Get-ZStartupItem | Where-Object Enabled).Count
        Recoverable = $recoverable
    }
}

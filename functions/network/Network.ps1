# DNS (IPv4 + IPv6, DoH), latency test, network reset, Nagle / Teredo, Wake-on-LAN.
# Runspace-safe: no script-scope variables are read here.

function Get-ZDnsProvider { @(Get-ZResource 'config/dns.json' | ConvertFrom-Json | ForEach-Object { $_ }) }

function Get-ZActiveAdapter { @(Get-NetAdapter -Physical -ErrorAction SilentlyContinue | Where-Object Status -EQ 'Up') }

function Test-ZIpAddress {
    param([string]$Address, [ValidateSet(4, 6)][int]$Family)
    $ip = $null
    # .NET accepts "1.1.1" (as 1.1.0.1): require the four parts for IPv4.
    if ($Family -eq 4 -and $Address -notmatch '^\d{1,3}(\.\d{1,3}){3}$') { return $false }
    [ipaddress]::TryParse($Address, [ref]$ip) -and
    $ip.AddressFamily -eq $(if ($Family -eq 4) { 'InterNetwork' } else { 'InterNetworkV6' })
}

function Get-ZStaticDnsServer {
    # Static servers from the registry; empty = automatic (DHCP).
    param([Parameter(Mandatory)]$Adapter, [ValidateSet(4, 6)][int]$Family)
    $svc = if ($Family -eq 4) { 'Tcpip' } else { 'Tcpip6' }
    $v = Get-ZRegValue "HKLM:\SYSTEM\CurrentControlSet\Services\$svc\Parameters\Interfaces\$($Adapter.InterfaceGuid)" 'NameServer'
    @(([string]$v.Value) -split '[ ,]' | Where-Object { $_ })
}

function Set-ZDnsServer {
    # Reset to DHCP first so a family that is not given really goes back to automatic.
    param([Parameter(Mandatory)][int]$InterfaceIndex, [string[]]$IPv4, [string[]]$IPv6)
    Set-DnsClientServerAddress -InterfaceIndex $InterfaceIndex -ResetServerAddresses -ErrorAction Stop
    $all = @(@($IPv4) + @($IPv6) | Where-Object { $_ })
    if ($all) { Set-DnsClientServerAddress -InterfaceIndex $InterfaceIndex -ServerAddresses $all -ErrorAction Stop }
}

function Set-ZDnsConfig {
    # Applies servers to every active physical adapter (backed up first). No servers = back to DHCP.
    param([string[]]$IPv4 = @(), [string[]]$IPv6 = @(), [string]$DohTemplate, [hashtable]$Sync = @{})
    foreach ($a in @($IPv4 | Where-Object { $_ })) { if (-not (Test-ZIpAddress $a 4)) { throw "Invalid IPv4 address: $a" } }
    foreach ($a in @($IPv6 | Where-Object { $_ })) { if (-not (Test-ZIpAddress $a 6)) { throw "Invalid IPv6 address: $a" } }
    $Sync.Status = Get-ZString 'net.applying'
    $adapters = @(Get-ZActiveAdapter)
    foreach ($ad in $adapters) {
        Add-ZBackupEntry @{ Kind = 'Dns'; Path = [string]$ad.ifIndex; Name = $ad.Name
            IPv4 = @(Get-ZStaticDnsServer $ad 4); IPv6 = @(Get-ZStaticDnsServer $ad 6)
        }
        Set-ZDnsServer -InterfaceIndex $ad.ifIndex -IPv4 $IPv4 -IPv6 $IPv6
        Write-ZLog "DNS on $($ad.Name): $(if ($IPv4 -or $IPv6) { (@($IPv4) + @($IPv6)) -join ', ' } else { 'DHCP' })"
    }
    if ($DohTemplate) { Enable-ZDoh -Servers (@($IPv4) + @($IPv6) | Where-Object { $_ }) -Template $DohTemplate }
    Clear-DnsClientCache
    $adapters.Count
}

function Enable-ZDoh {
    # Windows 11 only: registers the DoH template for these servers and upgrades to it automatically.
    param([string[]]$Servers, [Parameter(Mandatory)][string]$Template)
    if (-not (Get-Command Add-DnsClientDohServerAddress -ErrorAction SilentlyContinue)) { throw (Get-ZString 'net.dohUnsupported') }
    foreach ($ip in $Servers) {
        if (Get-DnsClientDohServerAddress -ServerAddress $ip -ErrorAction SilentlyContinue) {
            Set-DnsClientDohServerAddress -ServerAddress $ip -DohTemplate $Template -AllowFallbackToUdp $false -AutoUpgrade $true | Out-Null
        }
        else { Add-DnsClientDohServerAddress -ServerAddress $ip -DohTemplate $Template -AllowFallbackToUdp $false -AutoUpgrade $true | Out-Null }
    }
    Write-ZLog "DoH enabled for $($Servers -join ', ')"
}

function Get-ZCurrentDnsConfig {
    foreach ($ad in Get-ZActiveAdapter) {
        $v4 = (Get-DnsClientServerAddress -InterfaceIndex $ad.ifIndex -AddressFamily IPv4 -ErrorAction SilentlyContinue).ServerAddresses
        [pscustomobject]@{ Adapter = $ad.Name; Servers = (@($v4) -join ', '); Dhcp = -not (Get-ZStaticDnsServer $ad 4) }
    }
}

function Measure-ZDnsLatency {
    # Median of 3 lookups per provider, in ms ($null = no answer).
    param([hashtable]$Sync = @{})
    $providers = @(Get-ZDnsProvider | Where-Object { $_.ipv4 })
    for ($i = 0; $i -lt $providers.Count; $i++) {
        $p = $providers[$i]
        $Sync.Percent = [int](100 * $i / $providers.Count)
        $Sync.Status = (Get-ZString 'net.testing') -f $p.name
        $times = foreach ($n in 1..3) {
            $sw = [Diagnostics.Stopwatch]::StartNew()
            try {
                Resolve-DnsName -Name "www.microsoft.com" -Server $p.ipv4[0] -Type A -DnsOnly -NoHostsFile -QuickTimeout -ErrorAction Stop | Out-Null
                [int]$sw.Elapsed.TotalMilliseconds
            }
            catch { Write-ZLog "DNS test $($p.id) failed: $_" -Level WARN }
        }
        $ms = if ($times) { @($times | Sort-Object)[[int][math]::Floor((@($times).Count - 1) / 2)] } else { $null }
        [pscustomobject]@{ Id = $p.id; Ms = $ms }
    }
    $Sync.Percent = 100
}

function Reset-ZNetwork {
    # Winsock + TCP/IP stack reset (and optionally the firewall). Needs a restart.
    param([switch]$Firewall, [hashtable]$Sync = @{})
    $Sync.Status = Get-ZString 'net.resetting'
    $log = (netsh winsock reset | Out-String) + (netsh int ip reset | Out-String)
    if ($Firewall) { $log += netsh advfirewall reset | Out-String }
    Write-ZLog "Network reset (firewall: $([bool]$Firewall)): $(($log -split "`r?`n" | Where-Object { $_.Trim() } | Select-Object -Last 4) -join ' | ')"
    $true
}

function Get-ZTcpInterfacePath { param($Adapter) "HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters\Interfaces\$($Adapter.InterfaceGuid)" }

function Disable-ZNagle {
    foreach ($ad in Get-ZActiveAdapter) {
        $path = Get-ZTcpInterfacePath $ad
        foreach ($n in 'TcpAckFrequency', 'TCPNoDelay') { Backup-ZRegistryValue $path $n; Set-ZRegValue $path $n 'DWord' 1 }
    }
}

function Enable-ZNagle {
    foreach ($ad in Get-ZActiveAdapter) {
        $path = Get-ZTcpInterfacePath $ad
        foreach ($n in 'TcpAckFrequency', 'TCPNoDelay') { Backup-ZRegistryValue $path $n; Remove-ZRegValue $path $n }
    }
}

function Test-ZNagleOff {
    $ads = @(Get-ZActiveAdapter)
    $ads.Count -gt 0 -and -not ($ads | Where-Object { (Get-ZRegValue (Get-ZTcpInterfacePath $_) 'TCPNoDelay').Value -ne 1 })
}

function Disable-ZTeredo { Set-NetTeredoConfiguration -Type Disabled -ErrorAction Stop }
function Enable-ZTeredo { Set-NetTeredoConfiguration -Type Default -ErrorAction Stop }
function Test-ZTeredoOff { (Get-NetTeredoConfiguration).Type -eq 'Disabled' }

# ---- Wake-on-LAN

function Get-ZWolAdapter {
    @(Get-NetAdapter -Physical -ErrorAction SilentlyContinue | Where-Object { $_.MediaType -eq '802.3' -or $_.PhysicalMediaType -eq '802.3' })
}

function Get-ZAdapterIPv4 {
    param([Parameter(Mandatory)]$Adapter)
    (@(Get-NetIPAddress -InterfaceIndex $Adapter.ifIndex -AddressFamily IPv4 -ErrorAction SilentlyContinue).IPAddress) -join ', '
}

function Set-ZWakeOnLan {
    # Adapter wake properties (backed up), "allow this device to wake the computer". The adapter restarts briefly.
    param([Parameter(Mandatory)][string]$AdapterName, [Parameter(Mandatory)][bool]$Enabled, [hashtable]$Sync = @{})
    $ad = Get-NetAdapter -Name $AdapterName -ErrorAction Stop
    $Sync.Status = Get-ZString 'net.wolApplying'
    foreach ($kw in '*WakeOnMagicPacket', '*WakeOnPattern') {
        $p = Get-NetAdapterAdvancedProperty -Name $AdapterName -RegistryKeyword $kw -ErrorAction SilentlyContinue
        if (-not $p) { continue }
        Add-ZBackupEntry @{ Kind = 'NetAdvanced'; Path = $AdapterName; Name = $kw; Value = [string]@($p.RegistryValue)[0] }
        Set-NetAdapterAdvancedProperty -Name $AdapterName -RegistryKeyword $kw -RegistryValue $(if ($Enabled) { '1' } else { '0' }) -ErrorAction Stop
    }
    $action = if ($Enabled) { '-deviceenablewake' } else { '-devicedisablewake' }
    powercfg $action $ad.InterfaceDescription 2>&1 | Out-Null
    Write-ZLog "Wake-on-LAN $(if ($Enabled) { 'enabled' } else { 'disabled' }) on $AdapterName ($($ad.MacAddress))"
    [pscustomobject]@{ FastStartup = (Get-ZRegValue 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Power' 'HiberbootEnabled').Value -eq 1 }
}

function ConvertTo-ZMacByte {
    param([Parameter(Mandatory)][string]$Mac)
    $hex = $Mac -replace '[:\-\s\.]', ''
    if ($hex -notmatch '^[0-9A-Fa-f]{12}$') { throw (Get-ZString 'net.badMac') }
    , [byte[]]@(0..5 | ForEach-Object { [Convert]::ToByte($hex.Substring($_ * 2, 2), 16) })
}

function Send-ZMagicPacket {
    # 6 x FF then the MAC 16 times, broadcast on UDP 9.
    param([Parameter(Mandatory)][string]$Mac)
    $macBytes = ConvertTo-ZMacByte $Mac
    $packet = [byte[]](@(, 0xFF * 6) + @(1..16 | ForEach-Object { $macBytes }))
    $udp = [Net.Sockets.UdpClient]::new()
    try {
        $udp.EnableBroadcast = $true
        [void]$udp.Send($packet, $packet.Length, [Net.IPEndPoint]::new([Net.IPAddress]::Broadcast, 9))
    }
    finally { $udp.Dispose() }
    Write-ZLog "Magic packet sent to $Mac"
}

function Restart-ZToFirmware {
    # UEFI only; the caller confirms first.
    Write-ZLog 'Restarting into UEFI firmware settings'
    shutdown /r /fw /t 0
    if ($LASTEXITCODE -ne 0) { throw (Get-ZString 'net.noFirmware') }
}

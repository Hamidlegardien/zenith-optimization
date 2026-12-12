# Power plans and powercfg settings, hibernation, memory compression, startup apps, gaming session.

function Get-ZActiveScheme {
    if ((powercfg /getactivescheme | Out-String) -match '([0-9a-f]{8}-[0-9a-f-]{27})') { return $Matches[1] }
    throw 'Cannot read the active power scheme'
}

function Get-ZPowerIndex {
    # AC/DC values of a setting in a scheme. powercfg labels are localised, so take the last two hex values.
    param([Parameter(Mandatory)][string]$Subgroup, [Parameter(Mandatory)][string]$Setting, [string]$Scheme = (Get-ZActiveScheme))
    $hex = [regex]::Matches((powercfg /qh $Scheme $Subgroup $Setting 2>$null | Out-String), '0x([0-9a-fA-F]{8})')
    if ($hex.Count -lt 2) { throw "Power setting $Subgroup/$Setting not found" }
    [pscustomobject]@{
        AC = [Convert]::ToInt32($hex[$hex.Count - 2].Groups[1].Value, 16)
        DC = [Convert]::ToInt32($hex[$hex.Count - 1].Groups[1].Value, 16)
    }
}

function Set-ZPowerIndex {
    param(
        [Parameter(Mandatory)][string]$Subgroup, [Parameter(Mandatory)][string]$Setting,
        [AllowNull()]$AC, [AllowNull()]$DC, [string]$Scheme = (Get-ZActiveScheme)
    )
    if ($null -ne $AC) { powercfg /setacvalueindex $Scheme $Subgroup $Setting ([int]$AC) | Out-Null }
    if ($null -ne $DC) { powercfg /setdcvalueindex $Scheme $Subgroup $Setting ([int]$DC) | Out-Null }
    if ($LASTEXITCODE -ne 0) { throw "powercfg could not change $Subgroup/$Setting" }
    if ($Scheme -eq (Get-ZActiveScheme)) { powercfg /setactive $Scheme | Out-Null }
}

function Get-ZPowerOriginalFile { Join-Path (Get-ZDataDir) 'power-originals.json' }

function Save-ZPowerOriginal {
    # Windows has no "default value" query for a power setting: keep the first value we ever saw, per scheme.
    param([Parameter(Mandatory)][string]$Subgroup, [Parameter(Mandatory)][string]$Setting)
    $scheme = Get-ZActiveScheme
    $cur = Get-ZPowerIndex $Subgroup $Setting $scheme
    Add-ZBackupEntry @{ Kind = 'Power'; Path = $scheme; Name = "$Subgroup|$Setting"; AC = $cur.AC; DC = $cur.DC }
    $file = Get-ZPowerOriginalFile
    $all = if (Test-Path -LiteralPath $file) { ConvertFrom-ZJsonHash ([IO.File]::ReadAllText($file)) } else { @{} }
    $key = "$scheme|$Subgroup|$Setting"
    if (-not $all.ContainsKey($key)) {
        $all[$key] = [ordered]@{ AC = $cur.AC; DC = $cur.DC }
        $all | ConvertTo-Json -Depth 3 | Set-Content -LiteralPath $file -Encoding UTF8
    }
}

function Restore-ZPowerOriginal {
    param([Parameter(Mandatory)][string]$Subgroup, [Parameter(Mandatory)][string]$Setting)
    $scheme = Get-ZActiveScheme
    $file = Get-ZPowerOriginalFile
    $all = if (Test-Path -LiteralPath $file) { ConvertFrom-ZJsonHash ([IO.File]::ReadAllText($file)) } else { @{} }
    $o = $all["$scheme|$Subgroup|$Setting"]
    if (-not $o) { throw (Get-ZString 'perf.noPowerOriginal') }
    Set-ZPowerIndex $Subgroup $Setting $o.AC $o.DC $scheme
}

function Enable-ZUltimatePlan {
    # Duplicates the hidden Ultimate Performance scheme and activates it; remembers the plan to go back to.
    $current = Get-ZActiveScheme
    if ($current -ne (Get-ZSetting 'power.ultimateScheme')) { Set-ZSetting 'power.previousScheme' $current }
    $out = powercfg -duplicatescheme e9a42b02-d5df-448d-aa00-03f14749eb61 | Out-String
    if ($out -notmatch '([0-9a-f]{8}-[0-9a-f-]{27})') { throw (Get-ZString 'perf.ultimateUnavailable') }
    $guid = $Matches[1]
    powercfg /setactive $guid | Out-Null
    Set-ZSetting 'power.ultimateScheme' $guid
    Write-ZLog "Ultimate Performance scheme $guid created and activated"
}

function Disable-ZUltimatePlan {
    # Back to the previous plan (Balanced if unknown) and deletes the scheme Zenith created.
    $guid = Get-ZSetting 'power.ultimateScheme'
    $balanced = '381b4222-f694-41f0-9685-ff5bb260df2e'  # inline: this runs in the job runspace (no script variables)
    $target = Get-ZSetting 'power.previousScheme' $balanced
    if (-not $target -or $target -eq $guid) { $target = $balanced }
    powercfg /setactive $target | Out-Null
    if ($guid) { powercfg /delete $guid 2>&1 | Out-Null }
    Set-ZSetting 'power.ultimateScheme' $null
    Write-ZLog "Back to power scheme $target"
}

function Test-ZUltimatePlanActive {
    $g = Get-ZSetting 'power.ultimateScheme'
    [bool]($g -and $g -eq (Get-ZActiveScheme))
}

function Disable-ZHibernation { powercfg /hibernate off | Out-Null; if ($LASTEXITCODE -ne 0) { throw 'powercfg /hibernate off failed' } }
function Enable-ZHibernation { powercfg /hibernate on | Out-Null; if ($LASTEXITCODE -ne 0) { throw 'powercfg /hibernate on failed' } }
function Test-ZHibernationOff { (Get-ZRegValue 'HKLM:\SYSTEM\CurrentControlSet\Control\Power' 'HibernateEnabled').Value -eq 0 }

function Disable-ZMemoryCompression { Disable-MMAgent -MemoryCompression }
function Enable-ZMemoryCompression { Enable-MMAgent -MemoryCompression }
function Test-ZMemoryCompressionOff { -not (Get-MMAgent -ErrorAction Stop).MemoryCompression }

# ---- Startup apps: same switch as Task Manager (StartupApproved, first byte 02 = on, 03 = off).

function Get-ZStartupItem {
    $approvedRoot = 'Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved'
    $sources = @(
        @{ Key = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'; Approved = "HKCU:\$approvedRoot\Run" }
        @{ Key = 'HKLM:\Software\Microsoft\Windows\CurrentVersion\Run'; Approved = "HKLM:\$approvedRoot\Run" }
        @{ Key = 'HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Run'; Approved = "HKLM:\$approvedRoot\Run32" }
    )
    foreach ($s in $sources) {
        $props = Get-ItemProperty -LiteralPath $s.Key -ErrorAction SilentlyContinue
        if (-not $props) { continue }
        foreach ($p in $props.PSObject.Properties | Where-Object { $_.Name -notlike 'PS*' }) {
            New-ZStartupItem $p.Name ([string]$p.Value) $s.Approved $p.Name
        }
    }
    foreach ($f in @(@{ Dir = [Environment]::GetFolderPath('Startup'); Approved = "HKCU:\$approvedRoot\StartupFolder" },
            @{ Dir = [Environment]::GetFolderPath('CommonStartup'); Approved = "HKLM:\$approvedRoot\StartupFolder" })) {
        foreach ($file in Get-ChildItem -LiteralPath $f.Dir -File -ErrorAction SilentlyContinue | Where-Object Name -NE 'desktop.ini') {
            New-ZStartupItem $file.BaseName $file.FullName $f.Approved $file.Name
        }
    }
}

function New-ZStartupItem {
    param([string]$Name, [string]$Command, [string]$Approved, [string]$ValueName)
    $v = Get-ZRegValue $Approved $ValueName
    $enabled = -not ($v.Exists -and $v.Value -is [byte[]] -and $v.Value.Length -gt 0 -and ($v.Value[0] % 2) -eq 1)
    [pscustomobject]@{ Name = $Name; Command = $Command; Approved = $Approved; ValueName = $ValueName; Enabled = $enabled }
}

function Set-ZStartupItem {
    param([Parameter(Mandatory)]$Item, [Parameter(Mandatory)][bool]$Enabled)
    Backup-ZRegistryValue $Item.Approved $Item.ValueName
    $bytes = [byte[]]::new(12)
    $bytes[0] = if ($Enabled) { 2 } else { 3 }
    Set-ZRegValue $Item.Approved $Item.ValueName 'Binary' $bytes
    Write-ZLog "Startup item '$($Item.Name)' $(if ($Enabled) { 'enabled' } else { 'disabled' })"
}

# ---- Gaming session: temporary, nothing persists after Stop or a reboot.

$script:ZGamingState = $null
$script:ZGamingProcesses = 'OneDrive', 'PhoneExperienceHost', 'Widgets', 'WidgetService', 'GameBarPresenceWriter'

function Start-ZGamingSession {
    if ($script:ZGamingState) { return }
    $running = @(Get-Process -Name $script:ZGamingProcesses -ErrorAction SilentlyContinue)
    $state = [pscustomobject]@{
        Scheme  = Get-ZActiveScheme
        Restart = @($running | Where-Object { $_.Path } | Group-Object Name | ForEach-Object { $_.Group[0].Path })
    }
    $high = '8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c'
    $fast = if (Get-ZSetting 'power.ultimateScheme') { Get-ZSetting 'power.ultimateScheme' } else { $high }
    powercfg /setactive $fast 2>&1 | Out-Null
    $running | Stop-Process -Force -ErrorAction SilentlyContinue
    $script:ZGamingState = $state
    Write-ZLog "Gaming session started: closed $($running.Count) process(es), power scheme $fast"
    $running.Count
}

function Stop-ZGamingSession {
    $s = $script:ZGamingState
    if (-not $s) { return }
    powercfg /setactive $s.Scheme | Out-Null
    foreach ($exe in $s.Restart) { Start-Process -FilePath $exe -ErrorAction SilentlyContinue }
    $script:ZGamingState = $null
    Write-ZLog 'Gaming session stopped, settings restored'
}

# Presets: built-in (config/presets) and the user's own (%LOCALAPPDATA%\Zenith\presets), plus the headless CLI.
# Format: { id, name, description, tweaks: [ZT_], appx: [AX_], apps: [APP_], dns: provider id | null }
# Every preset, even built-in, goes through ConvertTo-ZPreset: unknown ids are dropped, never executed.

function Get-ZUserPresetDir {
    $d = Join-Path (Get-ZDataDir) 'presets'
    New-Item -ItemType Directory -Path $d -Force | Out-Null
    $d
}

function ConvertTo-ZPreset {
    param([Parameter(Mandatory)][string]$Json, [switch]$User)
    $o = $Json | ConvertFrom-Json
    $name = [string]$o.name
    if (-not $name) { throw (Get-ZString 'profiles.invalid') }
    $known = @{ ZT = @(Get-ZTweak).id; AX = @(Get-ZAppx).id; APP = @(Get-ZApp).id }
    $keep = { param($list, $ids) @($list | Where-Object { $_ -is [string] -and $ids -contains $_ }) }
    $id = if ($o.id -is [string] -and $o.id -match '^[a-z0-9-]{1,40}$') { $o.id } else { ConvertTo-ZPresetId $name }
    [pscustomobject]@{
        Id          = $id
        Name        = $name
        Description = [string]$o.description
        BuiltIn     = -not $User
        Tweaks      = & $keep $o.tweaks $known.ZT
        Appx        = & $keep $o.appx $known.AX
        Apps        = & $keep $o.apps $known.APP
        Dns         = if ($o.dns -is [string] -and @(Get-ZDnsProvider).id -contains $o.dns) { $o.dns } else { $null }
    }
}

function ConvertTo-ZPresetId {
    param([Parameter(Mandatory)][string]$Name)
    $slug = ($Name.ToLowerInvariant() -replace '[^a-z0-9]+', '-').Trim('-')
    if (-not $slug) { $slug = 'profile' }
    if ($slug.Length -gt 32) { $slug = $slug.Substring(0, 32) }
    "user-$slug"
}

function Get-ZPreset {
    foreach ($r in Get-ZResourceList 'config/presets/') { ConvertTo-ZPreset (Get-ZResource $r) }
    foreach ($f in Get-ChildItem -LiteralPath (Get-ZUserPresetDir) -Filter *.json -ErrorAction SilentlyContinue) {
        try { ConvertTo-ZPreset ([IO.File]::ReadAllText($f.FullName, [Text.Encoding]::UTF8)) -User }
        catch { Write-ZLog "Ignored invalid preset $($f.Name): $_" -Level WARN }
    }
}

function Get-ZPresetTitle { param([Parameter(Mandatory)]$Preset) if ($Preset.BuiltIn) { Get-ZString $Preset.Name } else { $Preset.Name } }
function Get-ZPresetDescription { param([Parameter(Mandatory)]$Preset) if ($Preset.BuiltIn) { Get-ZString $Preset.Description } else { $Preset.Description } }
function Get-ZPresetIds { param([Parameter(Mandatory)]$Preset) @(@($Preset.Tweaks) + @($Preset.Appx) + @($Preset.Apps)) }

function ConvertTo-ZPresetJson {
    # Exported presets carry plain-text names so they can be shared with any language.
    param([Parameter(Mandatory)]$Preset)
    [ordered]@{
        version = 1; id = $Preset.Id; name = Get-ZPresetTitle $Preset; description = Get-ZPresetDescription $Preset
        tweaks = @($Preset.Tweaks); appx = @($Preset.Appx); apps = @($Preset.Apps); dns = $Preset.Dns
    } | ConvertTo-Json -Depth 3
}

function Save-ZUserPreset {
    param([Parameter(Mandatory)]$Preset)
    $id = if ($Preset.BuiltIn) { ConvertTo-ZPresetId (Get-ZPresetTitle $Preset) } else { $Preset.Id }
    $copy = $Preset.PSObject.Copy()
    $copy.Id = $id
    $path = Join-Path (Get-ZUserPresetDir) "$id.json"
    [IO.File]::WriteAllText($path, (ConvertTo-ZPresetJson $copy), [Text.UTF8Encoding]::new($false))
    Write-ZLog "Preset saved: $path"
    $path
}

function Remove-ZUserPreset {
    param([Parameter(Mandatory)]$Preset)
    if ($Preset.BuiltIn) { return }
    Remove-Item -LiteralPath (Join-Path (Get-ZUserPresetDir) "$($Preset.Id).json") -ErrorAction SilentlyContinue
}

function New-ZPresetFromId {
    # A user preset from a list of selected ids (and an optional DNS provider).
    param([Parameter(Mandatory)][string]$Name, [string[]]$Ids = @(), [string]$Dns)
    $json = [ordered]@{
        name = $Name; description = ''; tweaks = @($Ids -like 'ZT_*'); appx = @($Ids -like 'AX_*'); apps = @($Ids -like 'APP_*'); dns = $Dns
    } | ConvertTo-Json -Depth 3
    ConvertTo-ZPreset $json -User
}

function Invoke-ZPresetBatch {
    # Tweaks + appx + apps through Invoke-ZApplyBatch, then the DNS. Same result shape.
    param([string[]]$Ids = @(), [string]$Dns, [switch]$SkipRestorePoint, [hashtable]$Sync = @{})
    $r = if ($Ids) { Invoke-ZApplyBatch -Ids $Ids -SkipRestorePoint:$SkipRestorePoint -Sync $Sync }
    else { [pscustomobject]@{ RestorePointFailed = $false; RestorePointDone = $script:ZRestorePointDone; Ok = @(); Failed = @(); Reboot = 0; Explorer = 0 } }
    if ($r.RestorePointFailed -or -not $Dns) { return $r }
    $p = Get-ZDnsProvider | Where-Object id -EQ $Dns
    try {
        $null = Set-ZDnsConfig -IPv4 $p.ipv4 -IPv6 $p.ipv6 -Sync $Sync
        $r.Ok = @($r.Ok) + "DNS_$Dns"
    }
    catch { $r.Failed = @($r.Failed) + [pscustomobject]@{ Id = "DNS_$Dns"; Title = "DNS $($p.name)"; Error = "$_" } }
    $r
}

function Resolve-ZPresetArgument {
    # -Config accepts a built-in preset id (gamer, office...) or a path to a preset file.
    param([Parameter(Mandatory)][string]$Config)
    if (Test-Path -LiteralPath $Config) { return ConvertTo-ZPreset ([IO.File]::ReadAllText((Resolve-Path -LiteralPath $Config), [Text.Encoding]::UTF8)) -User }
    $p = Get-ZPreset | Where-Object Id -EQ $Config
    if (-not $p) { throw ((Get-ZString 'cli.notFound') -f $Config) }
    $p
}

function Invoke-ZPresetHeadless {
    # zenith.ps1 -Config <file|id> -Run [-NoUI] [-Force] [-Reboot]. Returns the process exit code:
    # 0 = all applied, 1 = some items failed, 2 = stopped (no restore point and no -Force).
    param([Parameter(Mandatory)]$Preset, [switch]$Force, [switch]$Reboot)
    $ids = Get-ZPresetIds $Preset
    Write-Host ((Get-ZString 'cli.applying') -f (Get-ZPresetTitle $Preset), $ids.Count)
    Start-ZSession | Out-Null
    $sync = @{}
    $r = Invoke-ZPresetBatch -Ids $ids -Dns $Preset.Dns -Sync $sync
    if ($r.RestorePointFailed) {
        if (-not $Force) { Write-Warning (Get-ZString 'cli.noRestorePoint'); return 2 }
        Write-Warning (Get-ZString 'cli.forced')
        $r = Invoke-ZPresetBatch -Ids $ids -Dns $Preset.Dns -SkipRestorePoint -Sync $sync
    }
    Write-Host ((Get-ZString 'result.summary') -f @($r.Ok).Count, @($r.Failed).Count)
    foreach ($f in @($r.Failed)) { Write-Host "  - $($f.Title): $($f.Error)" -ForegroundColor Yellow }
    Write-ZLog "Headless preset $($Preset.Id): $(@($r.Ok).Count) ok, $(@($r.Failed).Count) failed"
    if ($Reboot) {
        Write-Host (Get-ZString 'cli.rebooting')
        Restart-Computer -Force
    }
    elseif ($r.Reboot -gt 0) { Write-Host ((Get-ZString 'result.reboot') -f $r.Reboot).Split('.')[0] }
    [int](@($r.Failed).Count -gt 0)
}

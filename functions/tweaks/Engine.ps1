# Declarative tweak engine. Tweak format: config/tweaks.json (see PLAN.md section 3), plus:
#   "recommended": true      -> part of the 1-click recommended optimisation
#   "requires": "nvidia"     -> hardware condition (Test-ZRequirement)
#   "warning": "<i18n key>"  -> shown on the card and in the confirmation
#   "originalValue": {"10": 2, "11": 3}  -> per-OS Windows default, used by Undo
#   "value": "<RemoveEntry>" -> applying deletes the value (e.g. a Run entry)
#   "detect": "Test-ZXxx"    -> state of script-based tweaks
#   "irreversible": true     -> Undo is best effort (reinstall); shown in red and confirmed separately
#   "power": [{ "subgroup", "setting", "ac"?, "dc"? }] -> powercfg values on the active plan;
#                              Undo puts back the first value Zenith saw (power-originals.json)

$script:ZTweaks = $null
$script:ZRequirementCache = @{}

function Test-ZRequirement {
    param([string]$Name)
    if (-not $Name) { return $true }
    if (-not $script:ZRequirementCache.ContainsKey($Name)) {
        $script:ZRequirementCache[$Name] = switch ($Name) {
            'nvidia' { [bool](Get-CimInstance Win32_VideoController -ErrorAction SilentlyContinue | Where-Object Name -Match 'NVIDIA') }
            'battery' { [bool](Get-CimInstance Win32_Battery -ErrorAction SilentlyContinue) }
            'ram32' { (Get-CimInstance Win32_ComputerSystem).TotalPhysicalMemory -ge 31GB }
            default { $false }
        }
    }
    $script:ZRequirementCache[$Name]
}

function Get-ZTweak {
    if (-not $script:ZTweaks) {
        $os = Get-ZCurrentOS
        # "| ForEach-Object { $_ }" unrolls the array PS 5.1 ConvertFrom-Json returns as one object.
        $script:ZTweaks = @(Get-ZResource 'config/tweaks.json' | ConvertFrom-Json | ForEach-Object { $_ } | ForEach-Object {
                $ok = (Test-ZOSCompatible $os $_.os ([int]$_.minBuild)) -and (Test-ZRequirement $_.requires) -and (Test-ZPowerItemsExist $_)
                $_ | Add-Member -NotePropertyName Compatible -NotePropertyValue $ok -PassThru
            })
    }
    $script:ZTweaks
}

function Test-ZPowerItemsExist {
    # Some power settings (e.g. PCIe ASPM) are missing on some PCs: such tweaks are shown as not compatible.
    param([Parameter(Mandatory)]$Tweak)
    foreach ($p in @($Tweak.power | Where-Object { $_ })) {
        try { $null = Get-ZPowerIndex $p.subgroup $p.setting } catch { return $false }
    }
    $true
}

function Test-ZRemoveMarker {
    param([AllowNull()]$Value)
    $Value -is [string] -and $Value -eq '<RemoveEntry>'
}

function Get-ZOriginalValue {
    param([Parameter(Mandatory)]$Entry)
    $o = $Entry.originalValue
    if ($o -is [System.Management.Automation.PSCustomObject]) { return $o.((Get-ZCurrentOS).Major) }
    $o
}

function Get-ZTweakItem {
    # Non-null items of one of a tweak's lists (registry / services / scheduledTasks).
    param([Parameter(Mandatory)]$Tweak, [Parameter(Mandatory)][string]$List)
    @($Tweak.$List | Where-Object { $_ })
}

function Get-ZTweakState {
    # Applied | NotApplied | Partial | Unknown (nothing checkable, e.g. script-only or all items missing).
    param([Parameter(Mandatory)]$Tweak)
    $checks = [System.Collections.Generic.List[bool]]::new()
    foreach ($r in Get-ZTweakItem $Tweak 'registry') {
        $cur = Get-ZRegValue $r.path $r.name
        if (Test-ZRemoveMarker $r.value) { $checks.Add(-not $cur.Exists) }
        else { $checks.Add($cur.Exists -and (Test-ZRegDataEqual $r.type $cur.Value $r.value)) }
    }
    foreach ($p in Get-ZTweakItem $Tweak 'power') {
        $cur = Get-ZPowerIndex $p.subgroup $p.setting
        $checks.Add(($null -eq $p.ac -or $cur.AC -eq $p.ac) -and ($null -eq $p.dc -or $cur.DC -eq $p.dc))
    }
    # "detect": name of a Zenith function returning $true when the tweak is applied (script-based tweaks).
    if ($Tweak.detect) { $checks.Add([bool](& $Tweak.detect)) }
    foreach ($s in Get-ZTweakItem $Tweak 'services') {
        $svc = Get-Service -Name $s.name -ErrorAction SilentlyContinue
        if ($svc) { $checks.Add($svc.StartType.ToString() -eq $s.startupType) }
    }
    foreach ($t in Get-ZTweakItem $Tweak 'scheduledTasks') {
        $task = Get-ZScheduledTask $t.path
        if ($task) { $checks.Add(($task.State -eq 'Disabled') -eq ($t.state -eq 'Disabled')) }
    }
    if ($checks.Count -eq 0) { return 'Unknown' }
    $n = @($checks | Where-Object { $_ }).Count
    if ($n -eq $checks.Count) { 'Applied' } elseif ($n -eq 0) { 'NotApplied' } else { 'Partial' }
}

function Get-ZTweakPlan {
    # Human-readable list of what Invoke-ZTweak would do: used by the dry-run and the advanced details.
    param([Parameter(Mandatory)]$Tweak, [switch]$Undo)
    foreach ($r in Get-ZTweakItem $Tweak 'registry') {
        $v = if ($Undo) { Get-ZOriginalValue $r } else { $r.value }
        $name = if ($r.name) { $r.name } else { '(Default)' }
        if (Test-ZRemoveMarker $v) { "REG DEL  $($r.path)\$name" }
        else { "REG SET  $($r.path)\$name = $(@($v) -join ', ') ($($r.type))" }
    }
    foreach ($s in Get-ZTweakItem $Tweak 'services') {
        "SERVICE  $($s.name) -> $(if ($Undo) { $s.originalType } else { $s.startupType })"
    }
    foreach ($t in Get-ZTweakItem $Tweak 'scheduledTasks') {
        "TASK     $($t.path) -> $(if ($Undo) { 'Enabled' } else { $t.state })"
    }
    foreach ($p in Get-ZTweakItem $Tweak 'power') {
        $what = if ($Undo) { 'original' } else { (@($(if ($null -ne $p.ac) { "AC=$($p.ac)" }), $(if ($null -ne $p.dc) { "DC=$($p.dc)" })) | Where-Object { $_ }) -join ' ' }
        "POWER    powercfg $($p.subgroup) $($p.setting) -> $what"
    }
    foreach ($line in @($(if ($Undo) { $Tweak.undoScript } else { $Tweak.invokeScript }) | Where-Object { $_ })) {
        "SCRIPT   $line"
    }
}

function Invoke-ZTweak {
    # Applies (or with -Undo reverts to the Windows default) one tweak. Every item is backed up first.
    param([Parameter(Mandatory)]$Tweak, [switch]$Undo)
    $ErrorActionPreference = 'Stop'
    foreach ($r in Get-ZTweakItem $Tweak 'registry') {
        Backup-ZRegistryValue $r.path $r.name
        $v = if ($Undo) { Get-ZOriginalValue $r } else { $r.value }
        if (Test-ZRemoveMarker $v) { Remove-ZRegValue $r.path $r.name -RemoveEmptyKey }
        else { Set-ZRegValue $r.path $r.name $r.type $v }
    }
    foreach ($s in Get-ZTweakItem $Tweak 'services') {
        if (-not (Get-Service -Name $s.name -ErrorAction SilentlyContinue)) {
            Write-ZLog "Service $($s.name) not present, skipped" -Level WARN
            continue
        }
        Backup-ZServiceState $s.name
        $type = if ($Undo) { $s.originalType } else { $s.startupType }
        Set-Service -Name $s.name -StartupType $type
        if ($type -eq 'Disabled') { Stop-Service -Name $s.name -Force -ErrorAction SilentlyContinue }
    }
    foreach ($t in Get-ZTweakItem $Tweak 'scheduledTasks') {
        $task = Get-ZScheduledTask $t.path
        if (-not $task) {
            Write-ZLog "Task $($t.path) not present on this build, skipped" -Level WARN
            continue
        }
        Backup-ZTaskState $t.path
        # Undo always re-enables: Windows ships these tasks enabled.
        if (-not $Undo -and $t.state -eq 'Disabled') { $task | Disable-ScheduledTask | Out-Null }
        else { $task | Enable-ScheduledTask | Out-Null }
    }
    # Scripts run before power settings: a plan switch (Ultimate Performance) must happen first.
    $code = @($(if ($Undo) { $Tweak.undoScript } else { $Tweak.invokeScript }) | Where-Object { $_ })
    if ($code) { & ([scriptblock]::Create($code -join "`n")) }
    foreach ($p in Get-ZTweakItem $Tweak 'power') {
        if ($Undo) { Restore-ZPowerOriginal $p.subgroup $p.setting }
        else {
            Save-ZPowerOriginal $p.subgroup $p.setting
            Set-ZPowerIndex $p.subgroup $p.setting $p.ac $p.dc
        }
    }
    Write-ZLog "$(if ($Undo) { 'Undid' } else { 'Applied' }) tweak $($Tweak.id)"
}

function Undo-ZTweak {
    param([Parameter(Mandatory)]$Tweak)
    Invoke-ZTweak $Tweak -Undo
}

function Invoke-ZTweakBatch {
    # Runs in the job runspace. $Sync (synchronized hashtable) carries Percent/Status back to the UI.
    param(
        [Parameter(Mandatory)][string[]]$Ids,
        [ValidateSet('apply', 'undo')][string]$Mode = 'apply',
        [switch]$SkipRestorePoint,
        [hashtable]$Sync = @{}
    )
    $tweaks = @(Get-ZTweak | Where-Object { $_.Compatible -and $Ids -contains $_.id })
    if (-not $SkipRestorePoint) {
        $Sync.Status = Get-ZString 'job.restorePoint'
        if (-not (New-ZRestorePoint)) { return [pscustomobject]@{ RestorePointFailed = $true } }
    }
    $ok = [System.Collections.Generic.List[object]]::new()
    $failed = [System.Collections.Generic.List[object]]::new()
    for ($i = 0; $i -lt $tweaks.Count; $i++) {
        $t = $tweaks[$i]
        $Sync.Percent = [int](100 * $i / $tweaks.Count)
        $Sync.Status = (Get-ZString 'job.applying') -f (Get-ZString $t.title)
        try {
            Invoke-ZTweak $t -Undo:($Mode -eq 'undo')
            $ok.Add($t)
        }
        catch {
            Write-ZLog "Tweak $($t.id) failed ($Mode): $_" -Level ERROR
            $failed.Add([pscustomobject]@{ Id = $t.id; Title = Get-ZString $t.title; Error = "$_" })
        }
    }
    $Sync.Percent = 100
    # Same result shape as Invoke-ZApplyBatch: Ok = ids, Failed = { Id, Title, Error }.
    [pscustomobject]@{
        RestorePointFailed = $false
        RestorePointDone   = $script:ZRestorePointDone
        Ok                 = @($ok.id)
        Failed             = $failed.ToArray()
        Reboot             = @($ok | Where-Object requiresReboot).Count
        Explorer           = @($ok | Where-Object requiresExplorerRestart).Count
    }
}

# Shared selection and bottom-bar actions. The selection holds prefixed ids from every page:
# ZT_ = tweak, AX_ = preinstalled app to remove, APP_ = application to install.

$script:ZSelection = [System.Collections.Generic.HashSet[string]]::new()
$script:ZBusy = $false
$script:ZPreventReinstall = $true
$script:ZAppStatus = @{}   # last queue status per app id, shown on the Applications page

function Update-ZSelectionCount {
    $c = $script:ZControls
    $c.SelCount.Text = (Get-ZString 'bottom.selected') -f $script:ZSelection.Count
    $enabled = $script:ZSelection.Count -gt 0 -and -not $script:ZBusy
    $c.ApplyButton.IsEnabled = $enabled
    $c.ClearButton.IsEnabled = $enabled
    $c.RevertButton.IsEnabled = $enabled
}

function Set-ZBusy {
    param([bool]$Busy)
    $script:ZBusy = $Busy
    if (-not $Busy) {
        $script:ZControls.Progress.Value = 0
        $script:ZControls.StatusText.Text = Get-ZString 'bottom.ready'
    }
    Update-ZSelectionCount
}

function Set-ZSelected {
    param([Parameter(Mandatory)][string]$Id, [bool]$Selected)
    if ($Selected) { [void]$script:ZSelection.Add($Id) } else { [void]$script:ZSelection.Remove($Id) }
    Update-ZSelectionCount
}

function Get-ZSelectedItem {
    # What Apply would do, as { Id, Title, Risky, Irreversible }. -TweaksOnly for Undo.
    param([switch]$TweaksOnly)
    foreach ($t in Get-ZTweak | Where-Object { $_.Compatible -and $script:ZSelection.Contains($_.id) }) {
        [pscustomobject]@{ Id = $t.id; Title = Get-ZString $t.title; Irreversible = [bool]$t.irreversible
            Risky = $t.risk -ne 'low' -or [bool]$t.warning
        }
    }
    if ($TweaksOnly) { return }
    foreach ($a in Get-ZAppx | Where-Object { $script:ZSelection.Contains($_.id) }) {
        [pscustomobject]@{ Id = $a.id; Title = $a.name; Risky = $false; Irreversible = $true }
    }
    foreach ($a in Get-ZApp | Where-Object { $script:ZSelection.Contains($_.id) }) {
        [pscustomobject]@{ Id = $a.id; Title = $a.name; Risky = $false; Irreversible = $false }
    }
}

function Invoke-ZAction {
    param(
        [Parameter(Mandatory)][ValidateSet('apply', 'undo')][string]$Mode,
        [switch]$SkipRestorePoint,
        [switch]$UseChoco,
        [switch]$NoConfirm
    )
    if ($script:ZBusy) { return }
    $items = @(Get-ZSelectedItem -TweaksOnly:($Mode -eq 'undo'))
    if (-not $items) { return }
    if (-not $NoConfirm) {
        $msg = (Get-ZString "confirm.$Mode") -f $items.Count
        $risky = @($items | Where-Object { $_.Risky -and -not $_.Irreversible })
        $final = @($items | Where-Object Irreversible)
        if ($risky) { $msg += "`n`n" + (Get-ZString 'confirm.risky') + "`n" + (($risky | ForEach-Object { '- ' + $_.Title }) -join "`n") }
        if ($final -and $Mode -eq 'apply') {
            $msg += "`n`n" + (Get-ZString 'confirm.irreversible') + "`n" + (($final | ForEach-Object { '- ' + $_.Title }) -join "`n")
        }
        $icon = if ($risky -or $final) { 'Warning' } else { 'Question' }
        if ((Show-ZMessage $msg -Buttons YesNo -Icon $icon) -ne 'Yes') { return }
    }
    if (-not $script:ZSession) { Start-ZSession | Out-Null }
    Set-ZBusy $true
    $ids = [string[]]@($items.Id)
    Write-ZLog "Starting $Mode of $($ids.Count) item(s): $($ids -join ', ')"
    if ($Mode -eq 'apply') {
        $command = 'Invoke-ZApplyBatch'
        $params = @{ Ids = $ids; SkipRestorePoint = [bool]$SkipRestorePoint; PreventReinstall = [bool]$script:ZPreventReinstall; UseChoco = [bool]$UseChoco }
    }
    else {
        $command = 'Invoke-ZTweakBatch'
        $params = @{ Ids = $ids; Mode = 'undo'; SkipRestorePoint = [bool]$SkipRestorePoint }
    }
    [void](Start-ZJob -Command $command -Parameters $params -Context @{ Mode = $Mode; UseChoco = [bool]$UseChoco } `
            -OnTick { Update-ZAppStatus $args[0] } -OnComplete { Complete-ZAction $args[0] $args[2] })
}

function Complete-ZAction {
    param($Result, [hashtable]$Context)
    Set-ZBusy $false
    if (-not $Result) { [void](Show-ZMessage (Get-ZString 'result.crashed') -Icon Error); return }
    if ($Result.RestorePointFailed) {
        if ((Show-ZMessage (Get-ZString 'confirm.noRestorePoint') -Buttons YesNo -Icon Warning) -eq 'Yes') {
            Invoke-ZAction $Context.Mode -SkipRestorePoint -UseChoco:$Context.UseChoco -NoConfirm
        }
        return
    }
    $script:ZRestorePointDone = $Result.RestorePointDone
    $failed = @($Result.Failed)
    $okIds = @($Result.Ok)

    # Refresh what changed: tweak states, installed apps, removed appx.
    $script:ZSelection.Clear()
    foreach ($f in $failed) { [void]$script:ZSelection.Add($f.Id) }  # keep failures selected to retry
    $installed = @(Get-ZApp | Where-Object { $okIds -contains $_.id -and $_.winget } | ForEach-Object winget)
    if ($installed) { $script:ZInstalledIds = @($script:ZInstalledIds) + $installed }
    if ($okIds -like 'AX_*') { $script:ZInstalledAppx = $null }
    Update-ZTweakState
    Update-ZSelectionCount
    Show-ZPage $script:ZCurrentPage

    $msg = (Get-ZString 'result.summary') -f $okIds.Count, $failed.Count
    if ($failed) { $msg += "`n" + (($failed | ForEach-Object { '- ' + $_.Title + $(if ($_.Error) { ' : ' + $_.Error }) }) -join "`n") }
    $script:ZControls.StatusText.Text = $msg.Split("`n")[0]
    Request-ZRestart -Message $msg -Reboot ([int]$Result.Reboot) -Explorer ([int]$Result.Explorer)

    # winget failed for some apps: offer Chocolatey once, with the user's consent.
    $chocoable = @($failed | Where-Object { $_.Id -like 'APP_*' -and $_.Choco })
    if ($chocoable -and -not $Context.UseChoco) {
        if ((Show-ZMessage ((Get-ZString 'confirm.choco') -f $chocoable.Count) -Buttons YesNo -Icon Question) -eq 'Yes') {
            $script:ZSelection.Clear()
            foreach ($f in $chocoable) { [void]$script:ZSelection.Add($f.Id) }
            Invoke-ZAction 'apply' -UseChoco -NoConfirm
        }
    }
}

function Request-ZRestart {
    # Groups restarts at the end: PC reboot covers Explorer; nothing restarts without a Yes.
    param([string]$Message, [int]$Reboot, [int]$Explorer)
    if ($Reboot -gt 0) {
        if ((Show-ZMessage ($Message + "`n`n" + ((Get-ZString 'result.reboot') -f $Reboot)) -Buttons YesNo) -eq 'Yes') {
            Write-ZLog 'Restarting the computer at user request'
            Restart-Computer -Force
        }
    }
    elseif ($Explorer -gt 0) {
        if ((Show-ZMessage ($Message + "`n`n" + ((Get-ZString 'result.explorer') -f $Explorer)) -Buttons YesNo) -eq 'Yes') {
            Restart-ZExplorer
        }
    }
    else { [void](Show-ZMessage $Message) }
}

function Restart-ZExplorer {
    # Windows restarts the shell by itself when explorer.exe exits.
    Write-ZLog 'Restarting Explorer'
    Stop-Process -Name explorer -Force -ErrorAction SilentlyContinue
}

function Invoke-ZRevertSession {
    # Latest session by default; the Log page passes any older session file.
    param([string]$File)
    if ($script:ZBusy) { return }
    $file = if ($File) { Get-Item -LiteralPath $File -ErrorAction SilentlyContinue } else { Get-ZLatestBackup }
    if (-not $file) { [void](Show-ZMessage (Get-ZString 'revert.none')); return }
    $when = [datetime]::ParseExact($file.BaseName, 'yyyyMMdd-HHmmss', $null).ToString('g', [Globalization.CultureInfo]::CurrentUICulture)
    if ((Show-ZMessage ((Get-ZString 'confirm.revertSession') -f $when) -Buttons YesNo -Icon Warning) -ne 'Yes') { return }
    Set-ZBusy $true
    [void](Start-ZJob -Command 'Restore-ZBackup' -Parameters @{ File = $file.FullName } -OnComplete {
            Set-ZBusy $false
            $script:ZSession = $null  # later changes go to a new session file
            Update-ZTweakState
            Show-ZPage $script:ZCurrentPage
            Request-ZRestart -Message ((Get-ZString 'result.reverted') -f [int]$args[0]) -Explorer 1
        })
}

function Invoke-ZRecommended {
    # 1-click: recommended tweaks + recommended preinstalled junk (ads, games). No app installs.
    $ids = @(Get-ZTweak | Where-Object { $_.Compatible -and $_.recommended } | ForEach-Object id) +
    @(Get-ZAppx | Where-Object recommended | ForEach-Object id)
    if ((Show-ZMessage ((Get-ZString 'confirm.recommended') -f $ids.Count) -Buttons YesNo -Icon Question) -ne 'Yes') { return }
    $script:ZSelection.Clear()
    foreach ($id in $ids) { [void]$script:ZSelection.Add($id) }
    Update-ZSelectionCount
    Invoke-ZAction 'apply' -NoConfirm
}

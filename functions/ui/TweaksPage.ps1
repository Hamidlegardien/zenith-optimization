# Optimisations page: tweak cards, selection, Basic/Advanced filter, apply / undo / revert session.

$script:ZSelection = [System.Collections.Generic.HashSet[string]]::new()
$script:ZMode = 'basic'
$script:ZTweakStates = $null
$script:ZTweaksPage = $null
$script:ZBusy = $false
$script:ZCategories = 'privacy', 'personalization'

function Test-ZTweakVisible {
    param([Parameter(Mandatory)]$Tweak)
    if ($script:ZMode -eq 'advanced') { return $true }
    $Tweak.Compatible -and $Tweak.level -eq 'basic' -and $Tweak.risk -eq 'low'
}

function Test-ZTweakMatch {
    param([Parameter(Mandatory)]$Tweak, [string]$Query)
    if (-not $Query) { return $true }
    foreach ($text in (Get-ZString $Tweak.title), (Get-ZString $Tweak.description)) {
        if ($text.IndexOf($Query, [StringComparison]::OrdinalIgnoreCase) -ge 0) { return $true }
    }
    $false
}

function Update-ZTweakState {
    $script:ZTweakStates = @{}
    foreach ($t in Get-ZTweak | Where-Object Compatible) { $script:ZTweakStates[$t.id] = Get-ZTweakState $t }
}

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

function Set-ZBadge {
    param([Parameter(Mandatory)]$Border, [Parameter(Mandatory)]$TextBlock, [string]$Text, [string]$Brush)
    $TextBlock.Text = $Text
    $TextBlock.SetResourceReference([Windows.Controls.TextBlock]::ForegroundProperty, $Brush)
    $Border.SetResourceReference([Windows.Controls.Border]::BorderBrushProperty, $Brush)
    $Border.Visibility = 'Visible'
}

function New-ZTweakCard {
    param([Parameter(Mandatory)]$Tweak)
    $card = [Windows.Markup.XamlReader]::Parse((Get-ZResource 'xaml/pages/TweakCard.xaml'))
    $card.FindName('Title').Text = Get-ZString $Tweak.title
    $card.FindName('Desc').Text = Get-ZString $Tweak.description

    $check = $card.FindName('Check')
    $check.Tag = $Tweak.id
    $check.IsChecked = $script:ZSelection.Contains($Tweak.id)
    $check.IsEnabled = $Tweak.Compatible
    $check.Add_Checked({ param($s) [void]$script:ZSelection.Add($s.Tag); Update-ZSelectionCount })
    $check.Add_Unchecked({ param($s) [void]$script:ZSelection.Remove($s.Tag); Update-ZSelectionCount })

    $note = $card.FindName('Note')
    if (-not $Tweak.Compatible) {
        $card.Opacity = 0.55
        $note.Text = Get-ZString 'tweak.incompatible'
        $note.Visibility = 'Visible'
    }
    elseif ($Tweak.warning) {
        $note.Text = Get-ZString $Tweak.warning
        $note.Visibility = 'Visible'
    }

    if ($Tweak.Compatible -and $script:ZTweakStates) {
        $state = $script:ZTweakStates[$Tweak.id]
        $brush = @{ Applied = 'Good'; Partial = 'Warn'; NotApplied = 'TextMuted'; Unknown = 'TextMuted' }[$state]
        $key = 'state.' + $state.Substring(0, 1).ToLower() + $state.Substring(1)
        Set-ZBadge $card.FindName('StateBadge') $card.FindName('StateText') (Get-ZString $key) $brush
    }
    if ($script:ZMode -eq 'advanced') {
        $brush = @{ low = 'Good'; medium = 'Warn'; high = 'Bad' }[$Tweak.risk]
        Set-ZBadge $card.FindName('RiskBadge') $card.FindName('RiskText') (Get-ZString "risk.$($Tweak.risk)") $brush
        $details = $card.FindName('Details')
        $details.Header = Get-ZString 'tweak.details'
        $details.Visibility = 'Visible'
        $card.FindName('DetailsText').Text = (@(Get-ZTweakPlan $Tweak) -join "`n")
    }
    $card
}

function Update-ZTweakList {
    if (-not $script:ZTweaksPage) { return }
    $list = $script:ZTweaksPage.FindName('TweakList')
    $list.Children.Clear()
    $query = $script:ZControls.SearchBox.Text.Trim()
    foreach ($cat in $script:ZCategories) {
        $items = @(Get-ZTweak | Where-Object { $_.category -eq $cat -and (Test-ZTweakVisible $_) -and (Test-ZTweakMatch $_ $query) })
        if (-not $items) { continue }
        $header = [Windows.Controls.TextBlock]::new()
        $header.Text = Get-ZString "category.$cat"
        $header.FontSize = 16
        $header.FontWeight = 'SemiBold'
        $header.Margin = '0,8,0,8'
        [void]$list.Children.Add($header)
        foreach ($t in $items) { [void]$list.Children.Add((New-ZTweakCard $t)) }
    }
    if ($list.Children.Count -eq 0) {
        $empty = [Windows.Controls.TextBlock]::new()
        $empty.Text = Get-ZString 'tweaks.none'
        $empty.SetResourceReference([Windows.Controls.TextBlock]::ForegroundProperty, 'TextMuted')
        [void]$list.Children.Add($empty)
    }
}

function Initialize-ZtweaksPage {
    # Called by Show-ZPage 'tweaks'.
    param([Parameter(Mandatory)]$Page)
    $script:ZTweaksPage = $Page
    if (-not $script:ZTweakStates) { Update-ZTweakState }
    $Page.FindName('PreviewButton').Visibility = if ($script:ZMode -eq 'advanced') { 'Visible' } else { 'Collapsed' }
    $Page.FindName('PreviewButton').Add_Click({ Show-ZTweakPreview })
    $Page.FindName('RevertSessionButton').Add_Click({ Invoke-ZRevertSession })
    Update-ZTweakList
}

function Set-ZMode {
    param([Parameter(Mandatory)][ValidateSet('basic', 'advanced')][string]$Mode)
    if ($script:ZMode -eq $Mode) { return }
    $script:ZMode = $Mode
    Set-ZSetting 'mode' $Mode
    # Never keep hidden tweaks selected: what you see is what gets applied.
    foreach ($t in Get-ZTweak | Where-Object { -not (Test-ZTweakVisible $_) }) { [void]$script:ZSelection.Remove($t.id) }
    Update-ZSelectionCount
    Show-ZPage $script:ZCurrentPage
}

function Get-ZSelectedTweak {
    @(Get-ZTweak | Where-Object { $_.Compatible -and $script:ZSelection.Contains($_.id) })
}

function Show-ZTweakPreview {
    $tweaks = Get-ZSelectedTweak
    if (-not $tweaks) { [void](Show-ZMessage (Get-ZString 'preview.empty')); return }
    $text = ($tweaks | ForEach-Object { "# $(Get-ZString $_.title)`n" + (@(Get-ZTweakPlan $_) -join "`n") }) -join "`n`n"
    Show-ZTextDialog (Get-ZString 'preview.title') $text
}

function Invoke-ZTweakAction {
    param(
        [Parameter(Mandatory)][ValidateSet('apply', 'undo')][string]$Mode,
        [switch]$SkipRestorePoint,
        [switch]$NoConfirm
    )
    if ($script:ZBusy) { return }
    $tweaks = Get-ZSelectedTweak
    if (-not $tweaks) { return }
    if (-not $NoConfirm) {
        $msg = (Get-ZString "confirm.$Mode") -f $tweaks.Count
        $risky = @($tweaks | Where-Object { $_.risk -ne 'low' -or $_.warning })
        if ($risky) {
            $msg += "`n`n" + (Get-ZString 'confirm.risky') + "`n" + (($risky | ForEach-Object { '- ' + (Get-ZString $_.title) }) -join "`n")
        }
        $icon = if ($risky) { 'Warning' } else { 'Question' }
        if ((Show-ZMessage $msg -Buttons YesNo -Icon $icon) -ne 'Yes') { return }
    }
    if (-not $script:ZSession) { Start-ZSession | Out-Null }
    Set-ZBusy $true
    Write-ZLog "Starting $Mode of $($tweaks.Count) tweak(s): $(($tweaks.id) -join ', ')"
    [void](Start-ZJob -Command 'Invoke-ZTweakBatch' -Context @{ Mode = $Mode } `
            -Parameters @{ Ids = [string[]]$tweaks.id; Mode = $Mode; SkipRestorePoint = [bool]$SkipRestorePoint } `
            -OnComplete { Complete-ZTweakAction $args[0] $args[2] })
}

function Complete-ZTweakAction {
    param($Result, [hashtable]$Context)
    Set-ZBusy $false
    if (-not $Result) { [void](Show-ZMessage (Get-ZString 'result.crashed') -Icon Error); return }
    if ($Result.RestorePointFailed) {
        if ((Show-ZMessage (Get-ZString 'confirm.noRestorePoint') -Buttons YesNo -Icon Warning) -eq 'Yes') {
            Invoke-ZTweakAction $Context.Mode -SkipRestorePoint -NoConfirm
        }
        return
    }
    $script:ZRestorePointDone = $Result.RestorePointDone
    $failed = @($Result.Failed)
    $script:ZSelection.Clear()
    foreach ($f in $failed) { [void]$script:ZSelection.Add($f.Tweak.id) }  # keep failures selected to retry
    Update-ZTweakState
    Update-ZSelectionCount
    Update-ZTweakList

    $msg = (Get-ZString 'result.summary') -f @($Result.Ok).Count, $failed.Count
    if ($failed) { $msg += "`n" + (($failed | ForEach-Object { '- ' + (Get-ZString $_.Tweak.title) }) -join "`n") }
    $script:ZControls.StatusText.Text = $msg.Split("`n")[0]
    Request-ZRestart -Message $msg -Reboot $Result.Reboot -Explorer $Result.Explorer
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
    if ($script:ZBusy) { return }
    $file = Get-ZLatestBackup
    if (-not $file) { [void](Show-ZMessage (Get-ZString 'revert.none')); return }
    $when = [datetime]::ParseExact($file.BaseName, 'yyyyMMdd-HHmmss', $null).ToString('g', [Globalization.CultureInfo]::CurrentUICulture)
    if ((Show-ZMessage ((Get-ZString 'confirm.revertSession') -f $when) -Buttons YesNo -Icon Warning) -ne 'Yes') { return }
    Set-ZBusy $true
    [void](Start-ZJob -Command 'Restore-ZBackup' -Parameters @{ File = $file.FullName } -OnComplete {
            param($Result)
            Set-ZBusy $false
            $script:ZSession = $null  # later changes go to a new session file
            Update-ZTweakState
            Update-ZTweakList
            Request-ZRestart -Message ((Get-ZString 'result.reverted') -f [int]$Result) -Explorer 1
        })
}

function Invoke-ZRecommended {
    # 1-click: every compatible tweak marked "recommended" (Phase 3 adds debloat apps).
    $ids = @(Get-ZTweak | Where-Object { $_.Compatible -and $_.recommended } | ForEach-Object id)
    if ((Show-ZMessage ((Get-ZString 'confirm.recommended') -f $ids.Count) -Buttons YesNo -Icon Question) -ne 'Yes') { return }
    $script:ZSelection.Clear()
    foreach ($id in $ids) { [void]$script:ZSelection.Add($id) }
    Update-ZSelectionCount
    Invoke-ZTweakAction 'apply' -NoConfirm
}

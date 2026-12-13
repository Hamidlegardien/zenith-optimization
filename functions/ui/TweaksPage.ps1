# Tweak cards, shared by the Optimisations page (privacy, personalization) and the Debloat page (debloat).

$script:ZMode = 'basic'
$script:ZTweakStates = $null
$script:ZTweaksPage = $null          # page holding a "TweakList" panel, or $null
$script:ZCategories = @()            # tweak categories shown on that page

function Test-ZTweakVisible {
    param([Parameter(Mandatory)]$Tweak)
    if ($script:ZMode -eq 'advanced') { return $true }
    $Tweak.Compatible -and $Tweak.level -eq 'basic' -and $Tweak.risk -eq 'low'
}

function Test-ZTextMatch {
    param([string[]]$Text, [string]$Query)
    if (-not $Query) { return $true }
    foreach ($t in $Text) { if ($t -and $t.IndexOf($Query, [StringComparison]::OrdinalIgnoreCase) -ge 0) { return $true } }
    $false
}

function Update-ZTweakState {
    # Reads only the current page's tweaks; other pages read theirs when opened (keeps page switches fast).
    # -Missing keeps the states already read; without it (after applying changes) everything is read again.
    param([switch]$Missing)
    if (-not $Missing -or -not $script:ZTweakStates) { $script:ZTweakStates = @{} }
    # One broken check (missing service, setting, permission) must never break a whole page.
    foreach ($t in Get-ZTweak | Where-Object { $_.Compatible -and $_.category -in $script:ZCategories -and -not $script:ZTweakStates.ContainsKey($_.id) }) {
        $script:ZTweakStates[$t.id] = try { Get-ZTweakState $t }
        catch { Write-ZLog "State check failed for $($t.id): $_" -Level WARN; 'Unknown' }
    }
}

function Set-ZBadge {
    param([Parameter(Mandatory)]$Border, [Parameter(Mandatory)]$TextBlock, [string]$Text, [string]$Brush)
    $TextBlock.Text = $Text
    $TextBlock.SetResourceReference([Windows.Controls.TextBlock]::ForegroundProperty, $Brush)
    $Border.SetResourceReference([Windows.Controls.Border]::BorderBrushProperty, $Brush)
    $Border.Visibility = 'Visible'
}

function New-ZHeader {
    param([Parameter(Mandatory)][string]$Text)
    $h = [Windows.Controls.TextBlock]::new()
    $h.Text = $Text
    $h.FontSize = 16
    $h.FontWeight = 'SemiBold'
    $h.Margin = '0,12,0,8'
    $h
}

function New-ZTweakCard {
    param([Parameter(Mandatory)]$Tweak)
    if (-not $script:ZTweakCardXaml) { $script:ZTweakCardXaml = Get-ZResource 'xaml/pages/TweakCard.xaml' }
    $card = [Windows.Markup.XamlReader]::Parse($script:ZTweakCardXaml)
    $card.FindName('Title').Text = Get-ZString $Tweak.title
    $card.FindName('Desc').Text = Get-ZString $Tweak.description

    $check = $card.FindName('Check')
    $check.Tag = $Tweak.id
    $check.IsEnabled = $Tweak.Compatible
    # Ticked = will change: the card is framed in the accent colour (unticked: back to the style, with its hover).
    # Card (Border) > Grid > StackPanel > CheckBox: the card is three parents up.
    $check.Add_Checked({ param($s) Set-ZSelected $s.Tag $true; $s.Parent.Parent.Parent.SetResourceReference([Windows.Controls.Border]::BorderBrushProperty, 'Accent') })
    $check.Add_Unchecked({ param($s) Set-ZSelected $s.Tag $false; $s.Parent.Parent.Parent.ClearValue([Windows.Controls.Border]::BorderBrushProperty) })
    $check.IsChecked = $script:ZSelection.Contains($Tweak.id)

    $note = $card.FindName('Note')
    if (-not $Tweak.Compatible) {
        $card.Opacity = 0.55
        $note.Text = Get-ZString 'tweak.incompatible'
        $note.Visibility = 'Visible'
    }
    elseif ($Tweak.warning) {
        $note.Text = Get-ZString $Tweak.warning
        if ($Tweak.irreversible -or $Tweak.risk -eq 'high') { $note.SetResourceReference([Windows.Controls.TextBlock]::ForegroundProperty, 'Bad') }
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
        $details.Tag = $Tweak
        # Built on first open only: most cards are never expanded.
        $details.Add_Expanded({ param($s) $t = $s.Content; if (-not $t.Text) { $t.Text = (@(Get-ZTweakPlan $s.Tag) -join "`n") } })
    }
    $card
}

function Update-ZTweakList {
    if (-not $script:ZTweaksPage) { return }
    $list = $script:ZTweaksPage.FindName('TweakList')
    $list.Children.Clear()
    $query = $script:ZControls.SearchBox.Text.Trim()
    foreach ($cat in $script:ZCategories) {
        $items = @(Get-ZTweak | Where-Object {
                $_.category -eq $cat -and (Test-ZTweakVisible $_) -and (Test-ZTextMatch @((Get-ZString $_.title), (Get-ZString $_.description)) $query)
            })
        if (-not $items) { continue }
        [void]$list.Children.Add((New-ZHeader (Get-ZString "category.$cat")))
        foreach ($t in $items) { [void]$list.Children.Add((New-ZTweakCard $t)) }
    }
    if ($list.Children.Count -eq 0) {
        $empty = [Windows.Controls.TextBlock]::new()
        $empty.Text = Get-ZString 'tweaks.none'
        $empty.SetResourceReference([Windows.Controls.TextBlock]::ForegroundProperty, 'TextMuted')
        [void]$list.Children.Add($empty)
    }
}

function Initialize-ZTweakArea {
    # Wires a page that has a TweakList (and optionally PreviewButton / RevertSessionButton).
    param([Parameter(Mandatory)]$Page, [Parameter(Mandatory)][string[]]$Categories)
    $script:ZTweaksPage = $Page
    $script:ZCategories = $Categories
    Update-ZTweakState -Missing
    $preview = $Page.FindName('PreviewButton')
    if ($preview) {
        $preview.Visibility = if ($script:ZMode -eq 'advanced') { 'Visible' } else { 'Collapsed' }
        $preview.Add_Click({ Show-ZTweakPreview })
    }
    $revert = $Page.FindName('RevertSessionButton')
    if ($revert) { $revert.Add_Click({ Invoke-ZRevertSession }) }
    Update-ZTweakList
}

function Initialize-ZtweaksPage {
    # Called by Show-ZPage 'tweaks'.
    param([Parameter(Mandatory)]$Page)
    Initialize-ZTweakArea $Page 'privacy', 'personalization'
}

function Set-ZMode {
    param([Parameter(Mandatory)][ValidateSet('basic', 'advanced')][string]$Mode)
    if ($script:ZMode -eq $Mode) { return }
    $script:ZMode = $Mode
    Set-ZSetting 'mode' $Mode
    # Keep the top bar switch in step when the mode changes from code.
    $script:ZControls.ModeAdvanced.IsChecked = $Mode -eq 'advanced'
    $script:ZControls.ModeBasic.IsChecked = $Mode -eq 'basic'
    # Never keep hidden tweaks selected: what you see is what gets applied.
    foreach ($t in Get-ZTweak | Where-Object { -not (Test-ZTweakVisible $_) }) { [void]$script:ZSelection.Remove($t.id) }
    Update-ZSelectionCount
    Show-ZPage $script:ZCurrentPage
}

function Show-ZTweakPreview {
    $tweaks = @(Get-ZTweak | Where-Object { $_.Compatible -and $script:ZSelection.Contains($_.id) })
    if (-not $tweaks) { [void](Show-ZMessage (Get-ZString 'preview.empty')); return }
    $text = ($tweaks | ForEach-Object { "# $(Get-ZString $_.title)`n" + (@(Get-ZTweakPlan $_) -join "`n") }) -join "`n`n"
    Show-ZTextDialog (Get-ZString 'preview.title') $text
}

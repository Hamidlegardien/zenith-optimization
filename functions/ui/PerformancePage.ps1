# Performance page: gaming session, startup apps, performance tweak cards.

function Initialize-ZperformancePage {
    # Called by Show-ZPage 'performance'.
    param([Parameter(Mandatory)]$Page)
    $script:ZTweaksPage = $Page  # handlers below read controls from it
    $active = [bool]$script:ZGamingState
    $Page.FindName('GamingButtonText').Text = Get-ZString $(if ($active) { 'perf.gamingStop' } else { 'perf.gamingStart' })
    $Page.FindName('GamingStatus').Text = Get-ZString $(if ($active) { 'perf.gamingActive' } else { 'perf.gamingIdle' })
    $Page.FindName('GamingButton').Add_Click({ Switch-ZGamingSession })

    $items = @(Get-ZStartupItem)
    $Page.FindName('StartupHeader').Text = (Get-ZString 'perf.startupTitle') -f @($items | Where-Object Enabled).Count, $items.Count
    $list = $Page.FindName('StartupList')
    foreach ($item in $items | Sort-Object Name) {
        $check = [Windows.Controls.CheckBox]::new()
        $check.Tag = $item
        $check.IsChecked = $item.Enabled
        $check.Margin = '0,0,0,6'
        $check.SetResourceReference([Windows.Controls.Control]::ForegroundProperty, 'Text')
        $panel = [Windows.Controls.StackPanel]::new()
        $name = [Windows.Controls.TextBlock]::new()
        $name.Text = $item.Name
        $cmd = [Windows.Controls.TextBlock]::new()
        $cmd.Text = $item.Command
        $cmd.FontSize = 11
        $cmd.TextTrimming = 'CharacterEllipsis'
        $cmd.MaxWidth = 700
        $cmd.FlowDirection = 'LeftToRight'
        $cmd.SetResourceReference([Windows.Controls.TextBlock]::ForegroundProperty, 'TextMuted')
        [void]$panel.Children.Add($name)
        [void]$panel.Children.Add($cmd)
        $check.Content = $panel
        $check.Add_Checked({ param($s) Set-ZStartupItemUi $s.Tag $true })
        $check.Add_Unchecked({ param($s) Set-ZStartupItemUi $s.Tag $false })
        [void]$list.Children.Add($check)
    }
    Initialize-ZTweakArea $Page 'performance'
}

function Set-ZStartupItemUi {
    # Immediate, like Task Manager; backed up in the session so "Undo last session" restores it.
    param([Parameter(Mandatory)]$Item, [bool]$Enabled)
    if (-not $script:ZSession) { Start-ZSession | Out-Null }
    try { Set-ZStartupItem $Item $Enabled; $Item.Enabled = $Enabled }
    catch { [void](Show-ZMessage ("$(Get-ZString 'result.crashed')`n$_") -Icon Error) }
}

function Switch-ZGamingSession {
    if ($script:ZGamingState) { Stop-ZGamingSession }
    else {
        $msg = (Get-ZString 'perf.gamingConfirm') -f ($script:ZGamingProcesses -join ', ')
        if ((Show-ZMessage $msg -Buttons YesNo -Icon Question) -ne 'Yes') { return }
        $n = Start-ZGamingSession
        $script:ZControls.StatusText.Text = (Get-ZString 'perf.gamingStarted') -f $n
    }
    Show-ZPage $script:ZCurrentPage
}

# Windows features page: current state (background scan), tick / untick, apply the differences.

$script:ZFeatureStates = $null   # id -> Enabled | Disabled | Unavailable

function Initialize-ZfeaturesPage {
    # Called by Show-ZPage 'features'.
    param([Parameter(Mandatory)]$Page)
    $script:ZTweaksPage = $Page
    $Page.FindName('ApplyFeaturesButton').Add_Click({ Invoke-ZFeatureChange })
    if ($null -eq $script:ZFeatureStates) {
        if (-not $script:ZBusy) {
            Set-ZBusy $true
            [void](Start-ZJob -Command 'Get-ZFeatureState' -Context @{ Quiet = $true } -OnComplete {
                    Set-ZBusy $false
                    $script:ZFeatureStates = @{}
                    foreach ($r in @($args[0])) { if ($r) { $script:ZFeatureStates[$r.Id] = $r.State } }
                    if ($script:ZCurrentPage -eq 'features') { Show-ZPage 'features' }
                })
        }
        return
    }
    $Page.FindName('ScanText').Visibility = 'Collapsed'
    $list = $Page.FindName('FeatureList')
    foreach ($f in Get-ZFeature) {
        $state = $script:ZFeatureStates[$f.id]
        if (-not $state) { $state = 'Unavailable' }   # unknown is never offered
        $cb = [Windows.Controls.CheckBox]::new()
        $cb.Tag = $f.id
        $cb.Margin = '0,0,0,10'
        $cb.IsChecked = $state -eq 'Enabled'
        $cb.IsEnabled = $state -ne 'Unavailable'
        $cb.SetResourceReference([Windows.Controls.Control]::ForegroundProperty, 'Text')
        $sp = [Windows.Controls.StackPanel]::new()
        $t = [Windows.Controls.TextBlock]::new(); $t.Text = Get-ZString $f.title; $t.FontWeight = 'SemiBold'
        $d = [Windows.Controls.TextBlock]::new(); $d.Text = Get-ZString $f.description; $d.TextWrapping = 'Wrap'
        $d.SetResourceReference([Windows.Controls.TextBlock]::ForegroundProperty, 'TextMuted')
        [void]$sp.Children.Add($t); [void]$sp.Children.Add($d)
        $noteKey = if ($state -eq 'Unavailable') { if ($f.notHome) { 'features.notHome' } else { 'features.unavailable' } } elseif ($f.warning) { $f.warning }
        if ($noteKey) {
            $n = [Windows.Controls.TextBlock]::new(); $n.Text = Get-ZString $noteKey; $n.TextWrapping = 'Wrap'
            $n.SetResourceReference([Windows.Controls.TextBlock]::ForegroundProperty, 'Warn')
            [void]$sp.Children.Add($n)
        }
        $cb.Content = $sp
        $cb.Add_Click({ Update-ZFeatureApply })
        [void]$list.Children.Add($cb)
    }
}

function Get-ZFeatureChange {
    $enable = @(); $disable = @()
    foreach ($cb in $script:ZTweaksPage.FindName('FeatureList').Children) {
        $was = $script:ZFeatureStates[$cb.Tag] -eq 'Enabled'
        if ($cb.IsChecked -and -not $was) { $enable += $cb.Tag }
        if (-not $cb.IsChecked -and $was) { $disable += $cb.Tag }
    }
    [pscustomobject]@{ Enable = $enable; Disable = $disable }
}

function Update-ZFeatureApply {
    $c = Get-ZFeatureChange
    $script:ZTweaksPage.FindName('ApplyFeaturesButton').IsEnabled = ($c.Enable.Count + $c.Disable.Count) -gt 0 -and -not $script:ZBusy
}

function Invoke-ZFeatureChange {
    if ($script:ZBusy) { return }
    $c = Get-ZFeatureChange
    if (($c.Enable.Count + $c.Disable.Count) -eq 0) { return }
    $names = { param($ids) ($ids | ForEach-Object { $id = $_; '- ' + (Get-ZString (Get-ZFeature | Where-Object id -EQ $id).title) }) -join "`n" }
    $msg = Get-ZString 'features.confirm'
    if ($c.Enable) { $msg += "`n`n" + (Get-ZString 'features.toEnable') + "`n" + (& $names $c.Enable) }
    if ($c.Disable) { $msg += "`n`n" + (Get-ZString 'features.toDisable') + "`n" + (& $names $c.Disable) }
    if ((Show-ZMessage $msg -Buttons YesNo -Icon Question) -ne 'Yes') { return }
    Set-ZBusy $true
    [void](Start-ZJob -Command 'Set-ZFeature' -Parameters @{ Enable = [string[]]$c.Enable; Disable = [string[]]$c.Disable } -OnComplete {
            Set-ZBusy $false
            $r = $args[0]
            $script:ZFeatureStates = $null   # rescan
            Show-ZPage 'features'
            if (-not $r) { [void](Show-ZMessage (Get-ZString 'result.crashed') -Icon Error); return }
            $failed = @($r.Failed)
            $msg = (Get-ZString 'result.summary') -f @($r.Ok).Count, $failed.Count
            if ($failed) { $msg += "`n" + (($failed | ForEach-Object { '- ' + $_.Title + ' : ' + $_.Error }) -join "`n") }
            Request-ZRestart -Message $msg -Reboot ([int]$r.Reboot)
        })
}

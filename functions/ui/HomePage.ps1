$script:ZDashboard = $null
$script:ZUpdate = $null
$script:ZUpdateChecked = $false

function Initialize-ZhomePage {
    # Called by Show-ZPage 'home' (name built as Initialize-Z<id>Page).
    param([Parameter(Mandatory)]$Page)
    $script:ZTweaksPage = $Page
    $Page.FindName('OneClickButton').Add_Click({ Invoke-ZRecommended })
    $Page.FindName('AppsShortcut').Add_Click({ Select-ZNav 'apps' })
    $Page.FindName('CleanShortcut').Add_Click({ Select-ZNav 'tools' })
    $Page.FindName('ProfilesShortcut').Add_Click({ Select-ZNav 'profiles' })
    if ($script:ZDashboard) { Show-ZDashboard $Page }
    elseif (-not $script:ZBusy) {
        Set-ZBusy $true
        [void](Start-ZJob -Command 'Get-ZDashboard' -Context @{ Quiet = $true } -OnComplete {
                Set-ZBusy $false
                $script:ZDashboard = $args[0]
                if ($script:ZCurrentPage -eq 'home') { Show-ZDashboard $script:ZTweaksPage }
                Start-ZUpdateCheck
            })
    }
}

function Select-ZNav {
    param([Parameter(Mandatory)][string]$Id)
    ($script:ZControls.NavPanel.Children | Where-Object Tag -EQ $Id).IsChecked = $true
}

function Show-ZDashboard {
    param([Parameter(Mandatory)]$Page)
    $d = $script:ZDashboard
    if (-not $d) { return }
    $Page.FindName('DashLoading').Visibility = 'Collapsed'
    $grid = $Page.FindName('DashGrid')
    $yes = Get-ZString 'common.yes'; $no = Get-ZString 'common.no'
    $rows = [ordered]@{
        'home.d.windows'     = $d.Windows
        'home.d.cpu'         = $d.Cpu
        'home.d.gpu'         = $d.Gpu
        'home.d.ram'         = $d.Ram
        'home.d.disks'       = $d.Disks
        'home.d.free'        = $d.SystemFree
        'home.d.tpm'         = $(if ($d.Tpm) { "$yes ($($d.Tpm))" } else { $no })
        'home.d.secureBoot'  = $(if ($null -eq $d.SecureBoot) { '-' } elseif ($d.SecureBoot) { $yes } else { $no })
        'home.d.uptime'      = $d.Uptime.ToString('d\.hh\:mm')
        'home.d.activation'  = Get-ZString $(if ($d.Activated) { 'license.status.activated' } else { 'license.status.unlicensed' })
        'home.d.plan'        = $d.PowerPlan
        'home.d.dns'         = $d.Dns
        'home.d.startup'     = $d.Startup
        'home.d.recoverable' = Format-ZSize $d.Recoverable
        'home.admin'         = $(if (Test-ZAdmin) { $yes } else { $no })
    }
    $i = 0
    foreach ($r in $rows.GetEnumerator()) {
        $grid.RowDefinitions.Add([Windows.Controls.RowDefinition]::new())
        $label = [Windows.Controls.TextBlock]::new(); $label.Text = Get-ZString $r.Key; $label.Margin = '0,3'
        $label.SetResourceReference([Windows.Controls.TextBlock]::ForegroundProperty, 'TextMuted')
        $value = [Windows.Controls.TextBlock]::new(); $value.Text = [string]$r.Value; $value.Margin = '0,3'; $value.TextWrapping = 'Wrap'
        $value.FlowDirection = 'LeftToRight'; $value.HorizontalAlignment = 'Left'
        [Windows.Controls.Grid]::SetRow($label, $i); [Windows.Controls.Grid]::SetRow($value, $i); [Windows.Controls.Grid]::SetColumn($value, 1)
        [void]$grid.Children.Add($label); [void]$grid.Children.Add($value)
        $i++
    }
}

function Start-ZUpdateCheck {
    # Once per run, after the dashboard (one background job at a time), if enabled and a repo is configured.
    if ($script:ZUpdateChecked -or $script:ZBusy -or -not (Get-ZSetting 'checkUpdates' $true)) { return }
    $script:ZUpdateChecked = $true
    if (-not $script:ZAppConfig.repo) { return }
    [void](Start-ZJob -Command 'Test-ZUpdate' -Parameters @{ Repo = $script:ZAppConfig.repo; Current = $script:ZVersion } -Context @{ Quiet = $true } -OnComplete {
            $script:ZUpdate = $args[0]
            if ($script:ZUpdate) { $script:ZControls.StatusText.Text = (Get-ZString 'settings.updateAvailable') -f $script:ZUpdate.Version }
        })
}

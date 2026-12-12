# Log page: live log, every backed-up session (undo any of them), restore points.

function Initialize-ZlogPage {
    # Called by Show-ZPage 'log'.
    param([Parameter(Mandatory)]$Page)
    $script:ZTweaksPage = $Page
    $box = $Page.FindName('LogBox')
    $box.Text = $script:ZLogLines -join "`r`n"
    $box.ScrollToEnd()
    $Page.FindName('RefreshButton').Add_Click({ Show-ZPage 'log' })
    $Page.FindName('OpenLogsButton').Add_Click({ Start-Process explorer.exe (Join-Path (Get-ZDataDir) 'logs') })
    $Page.FindName('OpenRestoreButton').Add_Click({ Start-Process rstrui.exe })
    $Page.FindName('CreateRpButton').Add_Click({
            if ($script:ZBusy) { return }
            Set-ZBusy $true
            [void](Start-ZJob -Command 'New-ZRestorePoint' -Parameters @{ Description = 'Zenith Optimization (manual)'; Force = $true } -OnComplete {
                    Set-ZBusy $false
                    [void](Show-ZMessage (Get-ZString $(if ($args[0] -eq $true) { 'log.rpCreated' } else { 'log.rpFailed' })))
                    Show-ZPage 'log'
                })
        })

    $sessions = $Page.FindName('SessionList')
    $files = @(Get-ChildItem -LiteralPath (Join-Path (Get-ZDataDir) 'backup') -Filter *.json -ErrorAction SilentlyContinue | Sort-Object Name -Descending)
    if (-not $files) { [void]$sessions.Children.Add((New-ZMutedText (Get-ZString 'revert.none'))) }
    foreach ($f in $files) {
        $count = try { @(Get-Content -LiteralPath $f.FullName -Raw | ConvertFrom-Json | ForEach-Object { $_ }).Count } catch { 0 }
        $when = try { [datetime]::ParseExact($f.BaseName, 'yyyyMMdd-HHmmss', $null).ToString('g', [Globalization.CultureInfo]::CurrentUICulture) } catch { $f.BaseName }
        $row = [Windows.Controls.DockPanel]::new()
        $row.Margin = '0,0,0,6'
        $btn = New-ZActionButton (Get-ZString 'log.undoSession') $f.FullName { param($s) Invoke-ZRevertSession -File $s.Tag }
        [Windows.Controls.DockPanel]::SetDock($btn, 'Right')
        [void]$row.Children.Add($btn)
        $label = [Windows.Controls.TextBlock]::new()
        $label.Text = (Get-ZString 'log.sessionLine') -f $when, $count
        $label.VerticalAlignment = 'Center'
        [void]$row.Children.Add($label)
        [void]$sessions.Children.Add($row)
    }

    $rpList = $Page.FindName('RpList')
    $points = @(Get-ZRestorePoint)
    if (-not $points) { [void]$rpList.Children.Add((New-ZMutedText (Get-ZString 'log.noRp'))) }
    foreach ($rp in $points | Select-Object -First 10) {
        [void]$rpList.Children.Add((New-ZMutedText ('{0}  -  {1}' -f $rp.Date.ToString('g', [Globalization.CultureInfo]::CurrentUICulture), $rp.Description)))
    }
}

function New-ZMutedText {
    param([string]$Text)
    $t = [Windows.Controls.TextBlock]::new()
    $t.Text = $Text
    $t.Margin = '0,0,0,4'
    $t.SetResourceReference([Windows.Controls.TextBlock]::ForegroundProperty, 'TextMuted')
    $t
}

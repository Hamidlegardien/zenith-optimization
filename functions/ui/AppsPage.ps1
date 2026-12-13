# Applications page: catalogue by category, install state, queue status, update / uninstall / export / import.

$script:ZAppsPage = $null
$script:ZAppRows = @{}   # app id -> status TextBlock, for live queue updates
$script:ZAppCategories = 'browsers', 'utilities', 'security', 'communication', 'dev', 'gaming', 'multimedia', 'office', 'runtimes', 'network'

function New-ZTile {
    # Checkbox tile used by the Applications and Debloat pages. Returns the tile; status TextBlock is its Tag.
    param([Parameter(Mandatory)][string]$Id, [Parameter(Mandatory)][string]$Name, [string]$ToolTip, [string]$IconPath)
    $border = [Windows.Controls.Border]::new()
    $border.Width = 236
    $border.Margin = '0,0,8,8'
    $border.Padding = '10,8'
    $border.CornerRadius = 6
    $border.BorderThickness = 1
    $border.SetResourceReference([Windows.Controls.Border]::BackgroundProperty, 'Surface')
    $border.SetResourceReference([Windows.Controls.Border]::BorderBrushProperty, 'Border')
    $panel = [Windows.Controls.StackPanel]::new()
    $check = [Windows.Controls.CheckBox]::new()
    $check.Content = $Name
    if (-not $script:ZIconCache) { $script:ZIconCache = @{} }
    if ($IconPath -and ($script:ZIconCache.ContainsKey($IconPath) -or (Test-Path -LiteralPath $IconPath))) {
        try {
            $bmp = $script:ZIconCache[$IconPath]
            if (-not $bmp) {
                # Decoded once per session, then shared by every tile (frozen = usable everywhere, cheap to draw).
                $bmp = [Windows.Media.Imaging.BitmapImage]::new()
                $bmp.BeginInit(); $bmp.CacheOption = 'OnLoad'; $bmp.DecodePixelWidth = 32; $bmp.UriSource = [uri]$IconPath; $bmp.EndInit()
                $bmp.Freeze()
                $script:ZIconCache[$IconPath] = $bmp
            }
            $img = [Windows.Controls.Image]::new(); $img.Source = $bmp; $img.Width = 18; $img.Height = 18; $img.Margin = '0,0,8,0'
            $label = [Windows.Controls.TextBlock]::new(); $label.Text = $Name; $label.VerticalAlignment = 'Center'
            $row = [Windows.Controls.StackPanel]::new(); $row.Orientation = 'Horizontal'
            [void]$row.Children.Add($img); [void]$row.Children.Add($label)
            $check.Content = $row
        }
        catch { Write-Verbose "Unreadable icon $IconPath" }   # keep the plain name
    }
    $check.Tag = $Id
    $check.SetResourceReference([Windows.Controls.Control]::ForegroundProperty, 'Text')
    # Ticked tiles are framed in the accent colour (tile = check.Parent.Parent).
    $check.Add_Checked({ param($s) Set-ZSelected $s.Tag $true; $s.Parent.Parent.SetResourceReference([Windows.Controls.Border]::BorderBrushProperty, 'Accent') })
    $check.Add_Unchecked({ param($s) Set-ZSelected $s.Tag $false; $s.Parent.Parent.SetResourceReference([Windows.Controls.Border]::BorderBrushProperty, 'Border') })
    if ($ToolTip) { $border.ToolTip = $ToolTip }
    $status = [Windows.Controls.TextBlock]::new()
    $status.FontSize = 11
    $status.Margin = '20,2,0,0'
    [void]$panel.Children.Add($check)
    [void]$panel.Children.Add($status)
    $border.Child = $panel
    $check.IsChecked = $script:ZSelection.Contains($Id)   # after the tile exists: the Checked handler frames it
    $border.Tag = $status
    $border
}

function Set-ZTileStatus {
    param([Parameter(Mandatory)]$TextBlock, [string]$Key, [string]$Brush = 'TextMuted')
    $TextBlock.Text = if ($Key) { Get-ZString $Key } else { '' }
    $TextBlock.SetResourceReference([Windows.Controls.TextBlock]::ForegroundProperty, $Brush)
}

function Set-ZAppRowStatus {
    param([Parameter(Mandatory)]$App, [Parameter(Mandatory)]$TextBlock)
    $queue = $script:ZAppStatus[$App.id]
    $brushes = @{ queued = 'TextMuted'; running = 'Warn'; ok = 'Good'; error = 'Bad' }
    if ($queue) { Set-ZTileStatus $TextBlock "apps.status.$queue" $brushes[$queue] }
    elseif (Test-ZAppInstalled $App) { Set-ZTileStatus $TextBlock 'apps.status.installed' 'Good' }
    elseif (-not $App.winget) { Set-ZTileStatus $TextBlock 'apps.status.chocoOnly' }
    else { Set-ZTileStatus $TextBlock $null }
}

function Update-ZAppStatus {
    # Job tick: copy queue states and refresh the visible rows.
    param($Sync)
    if (-not $Sync -or -not $Sync.Items -or $Sync.Items.Count -eq 0) { return }
    foreach ($k in @($Sync.Items.Keys)) { $script:ZAppStatus[$k] = $Sync.Items[$k] }
    foreach ($a in Get-ZApp) { if ($script:ZAppRows[$a.id]) { Set-ZAppRowStatus $a $script:ZAppRows[$a.id] } }
}

function Update-ZAppList {
    if (-not $script:ZAppsPage) { return }
    $list = $script:ZAppsPage.FindName('AppList')
    $list.Children.Clear()
    $script:ZAppRows = @{}
    $query = $script:ZControls.SearchBox.Text.Trim()
    $byCat = @{}
    foreach ($a in Get-ZApp) {
        if ($query -and -not (Test-ZTextMatch @($a.name) $query)) { continue }
        if (-not $byCat[$a.category]) { $byCat[$a.category] = [Collections.Generic.List[object]]::new() }
        $byCat[$a.category].Add($a)
    }
    $checks = @{}
    foreach ($cat in $script:ZAppCategories) {
        $apps = $byCat[$cat]
        if (-not $apps) { continue }
        [void]$list.Children.Add((New-ZHeader (Get-ZString "apps.cat.$cat")))
        $wrap = [Windows.Controls.WrapPanel]::new()
        foreach ($a in $apps) {
            $tile = New-ZTile $a.id $a.name -IconPath (Get-ZAppIconPath $a)
            $script:ZAppRows[$a.id] = $tile.Tag
            $checks[$a.id] = $tile.Child.Children[0]
            Set-ZAppRowStatus $a $tile.Tag
            [void]$wrap.Children.Add($tile)
        }
        [void]$list.Children.Add($wrap)
    }
    # Kept so that coming back to this page reuses the tiles instead of rebuilding ~250 of them.
    $script:ZAppsCache = @{ Page = $script:ZAppsPage; Lang = $script:ZLang; Query = $query; Installed = @($script:ZInstalledIds).Count
        Rows = $script:ZAppRows; Checks = $checks
    }
}

function Restore-ZAppsPage {
    # The Applications page built earlier, with ticks and statuses brought up to date; $null if it must be rebuilt.
    $c = $script:ZAppsCache
    if (-not $c -or $c.Lang -ne $script:ZLang -or $c.Query -ne $script:ZControls.SearchBox.Text.Trim() -or
        $c.Installed -ne @($script:ZInstalledIds).Count) { return $null }
    $script:ZAppsPage = $c.Page
    $script:ZAppRows = $c.Rows
    foreach ($a in Get-ZApp) {
        $check = $c.Checks[$a.id]
        if (-not $check) { continue }
        $want = $script:ZSelection.Contains($a.id)
        if ($check.IsChecked -ne $want) { $check.IsChecked = $want }
        Set-ZAppRowStatus $a $c.Rows[$a.id]
    }
    $c.Page
}

function Start-ZAppScan {
    if ($script:ZBusy) { return }
    Set-ZBusy $true
    $script:ZAppsPage.FindName('ScanText').Visibility = 'Visible'
    [void](Start-ZJob -Command 'Get-ZInstalledPackageId' -Context @{ Quiet = $true } -OnComplete {
            Set-ZBusy $false
            $script:ZInstalledIds = @($args[0]) + '#scanned'   # marker: an empty PC still counts as scanned
            if ($script:ZCurrentPage -eq 'apps') { Show-ZPage 'apps' }
            # Then the missing icons, once (the job slot is free again here).
            if (-not $script:ZIconsFetched) {
                $script:ZIconsFetched = $true
                Set-ZBusy $true
                [void](Start-ZJob -Command 'Save-ZAppIcon' -Context @{ Quiet = $true } -OnComplete {
                        Set-ZBusy $false
                        if ([int]$args[0] -gt 0) { $script:ZAppsCache = $null }   # new icons: rebuild the tiles
                        if ([int]$args[0] -gt 0 -and $script:ZCurrentPage -eq 'apps') { Show-ZPage 'apps' }
                    })
            }
        })
}

function Initialize-ZappsPage {
    # Called by Show-ZPage 'apps'.
    param([Parameter(Mandatory)]$Page)
    $script:ZAppsPage = $Page
    $Page.FindName('UpgradeButton').Add_Click({ Invoke-ZAppAction 'upgrade' })
    $Page.FindName('UninstallButton').Add_Click({ Invoke-ZAppAction 'uninstall' })
    $Page.FindName('UpgradeAllButton').Add_Click({ Invoke-ZUpgradeAllAction })
    $Page.FindName('ExportButton').Add_Click({ Export-ZAppSelection })
    $Page.FindName('ImportButton').Add_Click({ Import-ZAppSelection })
    Update-ZAppList
    if ($null -eq $script:ZInstalledIds) { Start-ZAppScan }
}

function Get-ZSelectedApp { @(Get-ZApp | Where-Object { $script:ZSelection.Contains($_.id) }) }

function Invoke-ZAppAction {
    param([Parameter(Mandatory)][ValidateSet('upgrade', 'uninstall')][string]$Action)
    if ($script:ZBusy) { return }
    $apps = Get-ZSelectedApp
    if (-not $apps) { [void](Show-ZMessage (Get-ZString 'apps.noneSelected')); return }
    $msg = (Get-ZString "apps.confirm.$Action") -f $apps.Count
    if ((Show-ZMessage $msg -Buttons YesNo -Icon Question) -ne 'Yes') { return }
    Set-ZBusy $true
    [void](Start-ZJob -Command 'Invoke-ZAppBatch' -Parameters @{ Ids = [string[]]$apps.id; Action = $Action } -Context @{ Action = $Action } `
            -OnTick { Update-ZAppStatus $args[0] } -OnComplete {
            $Result = $args[0]
            $Context = $args[2]
            Set-ZBusy $false
            if (-not $Result) { [void](Show-ZMessage (Get-ZString 'result.crashed') -Icon Error); return }
            if ($Context.Action -eq 'uninstall') {
                $gone = @(Get-ZApp | Where-Object { @($Result.Ok) -contains $_.id } | ForEach-Object winget)
                $script:ZInstalledIds = @($script:ZInstalledIds | Where-Object { $gone -notcontains $_ })
            }
            foreach ($id in @($Result.Ok)) { [void]$script:ZSelection.Remove($id) }
            Update-ZSelectionCount
            Show-ZPage $script:ZCurrentPage
            $failed = @($Result.Failed)
            $msg = (Get-ZString 'result.summary') -f @($Result.Ok).Count, $failed.Count
            if ($failed) { $msg += "`n" + (($failed | ForEach-Object { '- ' + $_.Title + $(if ($_.Error) { ' : ' + $_.Error }) }) -join "`n") }
            [void](Show-ZMessage $msg)
        })
}

function Invoke-ZUpgradeAllAction {
    if ($script:ZBusy) { return }
    if ((Show-ZMessage (Get-ZString 'apps.confirm.upgradeAll') -Buttons YesNo -Icon Question) -ne 'Yes') { return }
    Set-ZBusy $true
    [void](Start-ZJob -Command 'Invoke-ZUpgradeAll' -OnComplete {
            Set-ZBusy $false
            [void](Show-ZMessage (Get-ZString $(if ($args[0]) { 'apps.upgradeAllDone' } else { 'apps.upgradeAllFailed' })))
        })
}

function Export-ZAppSelection {
    $ids = @(Get-ZSelectedApp | ForEach-Object id)
    if (-not $ids) { [void](Show-ZMessage (Get-ZString 'apps.noneSelected')); return }
    $dlg = [Microsoft.Win32.SaveFileDialog]::new()
    $dlg.Filter = 'JSON (*.json)|*.json'
    $dlg.FileName = 'zenith-apps.json'
    if (-not $dlg.ShowDialog($script:ZWindow)) { return }
    [ordered]@{ version = 1; apps = $ids } | ConvertTo-Json | Set-Content -LiteralPath $dlg.FileName -Encoding UTF8
    Write-ZLog "Exported $($ids.Count) app(s) to $($dlg.FileName)"
    [void](Show-ZMessage ((Get-ZString 'apps.exported') -f $ids.Count))
}

function Import-ZAppSelection {
    $dlg = [Microsoft.Win32.OpenFileDialog]::new()
    $dlg.Filter = 'JSON (*.json)|*.json'
    if (-not $dlg.ShowDialog($script:ZWindow)) { return }
    try { $ids = ConvertFrom-ZAppSelection ([IO.File]::ReadAllText($dlg.FileName, [Text.Encoding]::UTF8)) }
    catch {
        Write-ZLog "Import failed for $($dlg.FileName): $_" -Level WARN
        [void](Show-ZMessage (Get-ZString 'apps.importError') -Icon Error)
        return
    }
    foreach ($id in $ids) { [void]$script:ZSelection.Add($id) }
    Update-ZSelectionCount
    Update-ZAppList
    [void](Show-ZMessage ((Get-ZString 'apps.imported') -f $ids.Count))
}

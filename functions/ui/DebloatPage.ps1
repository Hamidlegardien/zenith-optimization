# Debloat page: preinstalled apps to remove (irreversible) + Windows components (reversible tweak cards).

$script:ZDebloatPage = $null
$script:ZAppxCategories = 'ads', 'microsoft', 'optional'

function Update-ZAppxList {
    if (-not $script:ZDebloatPage) { return }
    $list = $script:ZDebloatPage.FindName('AppxList')
    $list.Children.Clear()
    $query = $script:ZControls.SearchBox.Text.Trim()
    $scanned = $null -ne $script:ZInstalledAppx
    foreach ($cat in $script:ZAppxCategories) {
        $items = @(Get-ZAppx | Where-Object { $_.category -eq $cat -and (Test-ZTextMatch @($_.name) $query) })
        if (-not $items) { continue }
        [void]$list.Children.Add((New-ZHeader (Get-ZString "debloat.cat.$cat")))
        $wrap = [Windows.Controls.WrapPanel]::new()
        foreach ($a in $items) {
            $tip = if ($a.warning) { Get-ZString $a.warning }
            $tile = New-ZTile $a.id $a.name $tip
            if ($a.warning) { Set-ZTileStatus $tile.Tag $a.warning 'Warn' }
            elseif ($scanned -and -not (Test-ZAppxInstalled $a)) {
                $tile.Child.Children[0].IsEnabled = $false
                $tile.Opacity = 0.55
                Set-ZTileStatus $tile.Tag 'debloat.notInstalled'
            }
            elseif ($scanned) { Set-ZTileStatus $tile.Tag 'apps.status.installed' 'Good' }
            [void]$wrap.Children.Add($tile)
        }
        [void]$list.Children.Add($wrap)
    }
}

function Initialize-ZdebloatPage {
    # Called by Show-ZPage 'debloat'.
    param([Parameter(Mandatory)]$Page)
    $script:ZDebloatPage = $Page
    $prevent = $Page.FindName('PreventReinstall')
    $prevent.IsChecked = $script:ZPreventReinstall
    $prevent.Add_Checked({ $script:ZPreventReinstall = $true })
    $prevent.Add_Unchecked({ $script:ZPreventReinstall = $false })
    $Page.FindName('SelectRecommendedButton').Add_Click({
            foreach ($a in Get-ZAppx | Where-Object { $_.recommended -and ($null -eq $script:ZInstalledAppx -or (Test-ZAppxInstalled $_)) }) {
                [void]$script:ZSelection.Add($a.id)
            }
            Update-ZSelectionCount
            Update-ZAppxList
        })
    Update-ZAppxList
    Initialize-ZTweakArea $Page 'debloat'

    if ($null -eq $script:ZInstalledAppx -and -not $script:ZBusy) {
        Set-ZBusy $true
        $Page.FindName('ScanText').Visibility = 'Visible'
        [void](Start-ZJob -Command 'Get-ZInstalledAppxName' -Context @{ Quiet = $true } -OnComplete {
                Set-ZBusy $false
                $script:ZInstalledAppx = @($args[0]) + '#scanned'
                if ($script:ZCurrentPage -eq 'debloat') { Show-ZPage 'debloat' }
            })
    }
}

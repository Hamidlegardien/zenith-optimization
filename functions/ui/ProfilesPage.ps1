# Profiles page: apply / load / export built-in and user presets, create one from the selection, import.

function Initialize-ZprofilesPage {
    # Called by Show-ZPage 'profiles'.
    param([Parameter(Mandatory)]$Page)
    $script:ZTweaksPage = $Page
    $Page.FindName('CreateButton').Add_Click({ New-ZPresetFromSelectionUi })
    $Page.FindName('ImportButton').Add_Click({ Import-ZPresetUi })
    $list = $Page.FindName('PresetList')
    foreach ($p in Get-ZPreset) { [void]$list.Children.Add((New-ZPresetCard $p)) }
}

function Get-ZPresetSummary {
    param([Parameter(Mandatory)]$Preset)
    $dns = if ($Preset.Dns) { (Get-ZDnsProvider | Where-Object id -EQ $Preset.Dns).name } else { '-' }
    (Get-ZString 'profiles.counts') -f @($Preset.Tweaks).Count, @($Preset.Appx).Count, @($Preset.Apps).Count, $dns
}

function New-ZPresetCard {
    param([Parameter(Mandatory)]$Preset)
    $card = [Windows.Controls.Border]::new()
    $card.CornerRadius = 8; $card.Padding = '16,12'; $card.Margin = '0,0,0,8'; $card.BorderThickness = 1
    $card.SetResourceReference([Windows.Controls.Border]::BackgroundProperty, 'Surface')
    $card.SetResourceReference([Windows.Controls.Border]::BorderBrushProperty, 'Border')
    $sp = [Windows.Controls.StackPanel]::new()
    $t = [Windows.Controls.TextBlock]::new(); $t.Text = Get-ZPresetTitle $Preset; $t.FontWeight = 'SemiBold'; $t.FontSize = 15
    $d = [Windows.Controls.TextBlock]::new(); $d.Text = Get-ZPresetDescription $Preset; $d.TextWrapping = 'Wrap'; $d.Margin = '0,2,0,0'
    $d.SetResourceReference([Windows.Controls.TextBlock]::ForegroundProperty, 'TextMuted')
    $c = [Windows.Controls.TextBlock]::new(); $c.Text = Get-ZPresetSummary $Preset; $c.FontSize = 12; $c.Margin = '0,4,0,8'
    $c.SetResourceReference([Windows.Controls.TextBlock]::ForegroundProperty, 'TextMuted')
    $buttons = [Windows.Controls.WrapPanel]::new()
    [void]$buttons.Children.Add((New-ZActionButton (Get-ZString 'profiles.apply') $Preset { param($s) Invoke-ZPresetUi $s.Tag }))
    [void]$buttons.Children.Add((New-ZActionButton (Get-ZString 'profiles.load') $Preset { param($s) Add-ZPresetToSelection $s.Tag }))
    [void]$buttons.Children.Add((New-ZActionButton (Get-ZString 'profiles.export') $Preset { param($s) Export-ZPresetUi $s.Tag }))
    if (-not $Preset.BuiltIn) {
        [void]$buttons.Children.Add((New-ZActionButton (Get-ZString 'profiles.delete') $Preset {
                    param($s)
                    if ((Show-ZMessage ((Get-ZString 'profiles.confirmDelete') -f $s.Tag.Name) -Buttons YesNo -Icon Question) -eq 'Yes') {
                        Remove-ZUserPreset $s.Tag
                        Show-ZPage 'profiles'
                    }
                }))
    }
    foreach ($x in $t, $d, $c, $buttons) { [void]$sp.Children.Add($x) }
    $card.Child = $sp
    $card
}

function Add-ZPresetToSelection {
    # Review before applying: everything except the DNS goes into the shared selection.
    param([Parameter(Mandatory)]$Preset)
    foreach ($id in Get-ZPresetIds $Preset) { [void]$script:ZSelection.Add($id) }
    Update-ZSelectionCount
    $msg = (Get-ZString 'profiles.loaded') -f (Get-ZPresetTitle $Preset)
    if ($Preset.Dns) { $msg += "`n" + (Get-ZString 'profiles.loadedDns') }
    $script:ZControls.StatusText.Text = $msg.Split("`n")[0]
    if ($script:ZWindow.IsLoaded) { [void](Show-ZMessage $msg) }
}

function Invoke-ZPresetUi {
    param([Parameter(Mandatory)]$Preset, [switch]$SkipRestorePoint, [switch]$NoConfirm)
    if ($script:ZBusy) { return }
    if (-not $NoConfirm) {
        $msg = (Get-ZString 'profiles.confirmApply') -f (Get-ZPresetTitle $Preset), (Get-ZPresetSummary $Preset)
        if ((Show-ZMessage $msg -Buttons YesNo -Icon Question) -ne 'Yes') { return }
    }
    if (-not $script:ZSession) { Start-ZSession | Out-Null }
    Set-ZBusy $true
    [void](Start-ZJob -Command 'Invoke-ZPresetBatch' -Parameters @{ Ids = [string[]](Get-ZPresetIds $Preset); Dns = [string]$Preset.Dns; SkipRestorePoint = [bool]$SkipRestorePoint } `
            -Context @{ Preset = $Preset } -OnTick { Update-ZAppStatus $args[0] } -OnComplete {
            $r = $args[0]; $ctx = $args[2]
            Set-ZBusy $false
            if (-not $r) { [void](Show-ZMessage (Get-ZString 'result.crashed') -Icon Error); return }
            if ($r.RestorePointFailed) {
                if ((Show-ZMessage (Get-ZString 'confirm.noRestorePoint') -Buttons YesNo -Icon Warning) -eq 'Yes') { Invoke-ZPresetUi $ctx.Preset -SkipRestorePoint -NoConfirm }
                return
            }
            $script:ZRestorePointDone = $r.RestorePointDone
            $script:ZInstalledAppx = $null
            Update-ZTweakState
            $failed = @($r.Failed)
            $msg = (Get-ZString 'result.summary') -f @($r.Ok).Count, $failed.Count
            if ($failed) { $msg += "`n" + (($failed | ForEach-Object { '- ' + $_.Title + $(if ($_.Error) { ' : ' + $_.Error }) }) -join "`n") }
            Request-ZRestart -Message $msg -Reboot ([int]$r.Reboot) -Explorer ([int]$r.Explorer)
        })
}

function New-ZPresetFromSelectionUi {
    if ($script:ZSelection.Count -eq 0) { [void](Show-ZMessage (Get-ZString 'profiles.emptySelection')); return }
    Add-Type -AssemblyName Microsoft.VisualBasic
    $name = [Microsoft.VisualBasic.Interaction]::InputBox((Get-ZString 'profiles.namePrompt'), (Get-ZString 'app.title')).Trim()
    if (-not $name) { return }
    $p = New-ZPresetFromId -Name $name -Ids @($script:ZSelection)
    $null = Save-ZUserPreset $p
    Show-ZPage 'profiles'
}

function Import-ZPresetUi {
    $dlg = [Microsoft.Win32.OpenFileDialog]::new()
    $dlg.Filter = 'JSON (*.json)|*.json'
    if (-not $dlg.ShowDialog($script:ZWindow)) { return }
    try { $p = ConvertTo-ZPreset ([IO.File]::ReadAllText($dlg.FileName, [Text.Encoding]::UTF8)) -User }
    catch { [void](Show-ZMessage (Get-ZString 'profiles.invalid') -Icon Warning); return }
    $null = Save-ZUserPreset $p
    Show-ZPage 'profiles'
    [void](Show-ZMessage ((Get-ZString 'profiles.imported') -f $p.Name, (Get-ZPresetSummary $p)))
}

function Export-ZPresetUi {
    param([Parameter(Mandatory)]$Preset)
    $dlg = [Microsoft.Win32.SaveFileDialog]::new()
    $dlg.Filter = 'JSON (*.json)|*.json'
    $dlg.FileName = "zenith-$($Preset.Id).json"
    if (-not $dlg.ShowDialog($script:ZWindow)) { return }
    [IO.File]::WriteAllText($dlg.FileName, (ConvertTo-ZPresetJson $Preset), [Text.UTF8Encoding]::new($false))
    Write-ZLog "Preset $($Preset.Id) exported to $($dlg.FileName)"
}

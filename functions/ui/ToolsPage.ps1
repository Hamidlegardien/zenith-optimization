# Tools page: cleanup, repair, drivers, classic tools, reports, Windows licence (read-only + user's own key).

$script:ZCleanSizes = @{}
$script:ZLicense = $null
$script:ZCleanDefaults = 'temp', 'wu', 'do', 'recycle', 'thumbs'

function Format-ZSize {
    param($Bytes)
    if ($null -eq $Bytes) { return '' }
    $b = [double]$Bytes
    if ($b -ge 1GB) { '{0:N1} GB' -f ($b / 1GB) } elseif ($b -ge 1MB) { '{0:N0} MB' -f ($b / 1MB) } else { '{0:N0} KB' -f ($b / 1KB) }
}

function New-ZActionButton {
    param([Parameter(Mandatory)][string]$Text, $Tag, [Parameter(Mandatory)][scriptblock]$OnClick)
    $b = [Windows.Controls.Button]::new()
    $b.SetResourceReference([Windows.Controls.Control]::StyleProperty, 'Btn')
    $b.Content = $Text
    $b.Tag = $Tag
    $b.Margin = '0,0,8,8'
    $b.Add_Click($OnClick)
    $b
}

$script:ZDriverReport = $null

function Update-ZDriverPanel {
    # Fills the driver box from $script:ZDriverReport (null = not scanned yet).
    $page = $script:ZTweaksPage
    $r = $script:ZDriverReport
    $list = $page.FindName('DriverUpdateList')
    $list.Children.Clear()
    $page.FindName('DriverInstallButton').Visibility = 'Collapsed'
    if (-not $r) { $page.FindName('HardwareText').Text = ''; return }
    $page.FindName('HardwareText').Text = ($r.Hardware | ForEach-Object {
            "$($_.Kind): $($_.Name)" + $(if ($_.Driver) { "  -  $($_.Driver) ($($_.Date))" })
        }) -join "`n"
    if (@($r.Updates).Count -eq 0) {
        $t = [Windows.Controls.TextBlock]::new(); $t.Text = Get-ZString 'drivers.upToDate'
        $t.SetResourceReference([Windows.Controls.TextBlock]::ForegroundProperty, 'Good')
        [void]$list.Children.Add($t); return
    }
    foreach ($u in $r.Updates) {
        $cb = [Windows.Controls.CheckBox]::new()
        $cb.Tag = $u.Id; $cb.IsChecked = $true; $cb.Margin = '0,0,0,4'
        $cb.Content = "$($u.Title)  ($($u.Date), $($u.SizeMB) MB)"
        $cb.SetResourceReference([Windows.Controls.Control]::ForegroundProperty, 'Text')
        [void]$list.Children.Add($cb)
    }
    $page.FindName('DriverInstallButton').Visibility = 'Visible'
}

function Invoke-ZDriverScan {
    if ($script:ZBusy) { return }
    Set-ZBusy $true
    [void](Start-ZJob -Command 'Get-ZDriverReport' -OnComplete {
            Set-ZBusy $false
            if ($args[0]) { $script:ZDriverReport = $args[0] }
            if ($script:ZCurrentPage -eq 'tools') { Update-ZDriverPanel }
        })
}

function Invoke-ZDriverInstall {
    if ($script:ZBusy) { return }
    $ids = @($script:ZTweaksPage.FindName('DriverUpdateList').Children | Where-Object { $_ -is [Windows.Controls.CheckBox] -and $_.IsChecked } | ForEach-Object Tag)
    if (-not $ids) { return }
    if ((Show-ZMessage ((Get-ZString 'drivers.confirm') -f $ids.Count) -Buttons YesNo -Icon Question) -ne 'Yes') { return }
    Set-ZBusy $true
    [void](Start-ZJob -Command 'Install-ZDriverUpdate' -Parameters @{ Ids = $ids } -OnComplete {
            Set-ZBusy $false
            $r = $args[0]
            if (-not $r) { return }   # the job already reported the error
            $msg = if ($r.Ok) { Get-ZString 'drivers.done' } else { (Get-ZString 'drivers.failed') -f $r.Code }
            if ($r.Reboot) { $msg += "`n" + (Get-ZString 'drivers.reboot') }
            [void](Show-ZMessage $msg -Icon $(if ($r.Ok) { 'Information' } else { 'Warning' }))
            $script:ZDriverReport = $null
            Invoke-ZDriverScan
        })
}

function Initialize-ZtoolsPage {
    # Called by Show-ZPage 'tools'.
    param([Parameter(Mandatory)]$Page)
    $script:ZTweaksPage = $Page

    $clean = $Page.FindName('CleanList')
    foreach ($t in Get-ZCleanupTarget) {
        if ($t.Id -eq 'dismReset' -and $script:ZMode -ne 'advanced') { continue }
        $cb = [Windows.Controls.CheckBox]::new()
        $cb.Tag = $t.Id
        $cb.Margin = '0,0,0,4'
        $cb.IsChecked = $script:ZCleanDefaults -contains $t.Id
        $cb.SetResourceReference([Windows.Controls.Control]::ForegroundProperty, 'Text')
        $size = if ($script:ZCleanSizes.ContainsKey($t.Id)) { Format-ZSize $script:ZCleanSizes[$t.Id] }
        $cb.Content = (Get-ZString "tools.clean.$($t.Id)") + $(if ($size) { "  ($size)" })
        if ($t.Id -eq 'dismReset') { $cb.SetResourceReference([Windows.Controls.Control]::ForegroundProperty, 'Bad') }
        [void]$clean.Children.Add($cb)
    }
    $Page.FindName('MeasureButton').Add_Click({ Invoke-ZCleanMeasure })
    $Page.FindName('CleanButton').Add_Click({ Invoke-ZCleanAction })

    $repair = $Page.FindName('RepairList')
    foreach ($a in 'sfc', 'dism', 'chkdsk', 'iconcache', 'store', 'explorer') {
        [void]$repair.Children.Add((New-ZActionButton (Get-ZString "tools.repairBtn.$a") $a { param($s) Invoke-ZRepairAction $s.Tag }))
    }

    $Page.FindName('DriverScanButton').Add_Click({ Invoke-ZDriverScan })
    $Page.FindName('DriverInstallButton').Add_Click({ Invoke-ZDriverInstall })
    Update-ZDriverPanel

    $drivers = $Page.FindName('DriverList')
    foreach ($v in Get-ZGpuVendor) {
        [void]$drivers.Children.Add((New-ZActionButton (Get-ZString "tools.driver.$v") $v { param($s) Start-Process (Get-ZDriverUrl $s.Tag) }))
    }
    [void]$drivers.Children.Add((New-ZActionButton (Get-ZString 'tools.exportDrivers') $null { Invoke-ZDriverExport }))

    $shortcuts = $Page.FindName('ShortcutList')
    $tools = [ordered]@{ control = 'control.exe'; devmgmt = 'devmgmt.msc'; services = 'services.msc'; ncpa = 'ncpa.cpl'
        msconfig = 'msconfig.exe'; taskschd = 'taskschd.msc'; resmon = 'resmon.exe'
    }
    foreach ($s in $tools.GetEnumerator()) {
        [void]$shortcuts.Children.Add((New-ZActionButton (Get-ZString "tools.sc.$($s.Key)") $s.Value { param($x) Start-Process $x.Tag }))
    }

    $Page.FindName('SystemReportButton').Add_Click({
            try { Start-Process (New-ZSystemReport) } catch { [void](Show-ZMessage "$($_.Exception.Message)" -Icon Warning) }
        })
    $battery = $Page.FindName('BatteryReportButton')
    $battery.Visibility = if (Test-ZRequirement 'battery') { 'Visible' } else { 'Collapsed' }
    $battery.Add_Click({ try { Start-Process (New-ZBatteryReport) } catch { [void](Show-ZMessage "$($_.Exception.Message)" -Icon Warning) } })

    $Page.FindName('ActivationSettingsButton').Add_Click({ Start-Process 'ms-settings:activation' })
    $Page.FindName('EnterKeyButton').Add_Click({ Invoke-ZEnterKey })
    $Page.FindName('OemKeyButton').Add_Click({ Invoke-ZOemKey })
    Update-ZLicensePanel
    if (-not $script:ZLicense -and -not $script:ZBusy) {
        Set-ZBusy $true
        [void](Start-ZJob -Command 'Get-ZLicenseInfo' -Context @{ Quiet = $true } -OnComplete {
                Set-ZBusy $false
                $script:ZLicense = $args[0]
                if ($script:ZCurrentPage -eq 'tools') { Update-ZLicensePanel }
            })
    }
}

function Update-ZLicensePanel {
    $l = $script:ZLicense
    if (-not $l -or -not $script:ZTweaksPage) { return }
    $page = $script:ZTweaksPage
    $page.FindName('LicenseStatus').Text = Get-ZString (Get-ZLicenseStatusKey $l.Status)
    $page.FindName('LicenseStatus').SetResourceReference([Windows.Controls.TextBlock]::ForegroundProperty, $(if ($l.Status -eq 1) { 'Good' } else { 'Warn' }))
    $page.FindName('LicenseDetails').Text = (@("Windows $($l.Edition)", $l.Channel, $(if ($l.PartialKey) { "XXXXX-XXXXX-XXXXX-XXXXX-$($l.PartialKey)" })) | Where-Object { $_ }) -join '  |  '
    $oem = $page.FindName('OemKeyButton')
    $oem.Visibility = if ($l.HasOemKey) { 'Visible' } else { 'Collapsed' }
    $oem.ToolTip = $l.OemKeyMask
}

function Invoke-ZCleanMeasure {
    if ($script:ZBusy) { return }
    Set-ZBusy $true
    [void](Start-ZJob -Command 'Measure-ZCleanup' -Context @{ Quiet = $true } -OnComplete {
            Set-ZBusy $false
            foreach ($r in @($args[0])) { if ($r) { $script:ZCleanSizes[$r.Id] = $r.Bytes } }
            Show-ZPage 'tools'
        })
}

function Invoke-ZCleanAction {
    if ($script:ZBusy) { return }
    $ids = @($script:ZTweaksPage.FindName('CleanList').Children | Where-Object IsChecked | ForEach-Object Tag)
    if (-not $ids) { return }
    $msg = (Get-ZString 'tools.confirmClean') + "`n" + (($ids | ForEach-Object { '- ' + (Get-ZString "tools.clean.$_") }) -join "`n")
    if ($ids -contains 'dismReset') { $msg += "`n`n" + (Get-ZString 'tools.dismResetWarn') }
    if ((Show-ZMessage $msg -Buttons YesNo -Icon $(if ($ids -contains 'dismReset') { 'Warning' } else { 'Question' })) -ne 'Yes') { return }
    Set-ZBusy $true
    [void](Start-ZJob -Command 'Invoke-ZCleanup' -Parameters @{ Ids = [string[]]$ids } -OnComplete {
            Set-ZBusy $false
            $script:ZCleanSizes = @{}
            Show-ZPage 'tools'
            [void](Show-ZMessage ((Get-ZString 'tools.cleaned') -f (Format-ZSize ([long]$args[0]))))
        })
}

function Invoke-ZRepairAction {
    param([Parameter(Mandatory)][string]$Action)
    if ($script:ZBusy) { return }
    if ((Show-ZMessage ((Get-ZString 'tools.confirmRepair') -f (Get-ZString "tools.repairBtn.$Action")) -Buttons YesNo -Icon Question) -ne 'Yes') { return }
    Set-ZBusy $true
    [void](Start-ZJob -Command 'Invoke-ZRepair' -Parameters @{ Action = $Action } -OnComplete {
            Set-ZBusy $false
            $r = $args[0]
            if (-not $r) { [void](Show-ZMessage ((Get-ZString 'net.failed') -f (@($args[1]) -join "`n")) -Icon Error); return }
            $msg = Get-ZString $(if ($r.Ok) { 'tools.repairOk' } else { 'tools.repairFailed' })
            if (-not $r.Ok) { $msg = $msg -f $r.Code }
            Request-ZRestart -Message $msg -Reboot ([int]$r.Reboot)
        })
}

function Invoke-ZDriverExport {
    if ($script:ZBusy) { return }
    Add-Type -AssemblyName System.Windows.Forms
    $dlg = [System.Windows.Forms.FolderBrowserDialog]::new()
    $dlg.Description = Get-ZString 'tools.exportDrivers'
    if ($dlg.ShowDialog() -ne 'OK') { return }
    Set-ZBusy $true
    [void](Start-ZJob -Command 'Export-ZDriver' -Parameters @{ Destination = (Join-Path $dlg.SelectedPath ('drivers-{0:yyyyMMdd}' -f (Get-Date))) } -OnComplete {
            Set-ZBusy $false
            if ($args[1]) { [void](Show-ZMessage ((Get-ZString 'net.failed') -f (@($args[1]) -join "`n")) -Icon Error) }
            else { [void](Show-ZMessage ((Get-ZString 'tools.driversExported') -f [int]$args[0])) }
        })
}

function Start-ZKeyInstall {
    # The key goes straight to slmgr in the job; it is never logged or saved.
    param([Parameter(Mandatory)][string]$Key)
    Set-ZBusy $true
    [void](Start-ZJob -Command 'Install-ZProductKey' -Parameters @{ Key = $Key } -OnComplete {
            Set-ZBusy $false
            $script:ZLicense = $null
            if ($args[1]) { [void](Show-ZMessage ((Get-ZString 'license.failed') -f (@($args[1]) -join "`n")) -Icon Error) }
            else { [void](Show-ZMessage (Get-ZString 'license.activated')) }
            Show-ZPage 'tools'
        })
}

function Invoke-ZEnterKey {
    if ($script:ZBusy) { return }
    Add-Type -AssemblyName Microsoft.VisualBasic
    $key = [Microsoft.VisualBasic.Interaction]::InputBox((Get-ZString 'license.keyPrompt'), (Get-ZString 'app.title')).Trim()
    if (-not $key) { return }
    if (-not (Test-ZProductKey $key)) { [void](Show-ZMessage (Get-ZString 'license.badKey') -Icon Warning); return }
    Start-ZKeyInstall $key
}

function Invoke-ZOemKey {
    if ($script:ZBusy -or -not $script:ZLicense.HasOemKey) { return }
    if ((Show-ZMessage ((Get-ZString 'license.confirmOem') -f $script:ZLicense.OemKeyMask) -Buttons YesNo -Icon Question) -ne 'Yes') { return }
    Start-ZKeyInstall (Get-ZOemKey)
}

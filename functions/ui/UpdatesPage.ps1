# Windows Update page: pause with end date, repair, update policy tweak cards.

function Initialize-ZupdatesPage {
    # Called by Show-ZPage 'updates'.
    param([Parameter(Mandatory)]$Page)
    $script:ZTweaksPage = $Page  # handlers below read controls from it
    $until = Get-ZWindowsUpdatePause
    $Page.FindName('PauseStatus').Text = if ($until) { (Get-ZString 'wu.pausedUntil') -f $until.ToString('D', [Globalization.CultureInfo]::CurrentUICulture) } else { Get-ZString 'wu.notPaused' }
    $date = $Page.FindName('PauseDate')
    $date.DisplayDateStart = (Get-Date).Date.AddDays(1)
    $date.DisplayDateEnd = (Get-Date).Date.AddDays(35)
    $date.SelectedDate = (Get-Date).Date.AddDays(7)
    $Page.FindName('ResumeButton').IsEnabled = [bool]$until

    $Page.FindName('PauseButton').Add_Click({
            $d = $script:ZTweaksPage.FindName('PauseDate').SelectedDate
            if (-not $d) { return }
            if (-not $script:ZSession) { Start-ZSession | Out-Null }
            try {
                $end = Suspend-ZWindowsUpdate $d.Value.AddHours(23).AddMinutes(59)
                [void](Show-ZMessage ((Get-ZString 'wu.pausedUntil') -f $end.ToString('D', [Globalization.CultureInfo]::CurrentUICulture)))
            }
            catch { [void](Show-ZMessage "$($_.Exception.Message)" -Icon Warning) }
            Show-ZPage 'updates'
        })
    $Page.FindName('ResumeButton').Add_Click({
            if (-not $script:ZSession) { Start-ZSession | Out-Null }
            Resume-ZWindowsUpdate
            Show-ZPage 'updates'
        })
    $Page.FindName('RepairButton').Add_Click({
            if ($script:ZBusy) { return }
            if ((Show-ZMessage (Get-ZString 'wu.confirmRepair') -Buttons YesNo -Icon Question) -ne 'Yes') { return }
            Set-ZBusy $true
            [void](Start-ZJob -Command 'Repair-ZWindowsUpdate' -OnComplete {
                    Set-ZBusy $false
                    if ($args[1]) { [void](Show-ZMessage ((Get-ZString 'net.failed') -f ($args[1] -join "`n")) -Icon Error) }
                    else { [void](Show-ZMessage (Get-ZString 'wu.repaired')) }
                })
        })
    Initialize-ZTweakArea $Page 'updates'
}

# Settings page: theme, update check, version, data folder, about.

function Initialize-ZsettingsPage {
    # Called by Show-ZPage 'settings'.
    param([Parameter(Mandatory)]$Page)
    $script:ZTweaksPage = $Page
    $pref = Get-ZSetting 'theme' 'system'
    $Page.FindName('ThemeSystem').IsChecked = $pref -notin 'Light', 'Dark'
    $Page.FindName('ThemeLight').IsChecked = $pref -eq 'Light'
    $Page.FindName('ThemeDark').IsChecked = $pref -eq 'Dark'
    $Page.FindName('ThemeSystem').Add_Checked({ Set-ZSetting 'theme' 'system'; Set-ZTheme (Get-ZSystemTheme) })
    $Page.FindName('ThemeLight').Add_Checked({ Set-ZSetting 'theme' 'Light'; Set-ZTheme 'Light' })
    $Page.FindName('ThemeDark').Add_Checked({ Set-ZSetting 'theme' 'Dark'; Set-ZTheme 'Dark' })

    $upd = $Page.FindName('CheckUpdates')
    $upd.IsChecked = [bool](Get-ZSetting 'checkUpdates' $true)
    $upd.Add_Checked({ Set-ZSetting 'checkUpdates' $true })
    $upd.Add_Unchecked({ Set-ZSetting 'checkUpdates' $false })

    $Page.FindName('VersionText').Text = "Zenith Optimization $script:ZVersion"
    if ($script:ZUpdate) {
        $t = $Page.FindName('UpdateText')
        $t.Text = (Get-ZString 'settings.updateAvailable') -f $script:ZUpdate.Version
        $t.Visibility = 'Visible'
        $b = $Page.FindName('OpenReleaseButton')
        $b.Visibility = 'Visible'
        $b.Add_Click({ Start-Process $script:ZUpdate.Url })
    }
    $Page.FindName('OpenDataButton').Add_Click({ Start-Process explorer.exe (Get-ZDataDir) })
}

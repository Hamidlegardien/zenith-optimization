# Office page: product, architecture, quick (bootstrapper) or custom (ODT) install, languages, XML preview/export,
# offline image, uninstall. Licence is left to the user (sign-in or own key).

$script:ZOfficeState = @{ Product = 'O365ProPlusRetail'; Mode = $null; Extra = [System.Collections.Generic.HashSet[string]]::new() }

function Initialize-ZofficePage {
    # Called by Show-ZPage 'office'.
    param([Parameter(Mandatory)]$Page)
    $script:ZTweaksPage = $Page
    $st = $script:ZOfficeState
    if (-not $st.Mode) { $st.Mode = if ($script:ZMode -eq 'advanced') { 'odt' } else { 'quick' } }

    $list = $Page.FindName('ProductList')
    foreach ($p in Get-ZOfficeProduct) {
        $rb = [Windows.Controls.RadioButton]::new()
        $rb.GroupName = 'OfficeProduct'
        $rb.Tag = $p.id
        $rb.Width = 260
        $rb.Margin = '0,0,12,10'
        $rb.SetResourceReference([Windows.Controls.Control]::ForegroundProperty, 'Text')
        $sp = [Windows.Controls.StackPanel]::new()
        $n = [Windows.Controls.TextBlock]::new(); $n.Text = $p.name; $n.FontWeight = 'SemiBold'; $n.TextWrapping = 'Wrap'
        $a = [Windows.Controls.TextBlock]::new(); $a.Text = $p.apps -join ', '; $a.FontSize = 11; $a.TextWrapping = 'Wrap'
        $a.SetResourceReference([Windows.Controls.TextBlock]::ForegroundProperty, 'TextMuted')
        [void]$sp.Children.Add($n); [void]$sp.Children.Add($a)
        $rb.Content = $sp
        $rb.IsChecked = $p.id -eq $st.Product
        $rb.Add_Checked({ param($s) $script:ZOfficeState.Product = $s.Tag; Update-ZOfficeOption })
        [void]$list.Children.Add($rb)
    }

    $Page.FindName('ModeQuick').IsChecked = $st.Mode -eq 'quick'
    $Page.FindName('ModeOdt').IsChecked = $st.Mode -eq 'odt'
    $Page.FindName('ModeQuick').Add_Checked({ $script:ZOfficeState.Mode = 'quick'; Update-ZOfficeOption })
    $Page.FindName('ModeOdt').Add_Checked({ $script:ZOfficeState.Mode = 'odt'; Update-ZOfficeOption })

    $langs = Get-ZOfficeLanguage
    $main = $Page.FindName('MainLang')
    $main.ItemsSource = @([pscustomobject]@{ code = 'MatchOS'; name = Get-ZString 'office.matchOs' }) + $langs
    $main.SelectedValue = Get-ZDefaultOfficeLanguage
    $extra = $Page.FindName('ExtraLang')
    foreach ($l in $langs) {
        $cb = [Windows.Controls.CheckBox]::new()
        $cb.Content = $l.name
        $cb.Tag = $l.code
        $cb.IsChecked = $st.Extra.Contains($l.code)
        $cb.SetResourceReference([Windows.Controls.Control]::ForegroundProperty, 'Text')
        $cb.Add_Checked({ param($s) [void]$script:ZOfficeState.Extra.Add($s.Tag) })
        $cb.Add_Unchecked({ param($s) [void]$script:ZOfficeState.Extra.Remove($s.Tag) })
        [void]$extra.Children.Add($cb)
    }
    $Page.FindName('LangSearch').Add_TextChanged({
            param($s)
            $q = $s.Text.Trim()
            foreach ($cb in $script:ZTweaksPage.FindName('ExtraLang').Children) {
                $cb.Visibility = if (Test-ZTextMatch @([string]$cb.Content, [string]$cb.Tag) $q) { 'Visible' } else { 'Collapsed' }
            }
        })

    $Page.FindName('PreviewButton').Add_Click({
            try { Show-ZTextDialog (Get-ZString 'office.previewTitle') (Get-ZOfficeXml) }
            catch { [void](Show-ZMessage "$($_.Exception.Message)" -Icon Warning) }
        })
    $Page.FindName('ExportButton').Add_Click({ Export-ZOfficeXml })
    $Page.FindName('InstallButton').Add_Click({ Invoke-ZOfficeInstall })
    $Page.FindName('ImageButton').Add_Click({ Invoke-ZOfficeImage })
    $Page.FindName('UninstallButton').Add_Click({ Invoke-ZOfficeUninstall })
    Update-ZOfficeOption
}

function Get-ZOfficeSelectedProduct { Get-ZOfficeProduct | Where-Object id -EQ $script:ZOfficeState.Product }

function Update-ZOfficeOption {
    $page = $script:ZTweaksPage
    $p = Get-ZOfficeSelectedProduct
    $odt = $script:ZOfficeState.Mode -eq 'odt'
    $page.FindName('OdtPanel').Visibility = if ($odt) { 'Visible' } else { 'Collapsed' }
    $page.FindName('ExportButton').Visibility = if ($odt) { 'Visible' } else { 'Collapsed' }
    $page.FindName('ImageButton').Visibility = if ($p.hasImage) { 'Visible' } else { 'Collapsed' }
    $x86 = $page.FindName('ArchX86')
    $x86.IsEnabled = $p.platforms -contains 'x86'
    if (-not $x86.IsEnabled) { $page.FindName('ArchX64').IsChecked = $true }
    $channel = $page.FindName('Channel')
    $channel.ItemsSource = @($p.channels)
    $channel.SelectedIndex = 0
    $ex = $page.FindName('ExcludeList')
    $ex.Children.Clear()
    foreach ($app in @($p.apps | Where-Object { (Get-ZOfficeExcludable) -contains $_ })) {
        $cb = [Windows.Controls.CheckBox]::new()
        $cb.Content = $app
        $cb.Tag = $app
        $cb.Margin = '0,0,14,4'
        $cb.SetResourceReference([Windows.Controls.Control]::ForegroundProperty, 'Text')
        [void]$ex.Children.Add($cb)
    }
    $page.FindName('LicenseNote').Text = Get-ZString $p.licenseNote
}

function Get-ZOfficeChoice {
    # Everything the page says, as parameters for New-ZOdtXml / Install-ZOffice.
    $page = $script:ZTweaksPage
    $main = [string]$page.FindName('MainLang').SelectedValue
    if (-not $main) { $main = Get-ZDefaultOfficeLanguage }
    [pscustomobject]@{
        Product   = Get-ZOfficeSelectedProduct
        Arch      = if ($page.FindName('ArchX86').IsChecked) { 'x86' } else { 'x64' }
        Languages = @(@($main) + @($script:ZOfficeState.Extra | Where-Object { $_ -ne $main }))
        Channel   = [string]$page.FindName('Channel').SelectedItem
        Exclude   = @($page.FindName('ExcludeList').Children | Where-Object IsChecked | ForEach-Object Tag)
        RemoveMSI = [bool]$page.FindName('RemoveMsi').IsChecked
        Update    = [bool]$page.FindName('AutoUpdate').IsChecked
        CloseApps = [bool]$page.FindName('CloseApps').IsChecked
        Shortcuts = [bool]$page.FindName('Shortcuts').IsChecked
    }
}

function Get-ZOfficeXml {
    $c = Get-ZOfficeChoice
    New-ZOdtXml -Product $c.Product -Arch $c.Arch -Languages $c.Languages -Channel $c.Channel -Exclude $c.Exclude `
        -RemoveMSI:$c.RemoveMSI -AutoUpdate $c.Update -CloseApps:$c.CloseApps
}

function Export-ZOfficeXml {
    try { $xml = Get-ZOfficeXml } catch { [void](Show-ZMessage "$($_.Exception.Message)" -Icon Warning); return }
    $dlg = [Microsoft.Win32.SaveFileDialog]::new()
    $dlg.Filter = 'XML (*.xml)|*.xml'
    $dlg.FileName = 'configuration.xml'
    if (-not $dlg.ShowDialog($script:ZWindow)) { return }
    [IO.File]::WriteAllText($dlg.FileName, $xml, [Text.UTF8Encoding]::new($false))
    Write-ZLog "Office configuration exported to $($dlg.FileName)"
}

function Complete-ZOfficeJob {
    param($Result, $Errors, [string]$OkKey)
    Set-ZBusy $false
    if ($Errors -or -not $Result) {
        [void](Show-ZMessage ((Get-ZString 'office.failed') -f (@($Errors) -join "`n")) -Icon Error)
    }
    else { [void](Show-ZMessage (Get-ZString $OkKey)) }
}

function Invoke-ZOfficeInstall {
    if ($script:ZBusy) { return }
    try { $c = Get-ZOfficeChoice; $xml = if ($script:ZOfficeState.Mode -eq 'odt') { Get-ZOfficeXml } else { '' } }
    catch { [void](Show-ZMessage "$($_.Exception.Message)" -Icon Warning); return }
    $msg = (Get-ZString 'office.confirmInstall') -f $c.Product.name, $c.Arch, ($c.Languages -join ', ')
    if ((Show-ZMessage $msg -Buttons YesNo -Icon Question) -ne 'Yes') { return }
    # The quick bootstrapper needs real language codes.
    $langs = @($c.Languages | ForEach-Object { if ($_ -eq 'MatchOS') { Get-ZDefaultOfficeLanguage } else { $_ } } | Select-Object -Unique)
    Set-ZBusy $true
    [void](Start-ZJob -Command 'Install-ZOffice' -Parameters @{
            Mode = $script:ZOfficeState.Mode; ProductId = $c.Product.id; Arch = $c.Arch; Languages = [string[]]$langs
            Xml = $xml; CloseApps = $c.CloseApps; Shortcuts = $c.Shortcuts
        } -OnComplete { Complete-ZOfficeJob $args[0] $args[1] 'office.done' })
}

function Invoke-ZOfficeImage {
    if ($script:ZBusy) { return }
    $c = Get-ZOfficeChoice
    $lang = if ($c.Languages[0] -eq 'MatchOS') { Get-ZDefaultOfficeLanguage } else { $c.Languages[0] }
    $dlg = [Microsoft.Win32.SaveFileDialog]::new()
    $dlg.Filter = 'Image (*.img)|*.img'
    $dlg.FileName = "$($c.Product.id)-$lang.img"
    if (-not $dlg.ShowDialog($script:ZWindow)) { return }
    Set-ZBusy $true
    [void](Start-ZJob -Command 'Save-ZOfficeImage' -Parameters @{ Url = (Get-ZOfficeImageUrl $c.Product.id $lang); Path = $dlg.FileName } `
            -OnComplete { Complete-ZOfficeJob $args[0] $args[1] 'office.imageDone' })
}

function Invoke-ZOfficeUninstall {
    if ($script:ZBusy) { return }
    if ((Show-ZMessage (Get-ZString 'office.confirmUninstall') -Buttons YesNo -Icon Warning) -ne 'Yes') { return }
    Set-ZBusy $true
    [void](Start-ZJob -Command 'Install-ZOffice' -Parameters @{ Mode = 'remove' } -OnComplete { Complete-ZOfficeJob $args[0] $args[1] 'office.removed' })
}

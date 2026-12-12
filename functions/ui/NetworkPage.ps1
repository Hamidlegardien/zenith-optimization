# Network page: DNS providers, custom DNS, DoH, latency test, flush / reset, Wake-on-LAN, network tweak cards.

$script:ZDnsLatency = @{}

function Initialize-ZnetworkPage {
    # Called by Show-ZPage 'network'.
    param([Parameter(Mandatory)]$Page)
    $script:ZTweaksPage = $Page  # handlers below read controls from it
    $dns = @(Get-ZCurrentDnsConfig | ForEach-Object {
            "$($_.Adapter): $(if ($_.Dhcp) { (Get-ZString 'net.auto') + ' ' })$($_.Servers)"
        })
    $Page.FindName('CurrentDns').Text = (Get-ZString 'net.current') -f $(if ($dns) { $dns -join '  |  ' } else { '-' })
    $doh = $Page.FindName('DohCheck')
    $doh.IsEnabled = (Get-ZCurrentOS).Major -eq '11'
    if (-not $doh.IsEnabled) { $doh.ToolTip = Get-ZString 'net.dohUnsupported' }

    $fastest = $script:ZDnsLatency.GetEnumerator() | Where-Object { $_.Value } | Sort-Object Value | Select-Object -First 1
    $list = $Page.FindName('DnsList')
    foreach ($p in Get-ZDnsProvider) {
        $tile = [Windows.Controls.Border]::new()
        $tile.Width = 236; $tile.Margin = '0,0,8,8'; $tile.Padding = '12,10'; $tile.CornerRadius = 6; $tile.BorderThickness = 1
        $tile.SetResourceReference([Windows.Controls.Border]::BackgroundProperty, 'Surface')
        $tile.SetResourceReference([Windows.Controls.Border]::BorderBrushProperty, $(if ($fastest -and $fastest.Key -eq $p.id) { 'Good' } else { 'Border' }))
        $sp = [Windows.Controls.StackPanel]::new()
        $name = [Windows.Controls.TextBlock]::new(); $name.Text = $p.name; $name.FontWeight = 'SemiBold'
        $ips = [Windows.Controls.TextBlock]::new(); $ips.Text = ($p.ipv4 -join ' / '); $ips.FontSize = 11; $ips.FlowDirection = 'LeftToRight'
        $ips.SetResourceReference([Windows.Controls.TextBlock]::ForegroundProperty, 'TextMuted')
        $lat = [Windows.Controls.TextBlock]::new(); $lat.FontSize = 11; $lat.Margin = '0,2,0,6'
        if ($script:ZDnsLatency.ContainsKey($p.id)) {
            $ms = $script:ZDnsLatency[$p.id]
            $lat.Text = if ($null -ne $ms) { "$ms ms" + $(if ($fastest -and $fastest.Key -eq $p.id) { '  ' + (Get-ZString 'net.fastest') }) } else { Get-ZString 'net.noAnswer' }
            $lat.SetResourceReference([Windows.Controls.TextBlock]::ForegroundProperty, $(if ($fastest -and $fastest.Key -eq $p.id) { 'Good' } else { 'TextMuted' }))
        }
        $btn = [Windows.Controls.Button]::new()
        $btn.SetResourceReference([Windows.Controls.Control]::StyleProperty, 'Btn')
        $btn.Content = Get-ZString 'net.use'
        $btn.Tag = $p
        $btn.HorizontalAlignment = 'Left'
        $btn.Add_Click({ param($s) $prov = $s.Tag; Invoke-ZDnsChange -IPv4 $prov.ipv4 -IPv6 $prov.ipv6 -Doh $prov.doh -Label $prov.name })
        foreach ($c in $name, $ips, $lat, $btn) { [void]$sp.Children.Add($c) }
        $tile.Child = $sp
        [void]$list.Children.Add($tile)
    }

    $Page.FindName('TestDnsButton').Add_Click({ Invoke-ZDnsTest })
    $Page.FindName('DhcpButton').Add_Click({ Invoke-ZDnsChange -Label (Get-ZString 'net.dhcp') })
    $Page.FindName('CustomButton').Add_Click({ Invoke-ZCustomDnsServer })
    $Page.FindName('FlushButton').Add_Click({
            Clear-DnsClientCache
            Write-ZLog 'DNS cache flushed'
            [void](Show-ZMessage (Get-ZString 'net.flushed'))
        })
    $Page.FindName('ResetButton').Add_Click({ Invoke-ZNetworkReset })

    $adapters = @(Get-ZWolAdapter)
    if (-not $adapters) {
        $Page.FindName('WolNone').Visibility = 'Visible'
        $Page.FindName('WolPanel').Visibility = 'Collapsed'
    }
    else {
        $combo = $Page.FindName('WolAdapter')
        $combo.ItemsSource = $adapters
        $combo.Add_SelectionChanged({ Update-ZWolInfo })
        $combo.SelectedIndex = 0
        $Page.FindName('WolEnableButton').Add_Click({ Invoke-ZWakeOnLan $true })
        $Page.FindName('WolDisableButton').Add_Click({ Invoke-ZWakeOnLan $false })
        $Page.FindName('CopyMacButton').Add_Click({ [Windows.Clipboard]::SetText($script:ZTweaksPage.FindName('WolMac').Text) })
        $Page.FindName('CopyIpButton').Add_Click({ [Windows.Clipboard]::SetText($script:ZTweaksPage.FindName('WolIp').Text) })
        $Page.FindName('WolSendButton').Add_Click({
                try {
                    Send-ZMagicPacket $script:ZTweaksPage.FindName('WolTestMac').Text
                    [void](Show-ZMessage (Get-ZString 'net.wolSent'))
                }
                catch { [void](Show-ZMessage "$($_.Exception.Message)" -Icon Warning) }
            })
    }
    Initialize-ZTweakArea $Page 'network'
}

function Update-ZWolInfo {
    $page = $script:ZTweaksPage
    $ad = $page.FindName('WolAdapter').SelectedItem
    if (-not $ad) { return }
    $page.FindName('WolMac').Text = $ad.MacAddress
    $page.FindName('WolIp').Text = Get-ZAdapterIPv4 $ad
}

function Invoke-ZDnsChange {
    param([string[]]$IPv4 = @(), [string[]]$IPv6 = @(), [string]$Doh, [string]$Label)
    if ($script:ZBusy) { return }
    if ((Show-ZMessage ((Get-ZString 'net.confirmDns') -f $Label) -Buttons YesNo -Icon Question) -ne 'Yes') { return }
    $useDoh = $script:ZTweaksPage.FindName('DohCheck').IsChecked -and $Doh
    if (-not $script:ZSession) { Start-ZSession | Out-Null }
    Set-ZBusy $true
    [void](Start-ZJob -Command 'Set-ZDnsConfig' -Parameters @{ IPv4 = $IPv4; IPv6 = $IPv6; DohTemplate = $(if ($useDoh) { $Doh } else { '' }) } -OnComplete {
            Set-ZBusy $false
            if ($args[1]) { [void](Show-ZMessage ((Get-ZString 'net.failed') -f ($args[1] -join "`n")) -Icon Error) }
            else { [void](Show-ZMessage ((Get-ZString 'net.done') -f [int]$args[0])) }
            Show-ZPage 'network'
        })
}

function Invoke-ZCustomDnsServer {
    $page = $script:ZTweaksPage
    $v4 = @($page.FindName('CustomV4a').Text.Trim(), $page.FindName('CustomV4b').Text.Trim()) | Where-Object { $_ }
    $v6 = @($page.FindName('CustomV6').Text.Trim()) | Where-Object { $_ }
    $bad = @($v4 | Where-Object { -not (Test-ZIpAddress $_ 4) }) + @($v6 | Where-Object { -not (Test-ZIpAddress $_ 6) })
    if (-not $v4 -or $bad) { [void](Show-ZMessage (Get-ZString 'net.badIp') -Icon Warning); return }
    Invoke-ZDnsChange -IPv4 $v4 -IPv6 $v6 -Label (($v4 + $v6) -join ', ')
}

function Invoke-ZDnsTest {
    if ($script:ZBusy) { return }
    Set-ZBusy $true
    [void](Start-ZJob -Command 'Measure-ZDnsLatency' -Context @{ Quiet = $true } -OnComplete {
            Set-ZBusy $false
            foreach ($r in @($args[0])) { if ($r) { $script:ZDnsLatency[$r.Id] = $r.Ms } }
            Show-ZPage 'network'
        })
}

function Invoke-ZNetworkReset {
    if ($script:ZBusy) { return }
    $fw = [bool]$script:ZTweaksPage.FindName('FirewallCheck').IsChecked
    $msg = (Get-ZString 'net.confirmReset') + $(if ($fw) { "`n`n" + (Get-ZString 'net.confirmFirewall') })
    if ((Show-ZMessage $msg -Buttons YesNo -Icon Warning) -ne 'Yes') { return }
    Set-ZBusy $true
    [void](Start-ZJob -Command 'Reset-ZNetwork' -Parameters @{ Firewall = $fw } -OnComplete {
            Set-ZBusy $false
            if ($args[1]) { [void](Show-ZMessage ((Get-ZString 'net.failed') -f ($args[1] -join "`n")) -Icon Error); return }
            Request-ZRestart -Message (Get-ZString 'net.resetDone') -Reboot 1
        })
}

function Invoke-ZWakeOnLan {
    param([bool]$Enabled)
    if ($script:ZBusy) { return }
    $ad = $script:ZTweaksPage.FindName('WolAdapter').SelectedItem
    if (-not $ad) { return }
    $key = if ($Enabled) { 'net.wolConfirm' } else { 'net.wolConfirmOff' }
    if ((Show-ZMessage ((Get-ZString $key) -f $ad.Name) -Buttons YesNo -Icon Question) -ne 'Yes') { return }
    if (-not $script:ZSession) { Start-ZSession | Out-Null }
    Set-ZBusy $true
    [void](Start-ZJob -Command 'Set-ZWakeOnLan' -Parameters @{ AdapterName = $ad.Name; Enabled = $Enabled } -Context @{ Enabled = $Enabled } -OnComplete {
            Set-ZBusy $false
            if ($args[1]) { [void](Show-ZMessage ((Get-ZString 'net.failed') -f ($args[1] -join "`n")) -Icon Error); return }
            if (-not $args[2].Enabled) { [void](Show-ZMessage (Get-ZString 'net.wolOff')); return }
            if ($args[0].FastStartup -and (Show-ZMessage (Get-ZString 'net.wolFastStartup') -Buttons YesNo -Icon Question) -eq 'Yes') {
                Invoke-ZTweak (Get-ZTweak | Where-Object id -EQ 'ZT_DisableFastStartup')
                Update-ZTweakState
            }
            # Mandatory reminder: Windows alone is not enough, the BIOS/UEFI must allow it too.
            if ((Show-ZMessage (Get-ZString 'net.wolBios') -Buttons YesNo -Icon Information) -eq 'Yes') {
                try { Restart-ZToFirmware } catch { [void](Show-ZMessage "$($_.Exception.Message)" -Icon Warning) }
            }
            Show-ZPage 'network'
        })
}

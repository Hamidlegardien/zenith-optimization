BeforeDiscovery {
    # -ForEach data is evaluated at discovery, before BeforeAll loads the sources.
    $script:tweakDefs = [IO.File]::ReadAllText("$PSScriptRoot/../config/tweaks.json", [Text.Encoding]::UTF8) | ConvertFrom-Json | ForEach-Object { $_ }
}
BeforeAll {
    . "$PSScriptRoot/TestHelper.ps1"
    Import-ZLanguage 'en'
    $script:key = 'HKCU:\Software\ZenithTest\Engine'
    function New-TestTweak([string]$Id = 'ZT_Test', [switch]$Reboot) {
        [pscustomobject]@{
            id = $Id; category = 'privacy'; level = 'basic'; risk = 'low'; os = @('10', '11'); minBuild = 0
            title = 'tweak.telemetry.title'; description = 'tweak.telemetry.desc'; Compatible = $true
            requiresReboot = [bool]$Reboot; requiresExplorerRestart = $true
            registry = @(
                [pscustomobject]@{ path = $script:key; name = 'Dw'; type = 'DWord'; value = 4294967295; originalValue = '<RemoveEntry>' }
                [pscustomobject]@{ path = $script:key; name = 'Str'; type = 'String'; value = 'on'; originalValue = 'off' }
                [pscustomobject]@{ path = "$($script:key)\Sub"; name = ''; type = 'String'; value = ''; originalValue = '<RemoveEntry>' }
                [pscustomobject]@{ path = $script:key; name = 'Multi'; type = 'MultiString'; value = @('a', 'b'); originalValue = '<RemoveEntry>' }
                [pscustomobject]@{ path = $script:key; name = 'PerOs'; type = 'DWord'; value = 0
                    originalValue = [pscustomobject]@{ '10' = 2; '11' = 3 } }
            )
        }
    }
}
AfterAll {
    Remove-Item -LiteralPath 'HKCU:\Software\ZenithTest' -Recurse -Force -ErrorAction SilentlyContinue
    Remove-Item -LiteralPath $env:ZENITH_DATA -Recurse -Force -ErrorAction SilentlyContinue
}

Describe 'tweaks.json' {
    BeforeAll {
        $script:tweaks = @(Get-ZTweak)
        $script:en = ConvertFrom-ZJsonHash (Get-ZResource 'config/lang/en.json')
    }
    It 'has unique ZT_ ids' {
        ($tweaks.id | Sort-Object -Unique).Count | Should -Be $tweaks.Count
        $tweaks.id | Where-Object { $_ -notmatch '^ZT_\w+$' } | Should -BeNullOrEmpty
    }
    It '<_.id> is well formed' -ForEach $tweakDefs {
        $_.category | Should -BeIn 'privacy', 'personalization', 'debloat', 'performance', 'network', 'updates'
        $_.level | Should -BeIn 'basic', 'advanced', 'expert'
        $_.risk | Should -BeIn 'low', 'medium', 'high'
        @($_.os | Where-Object { $_ -notin '10', '11' }) | Should -BeNullOrEmpty
        foreach ($k in @($_.title, $_.description, $_.warning) | Where-Object { $_ }) { $en.ContainsKey($k) | Should -BeTrue -Because $k }
        if ($_.recommended) { "$($_.level)/$($_.risk)" | Should -Be 'basic/low' }
        @(@($_.registry) + @($_.services) + @($_.scheduledTasks) + @($_.invokeScript) + @($_.power) | Where-Object { $_ }).Count | Should -BeGreaterThan 0
        foreach ($p in @($_.power | Where-Object { $_ })) {
            $p.subgroup | Should -Match '^[0-9a-f]{8}-[0-9a-f-]{27}$'
            $p.setting | Should -Match '^[0-9a-f]{8}-[0-9a-f-]{27}$'
            ($null -ne $p.ac -or $null -ne $p.dc) | Should -BeTrue
        }
        # Script tweaks must be undoable, detectable, and only call Zenith functions.
        foreach ($cmd in @($_.invokeScript) + @($_.undoScript) + @($_.detect) | Where-Object { $_ }) {
            $cmd | Should -Match '^[A-Za-z]+-Z\w+$'
            Get-Command $cmd -ErrorAction SilentlyContinue | Should -Not -BeNullOrEmpty -Because $cmd
        }
        if ($_.invokeScript) { $_.undoScript | Should -Not -BeNullOrEmpty; $_.detect | Should -Not -BeNullOrEmpty }
        foreach ($r in @($_.registry | Where-Object { $_ })) {
            $r.path | Should -Match '^(HKLM|HKCU|HKU):\\'
            $r.type | Should -BeIn 'DWord', 'QWord', 'String', 'ExpandString', 'MultiString', 'Binary'
            $r.PSObject.Properties.Name | Should -Contain 'value'
            $r.PSObject.Properties.Name | Should -Contain 'originalValue'
        }
        foreach ($s in @($_.services | Where-Object { $_ })) {
            $s.startupType | Should -BeIn 'Automatic', 'Manual', 'Disabled'
            $s.originalType | Should -BeIn 'Automatic', 'Manual', 'Disabled'
        }
        foreach ($t in @($_.scheduledTasks | Where-Object { $_ })) { $t.path | Should -Match '^\\.+\\[^\\]+$' }
    }
    It 'gives every tweak a readable state and plan on this machine' {
        foreach ($t in $tweaks | Where-Object Compatible) {
            # Some checks (memory compression...) need admin; CI runs elevated.
            $state = try { Get-ZTweakState $t } catch { if (Test-ZAdmin) { throw } else { 'Unknown' } }
            $state | Should -BeIn 'Applied', 'NotApplied', 'Partial', 'Unknown'
            @(Get-ZTweakPlan $t).Count | Should -BeGreaterThan 0
        }
    }
}

Describe 'Registry helpers' {
    It 'converts 0xFFFFFFFF written as 4294967295 to a DWord' { ConvertTo-ZRegData 'DWord' 4294967295 | Should -Be -1 }
    It 'keeps a one-item multi-string an array' { , (ConvertTo-ZRegData 'MultiString' @('x')) | Should -BeOfType [string[]] }
    It 'rejects unknown hives' { { Get-ZRegValue 'HKXX:\Foo' 'a' } | Should -Throw }
}

Describe 'Tweak engine' {
    BeforeEach {
        Remove-Item -LiteralPath 'HKCU:\Software\ZenithTest' -Recurse -Force -ErrorAction SilentlyContinue
        $script:ZSession = $null
        $script:t = New-TestTweak
    }
    It 'detects a fresh tweak as not applied' { Get-ZTweakState $t | Should -Be 'NotApplied' }
    It 'applies every value and detects it' {
        Invoke-ZTweak $t
        Get-ZTweakState $t | Should -Be 'Applied'
        (Get-ZRegValue $key 'Dw').Value | Should -Be -1
        (Get-ZRegValue "$key\Sub" '').Exists | Should -BeTrue
        (Get-ZRegValue $key 'Multi').Value | Should -Be @('a', 'b')
    }
    It 'reports a partial state' {
        Invoke-ZTweak $t
        Set-ZRegValue $key 'Str' 'String' 'changed'
        Get-ZTweakState $t | Should -Be 'Partial'
    }
    It 'undoes to the Windows defaults, removing keys it emptied' {
        Invoke-ZTweak $t
        Undo-ZTweak $t
        (Get-ZRegValue $key 'Dw').Exists | Should -BeFalse
        (Get-ZRegValue $key 'Str').Value | Should -Be 'off'
        (Get-ZRegValue $key 'PerOs').Value | Should -Be $(if ((Get-ZCurrentOS).Major -eq '11') { 3 } else { 2 })
        Test-Path "$key\Sub" | Should -BeFalse
    }
    It 'backs up originals so a session can be reverted' {
        Set-ZRegValue $key 'Str' 'String' 'mine'
        Invoke-ZTweak $t
        Restore-ZBackup -File $script:ZSession.File | Should -Be 0
        (Get-ZRegValue $key 'Str').Value | Should -Be 'mine'
        (Get-ZRegValue $key 'Dw').Exists | Should -BeFalse
        Test-Path "$key\Sub" | Should -BeFalse
    }
    It 'describes changes without applying them (dry-run)' {
        $plan = @(Get-ZTweakPlan $t)
        $plan | Should -Contain "REG SET  $key\Dw = 4294967295 (DWord)"
        $plan | Should -Contain "REG SET  $key\Sub\(Default) =  (String)"
        @(Get-ZTweakPlan $t -Undo) | Should -Contain "REG DEL  $key\Dw"
        (Get-ZRegValue $key 'Dw').Exists | Should -BeFalse
    }
}

Describe 'Batch' {
    BeforeAll {
        $script:good = New-TestTweak 'ZT_Good' -Reboot
        $script:bad = New-TestTweak 'ZT_Bad'
        $bad.registry = @([pscustomobject]@{ path = 'HKCU:\Software\ZenithTest\Bad'; name = 'x'; type = 'NoSuchType'; value = 1; originalValue = 0 })
        Mock Get-ZTweak { @($script:good, $script:bad) }
        $script:sync = @{}
        $script:r = Invoke-ZTweakBatch -Ids 'ZT_Good', 'ZT_Bad' -SkipRestorePoint -Sync $sync
    }
    It 'applies what it can and reports failures' {
        @($r.Ok) | Should -Be 'ZT_Good'
        @($r.Failed).Id | Should -Be 'ZT_Bad'
        @($r.Failed).Title | Should -Be 'Turn off telemetry'
    }
    It 'groups restarts' { $r.Reboot | Should -Be 1; $r.Explorer | Should -Be 1 }
    It 'reports progress' { $sync.Percent | Should -Be 100 }
}

Describe 'Job runspace' {
    It 'exposes Zenith functions and state to the background runspace' {
        $ps = New-ZJobPowerShell
        try {
            $out = $ps.AddScript("Get-ZString 'nav.home'; (Get-ZRegValue 'HKCU:\Software\Microsoft' 'NoSuchValue').Exists").Invoke()
            $ps.Streams.Error | Should -BeNullOrEmpty
            $out[0] | Should -Be 'Home'
            $out[1] | Should -BeFalse
        }
        finally { $ps.Runspace.Dispose(); $ps.Dispose() }
    }
}

Describe 'Optimisations page' {
    BeforeAll {
        Import-ZLanguage 'fr'
        $null = New-ZMainWindow
        Show-ZPage 'tweaks'
        function Get-CardCount { @($script:ZTweaksPage.FindName('TweakList').Children | Where-Object { $_ -is [Windows.Controls.Border] }).Count }
    }
    It 'shows only basic, low-risk, compatible tweaks in Basic mode' {
        Set-ZMode 'basic'
        Get-CardCount | Should -Be @(Get-ZTweak | Where-Object { $_.category -in 'privacy', 'personalization' -and $_.Compatible -and $_.level -eq 'basic' -and $_.risk -eq 'low' }).Count
    }
    It 'shows everything in Advanced mode, with risk badges' {
        Set-ZMode 'advanced'
        Get-CardCount | Should -Be @(Get-ZTweak | Where-Object { $_.category -in 'privacy', 'personalization' }).Count
        $script:ZControls.PageHost.Content.FindName('PreviewButton').Visibility | Should -Be 'Visible'
    }
    It 'filters with the search box' {
        $script:ZControls.SearchBox.Text = 'souris'
        Get-CardCount | Should -Be 1
        $script:ZControls.SearchBox.Text = ''
    }
    It 'counts the selection in the bottom bar' {
        $card = $script:ZTweaksPage.FindName('TweakList').Children | Where-Object { $_ -is [Windows.Controls.Border] -and $_.FindName('Check').IsEnabled } | Select-Object -First 1
        $card.FindName('Check').IsChecked = $true
        $script:ZControls.SelCount.Text | Should -Be ((Get-ZString 'bottom.selected') -f 1)
        $script:ZControls.ApplyButton.IsEnabled | Should -BeTrue
        $card.FindName('Check').IsChecked = $false
        $script:ZControls.ApplyButton.IsEnabled | Should -BeFalse
    }
    It 'drops hidden tweaks from the selection when going back to Basic' {
        Set-ZMode 'advanced'
        [void]$script:ZSelection.Add('ZT_DisableLocation')
        Set-ZMode 'basic'
        $script:ZSelection.Contains('ZT_DisableLocation') | Should -BeFalse
    }
}

BeforeAll {
    . "$PSScriptRoot/TestHelper.ps1"
    Import-ZLanguage 'en'
    $script:testKey = 'HKCU:\Software\ZenithTest\Phase4'
}
AfterAll {
    Remove-Item -LiteralPath 'HKCU:\Software\ZenithTest' -Recurse -Force -ErrorAction SilentlyContinue
    Remove-Item -LiteralPath $env:ZENITH_DATA -Recurse -Force -ErrorAction SilentlyContinue
}

Describe 'Job output' {
    It 'keeps one object as an object and many as a list' {
        ConvertFrom-ZJobOutput @() | Should -BeNullOrEmpty
        (ConvertFrom-ZJobOutput @([pscustomobject]@{ A = 1 })).A | Should -Be 1
        $many = ConvertFrom-ZJobOutput @('a', 'b', 'c'); $many.Count | Should -Be 3
    }
    It 'returns every package of a scan run in the job runspace (regression)' {
        $ps = New-ZJobPowerShell
        try { $out = ConvertFrom-ZJobOutput $ps.AddCommand('Get-ZInstalledAppxName').Invoke() }
        finally { $ps.Runspace.Dispose(); $ps.Dispose() }
        @($out).Count | Should -BeGreaterThan 1
    }
}

Describe 'Power settings' {
    It 'reads AC and DC values from powercfg' {
        $v = Get-ZPowerIndex '54533251-82be-4824-96c1-47b60b740d00' '0cc5b647-c1df-4637-891a-dec35c318583'
        $v.AC | Should -BeOfType [int]
        $v.AC | Should -BeIn (0..100)
    }
    It 'marks a tweak whose power setting does not exist as not compatible' {
        Test-ZPowerItemsExist ([pscustomobject]@{ power = @([pscustomobject]@{ subgroup = '00000000-0000-0000-0000-000000000000'; setting = '00000000-0000-0000-0000-000000000001'; ac = 1 }) }) |
            Should -BeFalse
    }
    Context 'originals' {
        BeforeAll {
            Mock Get-ZActiveScheme { 'aaaaaaaa-0000-0000-0000-000000000000' }
            $script:fake = @{ AC = 10; DC = 5 }
            Mock Get-ZPowerIndex { [pscustomobject]$script:fake }
            Mock Set-ZPowerIndex { }
            $script:ZSession = $null
        }
        It 'keeps the first value ever seen and restores it' {
            Save-ZPowerOriginal 'sub' 'set'
            $script:fake = @{ AC = 100; DC = 100 }
            Save-ZPowerOriginal 'sub' 'set'
            Restore-ZPowerOriginal 'sub' 'set'
            Should -Invoke Set-ZPowerIndex -Times 1 -ParameterFilter { $AC -eq 10 -and $DC -eq 5 }
        }
        It 'refuses to guess when the original is unknown' {
            { Restore-ZPowerOriginal 'other' 'set' } | Should -Throw
        }
    }
    Context 'engine' {
        BeforeAll {
            Mock Get-ZPowerIndex { [pscustomobject]@{ AC = 100; DC = 20 } }
            Mock Set-ZPowerIndex { }
            Mock Save-ZPowerOriginal { }
            Mock Restore-ZPowerOriginal { }
            $script:pt = [pscustomobject]@{ id = 'ZT_P'; power = @([pscustomobject]@{ subgroup = 's'; setting = 'x'; ac = 100 }) }
        }
        It 'detects, applies and undoes powercfg values' {
            Get-ZTweakState $pt | Should -Be 'Applied'
            Invoke-ZTweak $pt
            Should -Invoke Save-ZPowerOriginal -Times 1
            Should -Invoke Set-ZPowerIndex -Times 1 -ParameterFilter { $AC -eq 100 -and $null -eq $DC }
            Undo-ZTweak $pt
            Should -Invoke Restore-ZPowerOriginal -Times 1
        }
    }
}

Describe 'Startup apps' {
    It 'reads and writes the Task Manager switch' {
        $item = New-ZStartupItem 'Demo' 'demo.exe' $testKey 'Demo'
        $item.Enabled | Should -BeTrue
        $script:ZSession = $null
        Set-ZStartupItem $item $false
        (Get-ZRegValue $testKey 'Demo').Value[0] | Should -Be 3
        (New-ZStartupItem 'Demo' 'demo.exe' $testKey 'Demo').Enabled | Should -BeFalse
        Set-ZStartupItem $item $true
        (New-ZStartupItem 'Demo' 'demo.exe' $testKey 'Demo').Enabled | Should -BeTrue
    }
    It 'lists the startup apps of this PC' { { @(Get-ZStartupItem) } | Should -Not -Throw }
}

Describe 'DNS' {
    It 'validates addresses by family' {
        Test-ZIpAddress '1.1.1.1' 4 | Should -BeTrue
        Test-ZIpAddress '2606:4700:4700::1111' 6 | Should -BeTrue
        Test-ZIpAddress '2606:4700:4700::1111' 4 | Should -BeFalse
        Test-ZIpAddress '1.1.1' 4 | Should -BeFalse
    }
    It 'has valid providers' {
        foreach ($p in Get-ZDnsProvider) {
            $p.ipv4 | ForEach-Object { Test-ZIpAddress $_ 4 | Should -BeTrue -Because $p.id }
            $p.ipv6 | ForEach-Object { Test-ZIpAddress $_ 6 | Should -BeTrue -Because $p.id }
            $p.doh | Should -Match '^https://'
        }
    }
    Context 'apply and restore' {
        BeforeAll {
            Mock Get-ZActiveAdapter { @([pscustomobject]@{ ifIndex = 7; Name = 'Ethernet'; InterfaceGuid = '{x}' }) }
            Mock Get-ZStaticDnsServer { @() }
            Mock Set-ZDnsServer { }
            Mock Clear-DnsClientCache { }
            $script:ZSession = $null
        }
        It 'rejects invalid addresses before touching anything' {
            { Set-ZDnsConfig -IPv4 '999.1.1.1' } | Should -Throw
            Should -Invoke Set-ZDnsServer -Times 0 -Scope It
        }
        It 'backs up the previous servers (DHCP) and applies the new ones' {
            Set-ZDnsConfig -IPv4 '1.1.1.1', '1.0.0.1' | Should -Be 1
            Should -Invoke Set-ZDnsServer -Times 1 -ParameterFilter { $InterfaceIndex -eq 7 -and $IPv4 -contains '1.1.1.1' }
            $e = $script:ZSession.Entries | Where-Object Kind -EQ 'Dns'
            $e.Path | Should -Be '7'
            @($e.IPv4).Count | Should -Be 0
        }
        It 'puts DHCP back when the session is undone' {
            Restore-ZBackup -File $script:ZSession.File | Should -Be 0
            Should -Invoke Set-ZDnsServer -Times 1 -Scope It -ParameterFilter { $InterfaceIndex -eq 7 -and -not ($IPv4 | Where-Object { $_ }) }
        }
    }
}

Describe 'Wake-on-LAN' {
    It 'parses MAC addresses in common formats' {
        foreach ($m in '1C-2B-3A-4D-5E-6F', '1c:2b:3a:4d:5e:6f', '1C2B3A4D5E6F') {
            $b = ConvertTo-ZMacByte $m
            $b.Count | Should -Be 6
            $b[0] | Should -Be 0x1C
        }
    }
    It 'rejects a bad MAC' { { ConvertTo-ZMacByte '1C-2B-3A' } | Should -Throw }
}

Describe 'Windows Update pause' {
    BeforeAll {
        Mock Get-ZWuPausePath { $script:testKey }
        $script:ZSession = $null
    }
    It 'pauses, caps at 35 days, reads back and resumes' {
        $end = Suspend-ZWindowsUpdate (Get-Date).AddDays(60)
        ($end - (Get-Date)).TotalDays | Should -BeLessOrEqual 35.01
        $until = Get-ZWindowsUpdatePause
        $until | Should -Not -BeNullOrEmpty
        [math]::Abs(($until - $end).TotalMinutes) | Should -BeLessThan 2
        (Get-ZRegValue $testKey 'PauseQualityUpdatesEndTime').Value | Should -Match '^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ$'
        Resume-ZWindowsUpdate
        Get-ZWindowsUpdatePause | Should -BeNullOrEmpty
    }
    It 'refuses a date in the past' { { Suspend-ZWindowsUpdate (Get-Date).AddDays(-1) } | Should -Throw }
}

Describe 'Phase 4 pages' {
    BeforeAll {
        Import-ZLanguage 'fr'
        $null = New-ZMainWindow
    }
    It 'shows performance tweaks and the startup list' {
        Show-ZPage 'performance'
        @($script:ZTweaksPage.FindName('TweakList').Children | Where-Object { $_ -is [Windows.Controls.Border] }).Count | Should -BeGreaterThan 0
        $script:ZTweaksPage.FindName('StartupHeader').Text | Should -Not -BeNullOrEmpty
    }
    It 'shows one tile per DNS provider' {
        Show-ZPage 'network'
        $script:ZTweaksPage.FindName('DnsList').Children.Count | Should -Be @(Get-ZDnsProvider).Count
    }
    It 'shows the update pause state' {
        Show-ZPage 'updates'
        $script:ZTweaksPage.FindName('PauseStatus').Text | Should -Not -BeNullOrEmpty
    }
}

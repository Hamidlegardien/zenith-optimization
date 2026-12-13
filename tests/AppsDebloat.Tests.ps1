BeforeDiscovery {
    $root = "$PSScriptRoot/.."
    $script:appDefs = [IO.File]::ReadAllText("$root/config/applications.json", [Text.Encoding]::UTF8) | ConvertFrom-Json | ForEach-Object { $_ }
    $script:appxDefs = [IO.File]::ReadAllText("$root/config/appx.json", [Text.Encoding]::UTF8) | ConvertFrom-Json | ForEach-Object { $_ }
}
BeforeAll {
    . "$PSScriptRoot/TestHelper.ps1"
    Import-ZLanguage 'en'
    $script:en = ConvertFrom-ZJsonHash (Get-ZResource 'config/lang/en.json')
}
AfterAll { Remove-Item -LiteralPath $env:ZENITH_DATA -Recurse -Force -ErrorAction SilentlyContinue }

Describe 'applications.json' {
    It 'has unique APP_ ids' {
        $ids = @(Get-ZApp).id
        ($ids | Sort-Object -Unique).Count | Should -Be $ids.Count
        $ids | Where-Object { $_ -notmatch '^APP_\w+$' } | Should -BeNullOrEmpty
    }
    It '<_.name> is well formed' -ForEach $appDefs {
        $_.category | Should -BeIn 'browsers', 'utilities', 'security', 'communication', 'dev', 'gaming', 'multimedia', 'office', 'runtimes', 'network'
        ($_.winget -or $_.choco) | Should -BeTrue
        if ($_.source) { $_.source | Should -BeIn 'winget', 'msstore' }
        $en.ContainsKey("apps.cat.$($_.category)") | Should -BeTrue
    }
}

Describe 'appx.json' {
    It 'has unique AX_ ids' {
        $ids = @(Get-ZAppx).id
        ($ids | Sort-Object -Unique).Count | Should -Be $ids.Count
        $ids | Where-Object { $_ -notmatch '^AX_\w+$' } | Should -BeNullOrEmpty
    }
    It '<_.name> never targets a protected package' -ForEach $appxDefs {
        $_.category | Should -BeIn 'ads', 'microsoft', 'optional'
        @($_.packages).Count | Should -BeGreaterThan 0
        foreach ($p in $_.packages) { Test-ZProtectedAppx $p | Should -BeFalse -Because $p }
        if ($_.warning) { $en.ContainsKey($_.warning) | Should -BeTrue }
        if ($_.recommended) { $_.category | Should -Be 'ads' }
    }
}

Describe 'Protected apps' {
    It 'protects <_>' -ForEach 'Microsoft.WindowsStore', 'Microsoft.WindowsCalculator', 'Microsoft.DesktopAppInstaller', 'Microsoft.Windows*', 'Microsoft.*', '*' {
        Test-ZProtectedAppx $_ | Should -BeTrue
    }
    It 'refuses to remove a protected package even if asked' {
        { Remove-ZAppx ([pscustomobject]@{ id = 'AX_Evil'; packages = @('Microsoft.WindowsStore') }) } | Should -Throw '*protected*'
    }
    It 'keeps the protection inside the job runspace' {
        $ps = New-ZJobPowerShell
        try { $ps.AddScript("Test-ZProtectedAppx 'Microsoft.WindowsStore'").Invoke()[0] | Should -BeTrue }
        finally { $ps.Runspace.Dispose(); $ps.Dispose() }
    }
}

Describe 'Selection import' {
    It 'keeps only known application ids' {
        $ids = ConvertFrom-ZAppSelection '{"version":1,"apps":["APP_Brave","APP_Nope",42,"APP_VLC"]}'
        $ids | Should -Be @('APP_Brave', 'APP_VLC')
    }
    It 'rejects a file that is not JSON' { { ConvertFrom-ZAppSelection 'not json' } | Should -Throw }
}

Describe 'Install queue' {
    BeforeAll {
        Mock Test-ZWinget { $true }
        Mock Invoke-ZWinget { $Id -ne 'Mozilla.Firefox' }
        Mock Invoke-ZChoco { $true }
        $script:sync = [hashtable]::Synchronized(@{ Items = [hashtable]::Synchronized(@{}) })
        $script:r = Invoke-ZAppBatch -Ids 'APP_Brave', 'APP_Firefox', 'APP_FileZilla' -Sync $sync
    }
    It 'installs with winget and reports per-app status' {
        @($r.Ok) | Should -Be 'APP_Brave'
        $sync.Items['APP_Brave'] | Should -Be 'ok'
        $sync.Items['APP_Firefox'] | Should -Be 'error'
    }
    It 'never uses Chocolatey without consent' {
        Should -Invoke Invoke-ZChoco -Times 0
        (@($r.Failed) | Where-Object Id -EQ 'APP_FileZilla').Error | Should -Be (Get-ZString 'apps.chocoOnly')
    }
    It 'uses Chocolatey when the user agreed' {
        $r2 = Invoke-ZAppBatch -Ids 'APP_FileZilla' -UseChoco
        @($r2.Ok) | Should -Be 'APP_FileZilla'
        Should -Invoke Invoke-ZChoco -Times 1 -ParameterFilter { $Id -eq 'filezilla' }
    }
}

Describe 'Apply batch' {
    BeforeAll {
        Mock New-ZRestorePoint { $false }
        Mock Invoke-ZTweakBatch { [pscustomobject]@{ Ok = @('ZT_DisableTelemetry'); Failed = @(); Reboot = 0; Explorer = 1 } }
        Mock Remove-ZAppx { }
        Mock Invoke-ZAppBatch { [pscustomobject]@{ Ok = @('APP_Brave'); Failed = @() } }
    }
    It 'routes every kind of change and merges results' {
        $r = Invoke-ZApplyBatch -Ids 'ZT_DisableTelemetry', 'AX_CandyCrush', 'APP_Brave' -SkipRestorePoint
        @($r.Ok) | Should -Be @('ZT_DisableTelemetry', 'AX_CandyCrush', 'APP_Brave')
        $r.Explorer | Should -Be 1
    }
    It 'stops before any system change when no restore point can be made' {
        $r = Invoke-ZApplyBatch -Ids 'ZT_DisableTelemetry', 'AX_CandyCrush'
        $r.RestorePointFailed | Should -BeTrue
        Should -Invoke Remove-ZAppx -Times 0 -Scope It
    }
    It 'does not need a restore point to install apps only' {
        $r = Invoke-ZApplyBatch -Ids 'APP_Brave'
        $r.RestorePointFailed | Should -BeFalse
        Should -Invoke New-ZRestorePoint -Times 0 -Scope It
    }
}

Describe 'Applications and Debloat pages' {
    BeforeAll {
        Import-ZLanguage 'fr'
        $script:ZInstalledIds = @('Brave.Brave', '#scanned')
        $script:ZInstalledAppx = @('king.com.CandyCrushSaga', '#scanned')
        $null = New-ZMainWindow
        function Get-Tile($Panel) { @($Panel.Children | Where-Object { $_ -is [Windows.Controls.WrapPanel] } | ForEach-Object { $_.Children }) }
    }
    It 'lists every application with its install state' {
        Show-ZPage 'apps'
        $tiles = Get-Tile $script:ZAppsPage.FindName('AppList')
        $tiles.Count | Should -Be @(Get-ZApp).Count
        $script:ZAppRows['APP_Brave'].Text | Should -Be (Get-ZString 'apps.status.installed')
    }
    It 'reuses the built page when coming back, with ticks up to date' {
        $first = $script:ZAppsPage
        Show-ZPage 'home'
        [void]$script:ZSelection.Add('APP_Firefox')
        Show-ZPage 'apps'
        $script:ZAppsPage | Should -Be $first
        $script:ZAppsCache.Checks['APP_Firefox'].IsChecked | Should -BeTrue
        [void]$script:ZSelection.Remove('APP_Firefox')
        Show-ZPage 'apps'
        $script:ZAppsCache.Checks['APP_Firefox'].IsChecked | Should -BeFalse
    }
    It 'shows live queue status' {
        Update-ZAppStatus @{ Items = @{ APP_VLC = 'running' } }
        $script:ZAppRows['APP_VLC'].Text | Should -Be (Get-ZString 'apps.status.running')
    }
    It 'filters apps with the search box' {
        $expected = @(Get-ZApp | Where-Object { $_.name -match 'firefox' }).Count
        $script:ZControls.SearchBox.Text = 'firefox'
        try { (Get-Tile $script:ZAppsPage.FindName('AppList')).Count | Should -Be $expected }
        finally { $script:ZControls.SearchBox.Text = '' }
    }
    It 'lists preinstalled apps and disables those not installed' {
        Show-ZPage 'debloat'
        $tiles = Get-Tile $script:ZDebloatPage.FindName('AppxList')
        $tiles.Count | Should -Be @(Get-ZAppx).Count
        $candy = $tiles | Where-Object { $_.Child.Children[0].Tag -eq 'AX_CandyCrush' }
        $candy.Child.Children[0].IsEnabled | Should -BeTrue
        ($tiles | Where-Object { $_.Child.Children[0].Tag -eq 'AX_TikTok' }).Child.Children[0].IsEnabled | Should -BeFalse
    }
    It 'shows Windows components as tweak cards' {
        @($script:ZDebloatPage.FindName('TweakList').Children | Where-Object { $_ -is [Windows.Controls.Border] }).Count | Should -BeGreaterThan 0
    }
    It 'adds checked tiles to the shared selection' {
        $script:ZSelection.Clear()
        $candy = Get-Tile $script:ZDebloatPage.FindName('AppxList') | Where-Object { $_.Child.Children[0].Tag -eq 'AX_CandyCrush' }
        $candy.Child.Children[0].IsChecked = $true
        $script:ZSelection.Contains('AX_CandyCrush') | Should -BeTrue
        $script:ZControls.SelCount.Text | Should -Be ((Get-ZString 'bottom.selected') -f 1)
    }
}

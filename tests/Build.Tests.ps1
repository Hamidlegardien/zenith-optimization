BeforeAll {
    . "$PSScriptRoot/TestHelper.ps1"
    $script:out = Join-Path $env:ZENITH_DATA 'zenith.ps1'
}
AfterAll { Remove-Item -LiteralPath $env:ZENITH_DATA -Recurse -Force -ErrorAction SilentlyContinue }

Describe 'Sources' {
    It 'keeps every .ps1 ASCII (PS 5.1 reads BOM-less files as ANSI)' {
        $bad = Get-ChildItem -LiteralPath $script:ZRoot -Recurse -Filter *.ps1 |
            Where-Object { $_.FullName -notmatch '\\zenith\.ps1$' -and [IO.File]::ReadAllText($_.FullName) -match '[^\x00-\x7F]' }
        $bad.Name | Should -BeNullOrEmpty
    }
    It 'has complete fr / en / ar translations' {
        & (Join-Path $script:ZRoot 'tools/Check-Translations.ps1') | Out-Null
        $LASTEXITCODE | Should -Be 0
    }
}

Describe 'Compile.ps1' {
    BeforeAll { & (Join-Path $script:ZRoot 'Compile.ps1') -Output $script:out -Version 'test' | Out-Null }
    It 'produces a script that parses' {
        $errors = $null
        [void][Management.Automation.Language.Parser]::ParseFile($script:out, [ref]$null, [ref]$errors)
        $errors | Should -BeNullOrEmpty
    }
    It 'embeds every language file' {
        Get-Content -LiteralPath $script:out -Raw | Should -Match "'config/lang/ar.json' = "
    }
}

Describe 'Main window' {
    BeforeAll {
        Import-ZLanguage 'fr'
        $script:w = New-ZMainWindow
    }
    It 'loads the XAML and finds every named control' {
        $script:ZControls.Values | Where-Object { $null -eq $_ } | Should -BeNullOrEmpty
    }
    It 'translates labels' {
        $w.Title | Should -Be 'Zenith Optimization'
        $script:ZControls.PageTitle.Text | Should -Be 'Accueil'
    }
    It 'switches to Arabic in right-to-left' {
        Set-ZUILanguage 'ar'
        $w.FlowDirection | Should -Be 'RightToLeft'
        Set-ZUILanguage 'fr'
        $w.FlowDirection | Should -Be 'LeftToRight'
    }
    It 'switches theme' {
        Set-ZTheme 'Light'; $w.Resources.MergedDictionaries[0]['Bg'].Color.ToString() | Should -Be '#FFF8FAFC'
        Set-ZTheme 'Dark'; $w.Resources.MergedDictionaries[0]['Bg'].Color.ToString() | Should -Be '#FF0F172A'
    }
    It 'opens every sidebar page without error' {
        foreach ($rb in $script:ZControls.NavPanel.Children) {
            $rb.IsChecked = $true
            $script:ZCurrentPage | Should -Be $rb.Tag
            $script:ZControls.PageTitle.Text | Should -Not -Match '^nav\.'
        }
    }
    It 'fills the home page' {
        Show-ZPage 'home'
        $page = $script:ZControls.PageHost.Content
        $page.FindName('DashGrid').Children.Count | Should -BeGreaterThan 20
        $page.FindName('DashLoading').Visibility | Should -Be 'Collapsed'
    }
    It 'frames ticked tweak cards in the accent colour' {
        Show-ZPage 'tweaks'
        $card = @($script:ZControls.PageHost.Content.FindName('TweakList').Children | Where-Object { $_ -is [Windows.Controls.Border] })[0]
        $card.FindName('Check').IsChecked = $true
        $card.BorderBrush.Color | Should -Be $script:ZControls.PageHost.FindResource('Accent').Color
        $card.FindName('Check').IsChecked = $false
    }
    It 'lists detected hardware and driver updates on the tools page' {
        $script:ZDriverReport = [pscustomobject]@{
            Hardware = @([pscustomobject]@{ Kind = 'GPU'; Name = 'Test GPU'; Driver = '1.0'; Date = '2026-01-01' })
            Updates  = @([pscustomobject]@{ Id = 'u1'; Title = 'Test driver'; Class = 'Display'; Date = '2026-02-01'; SizeMB = 5 })
        }
        Show-ZPage 'tools'
        $page = $script:ZControls.PageHost.Content
        $page.FindName('HardwareText').Text | Should -Match 'GPU: Test GPU'
        @($page.FindName('DriverUpdateList').Children)[0].Tag | Should -Be 'u1'
        $page.FindName('DriverInstallButton').Visibility | Should -Be 'Visible'
        $script:ZDriverReport = $null
    }
}

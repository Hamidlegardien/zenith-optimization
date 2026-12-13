BeforeDiscovery {
    $script:presetFiles = Get-ChildItem "$PSScriptRoot/../config/presets" -Filter *.json | ForEach-Object { @{ Name = $_.BaseName; Path = $_.FullName } }
}
BeforeAll {
    . "$PSScriptRoot/TestHelper.ps1"
    Import-ZLanguage 'en'
    $script:en = ConvertFrom-ZJsonHash (Get-ZResource 'config/lang/en.json')
}
AfterAll { Remove-Item -LiteralPath $env:ZENITH_DATA -Recurse -Force -ErrorAction SilentlyContinue }

Describe 'Built-in presets' {
    It '<Name> only uses known ids and translated texts' -ForEach $presetFiles {
        $raw = [IO.File]::ReadAllText($Path) | ConvertFrom-Json
        $p = ConvertTo-ZPreset ([IO.File]::ReadAllText($Path))
        # Nothing dropped: every id of a built-in preset must exist.
        @($p.Tweaks).Count | Should -Be @($raw.tweaks).Count
        @($p.Appx).Count | Should -Be @($raw.appx).Count
        @($p.Apps).Count | Should -Be @($raw.apps).Count
        if ($raw.dns) { $p.Dns | Should -Be $raw.dns }
        $en.ContainsKey($raw.name) | Should -BeTrue
        $en.ContainsKey($raw.description) | Should -BeTrue
    }
    It 'offers the six presets of the plan' {
        @(Get-ZPreset | Where-Object BuiltIn).Id | Sort-Object | Should -Be @('family', 'gamer', 'laptop', 'minimal', 'office', 'recommended')
    }
}

Describe 'User presets' {
    It 'drops unknown or malicious ids from an imported file' {
        $p = ConvertTo-ZPreset '{"name":"Test","tweaks":["ZT_DisableTelemetry","ZT_Nope",42],"appx":["AX_Evil"],"apps":["APP_Brave"],"dns":"evil"}' -User
        $p.Tweaks | Should -Be @('ZT_DisableTelemetry')
        @($p.Appx).Count | Should -Be 0
        $p.Apps | Should -Be @('APP_Brave')
        $p.Dns | Should -BeNullOrEmpty
        $p.Id | Should -Be 'user-test'
    }
    It 'refuses a file without a name' { { ConvertTo-ZPreset '{"tweaks":[]}' } | Should -Throw }
    It 'makes safe ids from any name' {
        ConvertTo-ZPresetId 'Mon PC de jeu !' | Should -Be 'user-mon-pc-de-jeu'
        ConvertTo-ZPresetId '../../evil' | Should -Be 'user-evil'
    }
    It 'gives the same preset after export then import (another PC)' {
        $src = Get-ZPreset | Where-Object Id -EQ 'gamer'
        $back = ConvertTo-ZPreset (ConvertTo-ZPresetJson $src) -User
        $back.Tweaks | Should -Be $src.Tweaks
        $back.Appx | Should -Be $src.Appx
        $back.Apps | Should -Be $src.Apps
        $back.Dns | Should -Be $src.Dns
        $back.Name | Should -Be 'Gamer'
    }
    It 'saves, lists and deletes a preset built from a selection' {
        $p = New-ZPresetFromId -Name 'Mine' -Ids 'ZT_DarkTheme', 'APP_VLC', 'AX_CandyCrush'
        $path = Save-ZUserPreset $p
        Test-Path $path | Should -BeTrue
        $listed = Get-ZPreset | Where-Object Id -EQ 'user-mine'
        $listed.BuiltIn | Should -BeFalse
        (Get-ZPresetId $listed) | Should -Be @('ZT_DarkTheme', 'AX_CandyCrush', 'APP_VLC')
        Remove-ZUserPreset $listed
        Get-ZPreset | Where-Object Id -EQ 'user-mine' | Should -BeNullOrEmpty
    }
}

Describe 'Command line' {
    It 'resolves a built-in id or a file' {
        (Resolve-ZPresetArgument 'office').Id | Should -Be 'office'
        $file = Join-Path $env:ZENITH_DATA 'p.json'
        Set-Content -LiteralPath $file -Value '{"name":"File","tweaks":["ZT_DarkTheme"]}'
        (Resolve-ZPresetArgument $file).Tweaks | Should -Be @('ZT_DarkTheme')
        { Resolve-ZPresetArgument 'no-such-preset' } | Should -Throw
    }
    It 'forwards the arguments to the elevated relaunch' {
        $a = Get-ZCliArgument -Config 'gamer' -Run -NoUI -Reboot
        $a | Should -Be '-Config "gamer" -Run -NoUI -Reboot'
        { Get-ZCliArgument -Config 'a" -Evil "b' } | Should -Throw
    }
    Context 'headless run' {
        BeforeAll {
            Mock Write-Host { }
            Mock Restart-Computer { }
            $script:preset = Get-ZPreset | Where-Object Id -EQ 'recommended'
        }
        It 'returns 0 when everything is applied' {
            Mock Invoke-ZPresetBatch { [pscustomobject]@{ RestorePointFailed = $false; Ok = @('ZT_DisableTelemetry'); Failed = @(); Reboot = 0 } }
            Invoke-ZPresetHeadless $preset | Should -Be 0
        }
        It 'returns 1 when an item fails' {
            Mock Invoke-ZPresetBatch { [pscustomobject]@{ RestorePointFailed = $false; Ok = @(); Failed = @([pscustomobject]@{ Title = 'x'; Error = 'y' }); Reboot = 0 } }
            Invoke-ZPresetHeadless $preset | Should -Be 1
        }
        It 'stops (2) without a restore point, unless -Force' {
            Mock Invoke-ZPresetBatch { [pscustomobject]@{ RestorePointFailed = -not $SkipRestorePoint; Ok = @('a'); Failed = @(); Reboot = 0 } }
            Invoke-ZPresetHeadless $preset | Should -Be 2
            Invoke-ZPresetHeadless $preset -Force | Should -Be 0
            Should -Invoke Invoke-ZPresetBatch -ParameterFilter { $SkipRestorePoint } -Times 1 -Exactly -Scope It
        }
        It 'restarts only when -Reboot is given' {
            Mock Invoke-ZPresetBatch { [pscustomobject]@{ RestorePointFailed = $false; Ok = @(); Failed = @(); Reboot = 1 } }
            $null = Invoke-ZPresetHeadless $preset
            Should -Invoke Restart-Computer -Times 0 -Scope It
            $null = Invoke-ZPresetHeadless $preset -Reboot
            Should -Invoke Restart-Computer -Times 1 -Scope It
        }
    }
}

Describe 'Compiled script' {
    It 'starts with the CLI param block and a valid app.json' {
        $out = Join-Path $env:ZENITH_DATA 'z.ps1'
        & "$PSScriptRoot/../Compile.ps1" -Output $out -Version '1.0.0' | Out-Null
        $ast = [Management.Automation.Language.Parser]::ParseFile($out, [ref]$null, [ref]$null)
        $ast.ParamBlock.Parameters.Name.VariablePath.UserPath | Should -Be @('Config', 'Run', 'NoUI', 'Force', 'Reboot')
        $cfg = ConvertFrom-ZJsonHash (Get-ZResource 'config/app.json')
        $cfg.url | Should -Match '^https://'
    }
}

Describe 'Update check' {
    It 'does nothing without a repository' { Test-ZUpdate -Repo '' -Current '1.0.0' | Should -BeNullOrEmpty }
    It 'reports a newer release only' {
        Mock Invoke-RestMethod { [pscustomobject]@{ tag_name = 'v1.2.0'; html_url = 'https://example.invalid/r' } }
        (Test-ZUpdate -Repo 'o/zenith' -Current '1.1.0').Version | Should -Be '1.2.0'
        Test-ZUpdate -Repo 'o/zenith' -Current '1.2.0' | Should -BeNullOrEmpty
        Test-ZUpdate -Repo 'o/zenith' -Current '0.1.0-dev' | Should -Not -BeNullOrEmpty
    }
}

Describe 'Phase 6 pages' {
    BeforeAll {
        Import-ZLanguage 'fr'
        $null = New-ZMainWindow
    }
    It 'lists the presets' {
        Show-ZPage 'profiles'
        $script:ZTweaksPage.FindName('PresetList').Children.Count | Should -BeGreaterOrEqual 6
    }
    It 'loads a preset into the shared selection' {
        $script:ZSelection.Clear()
        Add-ZPresetToSelection (Get-ZPreset | Where-Object Id -EQ 'office')
        $script:ZSelection.Contains('ZT_ExplorerThisPC') | Should -BeTrue
        $script:ZSelection.Contains('APP_SumatraPDF') | Should -BeTrue
    }
    It 'shows the log and the settings' {
        Write-ZLog 'hello from the test'
        Show-ZPage 'log'
        $script:ZTweaksPage.FindName('LogBox').Text | Should -Match 'hello from the test'
        Show-ZPage 'settings'
        $script:ZTweaksPage.FindName('VersionText').Text | Should -Match '^Zenith Optimization'
    }
    It 'keeps the Basic / Advanced switch in step with the mode' {
        Set-ZMode 'advanced'
        $script:ZControls.ModeAdvanced.IsChecked | Should -BeTrue
        Set-ZMode 'basic'
        $script:ZControls.ModeBasic.IsChecked | Should -BeTrue
    }
}

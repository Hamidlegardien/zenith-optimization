BeforeAll { . "$PSScriptRoot/TestHelper.ps1" }
AfterAll { Remove-Item -LiteralPath $env:ZENITH_DATA -Recurse -Force -ErrorAction SilentlyContinue }

Describe 'OS detection' {
    It 'maps build <Build> to Windows <Major>' -ForEach @(
        @{ Build = 19045; Major = '10' }, @{ Build = 21999; Major = '10' },
        @{ Build = 22000; Major = '11' }, @{ Build = 26100; Major = '11' }
    ) {
        ConvertTo-ZOSMajor $Build | Should -Be $Major
    }
    It 'checks OS list and minimum build' {
        $os = [pscustomobject]@{ Major = '11'; Build = 22631 }
        Test-ZOSCompatible $os -OS '10', '11' -MinBuild 22621 | Should -BeTrue
        Test-ZOSCompatible $os -OS '11' -MinBuild 26100 | Should -BeFalse
        Test-ZOSCompatible $os -OS '10' | Should -BeFalse
    }
    It 'reads the current machine' {
        $info = Get-ZOSInfo
        $info.Build | Should -BeGreaterThan 10000
        $info.Major | Should -BeIn '10', '11'
    }
}

Describe 'I18n' {
    It 'picks <Expected> for culture <Culture>' -ForEach @(
        @{ Culture = 'fr-FR'; Expected = 'fr' }, @{ Culture = 'ar-SA'; Expected = 'ar' },
        @{ Culture = 'pt-BR'; Expected = 'pt-br' }, @{ Culture = 'ja-JP'; Expected = 'en' }
    ) {
        Get-ZDefaultLanguage -Available 'en', 'fr', 'ar', 'pt-br' -Culture $Culture | Should -Be $Expected
    }
    It 'falls back to English, then to the key' {
        Import-ZLanguage 'fr'
        $script:ZStrings.Remove('nav.home')
        Get-ZString 'nav.home' | Should -Be 'Home'
        Get-ZString 'no.such.key' | Should -Be 'no.such.key'
    }
    It 'falls back to English for an unknown language' {
        Import-ZLanguage 'xx'
        $script:ZLang | Should -Be 'en'
    }
    It 'flags Arabic as right-to-left only' {
        Import-ZLanguage 'ar'; Test-ZRtl | Should -BeTrue
        Import-ZLanguage 'fr'; Test-ZRtl | Should -BeFalse
    }
}

Describe 'Settings' {
    It 'round-trips a value and keeps others' {
        Set-ZSetting 'theme' 'Dark'
        Set-ZSetting 'language' 'ar'
        Get-ZSetting 'theme' | Should -Be 'Dark'
        Get-ZSetting 'language' | Should -Be 'ar'
        Get-ZSetting 'missing' 'default' | Should -Be 'default'
    }
}

Describe 'Elevation arguments' {
    It 'reruns a file' {
        Get-ZElevationArgument -ScriptPath 'C:\x\zenith.ps1' | Should -Match '-File "C:\\x\\zenith.ps1"'
    }
    It 'reruns the one-liner' {
        Get-ZElevationArgument -Url 'https://zenith.example.invalid' | Should -Match "irm 'https://zenith.example.invalid' \| iex"
    }
    It 'rejects a URL that could inject commands' {
        { Get-ZElevationArgument -Url "https://a.b/'; calc; '" } | Should -Throw
    }
}

Describe 'Registry backup and restore' {
    BeforeAll {
        $script:key = 'HKCU:\Software\ZenithTest'
        Remove-Item -LiteralPath $key -Recurse -Force -ErrorAction SilentlyContinue
        New-Item -Path $key -Force | Out-Null
        New-ItemProperty -LiteralPath $key -Name 'Dw' -PropertyType DWord -Value -1 | Out-Null
        New-ItemProperty -LiteralPath $key -Name 'Str' -PropertyType String -Value 'before' | Out-Null
        New-ItemProperty -LiteralPath $key -Name 'Bin' -PropertyType Binary -Value ([byte[]](1, 2, 3)) | Out-Null
        New-ItemProperty -LiteralPath $key -Name 'Multi' -PropertyType MultiString -Value @('a', 'b') | Out-Null
        $session = Start-ZSession
        foreach ($n in 'Dw', 'Str', 'Bin', 'Multi', 'New') { Backup-ZRegistryValue -Path $key -Name $n }
        # Second backup of the same value must not overwrite the original.
        Set-ItemProperty -LiteralPath $key -Name 'Str' -Value 'changed-once'
        Backup-ZRegistryValue -Path $key -Name 'Str'

        Set-ItemProperty -LiteralPath $key -Name 'Dw' -Value 5
        Set-ItemProperty -LiteralPath $key -Name 'Str' -Value 'after'
        Set-ItemProperty -LiteralPath $key -Name 'Bin' -Value ([byte[]](9))
        Remove-ItemProperty -LiteralPath $key -Name 'Multi'
        New-ItemProperty -LiteralPath $key -Name 'New' -PropertyType DWord -Value 1 | Out-Null

        $script:failed = Restore-ZBackup -File $session.File
        $script:props = Get-ItemProperty -LiteralPath $key
    }
    AfterAll { Remove-Item -LiteralPath $script:key -Recurse -Force -ErrorAction SilentlyContinue }

    It 'reports no failure' { $failed | Should -Be 0 }
    It 'restores a DWord, including 0xFFFFFFFF' { (Get-Item -LiteralPath $key).GetValue('Dw') | Should -Be -1 }
    It 'restores the true original string' { $props.Str | Should -Be 'before' }
    It 'restores binary data' { $props.Bin | Should -Be @(1, 2, 3) }
    It 'recreates a deleted multi-string' { $props.Multi | Should -Be @('a', 'b') }
    It 'removes a value that did not exist' { $props.PSObject.Properties['New'] | Should -BeNullOrEmpty }
}

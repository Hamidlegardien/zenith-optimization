BeforeAll {
    . "$PSScriptRoot/TestHelper.ps1"
    Import-ZLanguage 'en'
    $script:en = ConvertFrom-ZJsonHash (Get-ZResource 'config/lang/en.json')
    $script:pro = Get-ZOfficeProduct | Where-Object id -EQ 'O365ProPlusRetail'
}
AfterAll { Remove-Item -LiteralPath $env:ZENITH_DATA -Recurse -Force -ErrorAction SilentlyContinue }

Describe 'Office catalogues' {
    It 'lists the 8 products of the plan, well formed' {
        $products = @(Get-ZOfficeProduct)
        $products.Count | Should -Be 8
        foreach ($p in $products) {
            @($p.apps).Count | Should -BeGreaterThan 0
            @($p.platforms | Where-Object { $_ -notin 'x64', 'x86' }) | Should -BeNullOrEmpty
            @($p.channels | Where-Object { $_ -notin 'Current', 'MonthlyEnterprise', 'SemiAnnual' }) | Should -BeNullOrEmpty
            $en.ContainsKey($p.licenseNote) | Should -BeTrue
        }
    }
    It 'has the 43 Office languages with unique codes' {
        $codes = @(Get-ZOfficeLanguage).code
        $codes.Count | Should -Be 43
        ($codes | Sort-Object -Unique).Count | Should -Be $codes.Count
        $codes | Where-Object { $_ -notmatch '^[a-z]{2}(-latn)?-[a-z]{2}$' } | Should -BeNullOrEmpty
    }
    It 'picks <Expected> for Windows in <Culture>' -ForEach @(
        @{ Culture = 'fr-FR'; Expected = 'fr-fr' }, @{ Culture = 'fr-CH'; Expected = 'fr-fr' },
        @{ Culture = 'ar-EG'; Expected = 'ar-sa' }, @{ Culture = 'xx-YY'; Expected = 'en-us' }
    ) { Get-ZDefaultOfficeLanguage $Culture | Should -Be $Expected }
}

Describe 'ODT configuration.xml' {
    It 'builds a valid custom configuration' {
        $x = [xml](New-ZOdtXml -Product $pro -Arch x64 -Languages 'fr-fr', 'en-us' -Channel MonthlyEnterprise -Exclude 'Access', 'Publisher' -RemoveMSI -AutoUpdate $false -CloseApps)
        $x.Configuration.Add.OfficeClientEdition | Should -Be '64'
        $x.Configuration.Add.Channel | Should -Be 'MonthlyEnterprise'
        $x.Configuration.Add.Product.ID | Should -Be 'O365ProPlusRetail'
        @($x.Configuration.Add.Product.Language.ID) | Should -Be @('fr-fr', 'en-us')
        @($x.Configuration.Add.Product.ExcludeApp.ID) | Should -Be @('Access', 'Publisher')
        $x.Configuration.SelectSingleNode('RemoveMSI') | Should -Not -BeNullOrEmpty
        $x.Configuration.Updates.Enabled | Should -Be 'FALSE'
        $x.Configuration.Display.AcceptEULA | Should -Be 'TRUE'
        $x.Configuration.Property.Name | Should -Be 'FORCEAPPSHUTDOWN'
    }
    It 'uses 32-bit and MatchOS with a fallback' {
        $x = [xml](New-ZOdtXml -Product $pro -Arch x86 -Languages 'MatchOS')
        $x.Configuration.Add.OfficeClientEdition | Should -Be '32'
        $x.Configuration.Add.Product.Language.Fallback | Should -Be 'en-us'
    }
    It 'only uses elements Office Deployment Tool knows' {
        $x = [xml](New-ZOdtXml -Product $pro -Languages 'en-us' -RemoveMSI -CloseApps)
        @($x.Configuration.ChildNodes | ForEach-Object LocalName | Where-Object { $_ -notin 'Add', 'RemoveMSI', 'Updates', 'Display', 'Property' }) | Should -BeNullOrEmpty
    }
    It 'rejects <Case>' -ForEach @(
        @{ Case = 'an unknown language'; Params = @{ Languages = 'xx-xx' } }
        @{ Case = 'a channel the product does not have'; Params = @{ Languages = 'en-us'; Channel = 'Beta' } }
        @{ Case = 'an app the product does not include'; Params = @{ Languages = 'en-us'; Exclude = 'Visio' } }
    ) {
        { New-ZOdtXml -Product $pro @Params } | Should -Throw
    }
    It 'rejects excluding an app ODT cannot exclude' {
        $project = Get-ZOfficeProduct | Where-Object id -EQ 'ProjectProRetail'
        { New-ZOdtXml -Product $project -Languages 'en-us' -Exclude 'Project' } | Should -Throw
    }
    It 'builds the uninstall configuration' {
        ([xml](New-ZOdtRemoveXml)).Configuration.Remove.All | Should -Be 'TRUE'
    }
}

Describe 'Official download URLs' {
    It 'builds the Click-to-Run bootstrapper URL of the plan' {
        Get-ZOfficeQuickUrl 'O365ProPlusRetail' 'x64' 'fr-fr' |
            Should -Be 'https://c2rsetup.officeapps.live.com/c2r/download.aspx?ProductreleaseID=O365ProPlusRetail&platform=x64&language=fr-fr&version=O16GA'
    }
    It 'builds the offline image URL of the plan' {
        Get-ZOfficeImageUrl 'O365ProPlusRetail' 'fr-fr' |
            Should -Be 'https://officecdn.microsoft.com/db/492350f6-3a01-4f97-b9c0-c7c6ddf67d60/media/fr-fr/O365ProPlusRetail.img'
    }
}

Describe 'Signed downloads' {
    BeforeAll { $script:target = Join-Path $env:ZENITH_DATA 'dl.exe' }
    It 'keeps a file signed by Microsoft' {
        Mock Invoke-WebRequest { Copy-Item "$env:SystemRoot\System32\notepad.exe" $OutFile }
        { Save-ZSignedDownload 'https://example.invalid/a.exe' $target } | Should -Not -Throw
        Test-Path $target | Should -BeTrue
    }
    It 'deletes and refuses an unsigned file' {
        Mock Invoke-WebRequest { Set-Content -LiteralPath $OutFile -Value 'not signed' }
        { Save-ZSignedDownload 'https://example.invalid/a.exe' $target } | Should -Throw '*Signature*'
        Test-Path $target | Should -BeFalse
    }
}

Describe 'Windows features' {
    It 'has translated, well formed entries' {
        foreach ($f in Get-ZFeature) {
            $f.id | Should -Match '^FT_\w+$'
            @($f.features).Count | Should -BeGreaterThan 0
            foreach ($k in @($f.title, $f.description, $f.warning) | Where-Object { $_ }) { $en.ContainsKey($k) | Should -BeTrue -Because $k }
        }
    }
    It 'reads Enabled, Disabled and Unavailable' {
        Mock Get-WindowsOptionalFeature {
            switch ($FeatureName) {
                'Microsoft-Windows-Subsystem-Linux' { [pscustomobject]@{ State = 'Enabled' } }
                'VirtualMachinePlatform' { [pscustomobject]@{ State = 'Enabled' } }
                'TelnetClient' { [pscustomobject]@{ State = 'Disabled' } }
                default { $null }
            }
        }
        $s = @{}
        Get-ZFeatureState | ForEach-Object { $s[$_.Id] = $_.State }
        $s['FT_WSL'] | Should -Be 'Enabled'
        $s['FT_Telnet'] | Should -Be 'Disabled'
        $s['FT_HyperV'] | Should -Be 'Unavailable'
    }
}

Describe 'Cleanup safety' {
    BeforeAll {
        $script:root = Join-Path $env:ZENITH_DATA 'clean'
        $script:outside = Join-Path $env:ZENITH_DATA 'precious'
        New-Item -ItemType Directory -Path "$root\sub", $outside -Force | Out-Null
        Set-Content "$root\a.tmp" 'x'
        Set-Content "$root\sub\b.tmp" 'x'
        Set-Content "$outside\keep.txt" 'precious'
        cmd /c mklink /J "$root\link" "$outside" | Out-Null
    }
    It 'never follows a junction' {
        (Get-ZTreeFile $root).Name | Sort-Object | Should -Be @('a.tmp', 'b.tmp')
    }
    It 'deletes only what is inside, and keeps what the junction points to' {
        Remove-ZTreeFile $root | Should -BeGreaterThan 0
        Test-Path "$root\a.tmp" | Should -BeFalse
        Test-Path "$outside\keep.txt" | Should -BeTrue
    }
    It 'respects the age filter' {
        Set-Content "$root\new.log" 'x'
        @(Get-ZTreeFile $root '*.log' 7).Count | Should -Be 0
    }
}

Describe 'Licence' {
    It 'checks the product key format' {
        Test-ZProductKey 'ABCDE-12345-FGHIJ-67890-KLMNO' | Should -BeTrue
        Test-ZProductKey 'ABCDE-12345' | Should -BeFalse
        Test-ZProductKey 'ABCDE-12345-FGHIJ-67890-KLMN!' | Should -BeFalse
    }
    It 'maps licence states' {
        Get-ZLicenseStatusKey 1 | Should -Be 'license.status.activated'
        Get-ZLicenseStatusKey 0 | Should -Be 'license.status.unlicensed'
        Get-ZLicenseStatusKey 5 | Should -Be 'license.status.grace'
    }
    It 'never calls slmgr with a malformed key' {
        Mock cscript.exe { }
        { Install-ZProductKey 'not-a-key' } | Should -Throw
        Should -Invoke cscript.exe -Times 0
    }
}

Describe 'Phase 5 pages' {
    BeforeAll {
        Import-ZLanguage 'fr'
        $script:ZFeatureStates = @{ FT_WSL = 'Enabled'; FT_Telnet = 'Disabled' }
        $script:ZLicense = [pscustomobject]@{ Edition = 'Professional'; Channel = 'Retail'; Status = 1; PartialKey = 'ABCDE'; HasOemKey = $true; OemKeyMask = 'XXXXX-XXXXX-XXXXX-XXXXX-12345' }
        $null = New-ZMainWindow
    }
    It 'shows every Office product and switches between quick and custom' {
        Show-ZPage 'office'
        $script:ZTweaksPage.FindName('ProductList').Children.Count | Should -Be 8
        $script:ZTweaksPage.FindName('ModeOdt').IsChecked = $true
        $script:ZTweaksPage.FindName('OdtPanel').Visibility | Should -Be 'Visible'
        ([xml](Get-ZOfficeXml)).Configuration.Add.Product.ID | Should -Be 'O365ProPlusRetail'
        $script:ZTweaksPage.FindName('ModeQuick').IsChecked = $true
        $script:ZTweaksPage.FindName('OdtPanel').Visibility | Should -Be 'Collapsed'
    }
    It 'lists Windows features with their state' {
        Show-ZPage 'features'
        $rows = @($script:ZTweaksPage.FindName('FeatureList').Children)
        $rows.Count | Should -Be @(Get-ZFeature).Count
        ($rows | Where-Object Tag -EQ 'FT_WSL').IsChecked | Should -BeTrue
        ($rows | Where-Object Tag -EQ 'FT_HyperV').IsEnabled | Should -BeFalse
    }
    It 'shows tools and the licence status' {
        Show-ZPage 'tools'
        $script:ZTweaksPage.FindName('LicenseStatus').Text | Should -Be (Get-ZString 'license.status.activated')
        $script:ZTweaksPage.FindName('OemKeyButton').Visibility | Should -Be 'Visible'
        $script:ZTweaksPage.FindName('CleanList').Children.Count | Should -BeGreaterThan 5
    }
}

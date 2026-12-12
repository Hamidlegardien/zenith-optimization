# Office from Microsoft's own servers only: Click-to-Run bootstrapper (quick) or Office Deployment Tool (custom).
# No activation code of any kind: the user signs in or types their own key after installing.
# Runspace-safe: no script-scope variables are read here.

function Get-ZOfficeProduct { @(Get-ZResource 'config/office.json' | ConvertFrom-Json | ForEach-Object { $_ }) }
function Get-ZOfficeLanguage { @(Get-ZResource 'config/office-languages.json' | ConvertFrom-Json | ForEach-Object { $_ }) }

function Get-ZOfficeExcludable {
    # The only IDs ODT accepts in <ExcludeApp>.
    'Access', 'Excel', 'Groove', 'Lync', 'OneDrive', 'OneNote', 'Outlook', 'PowerPoint', 'Publisher', 'Teams', 'Word'
}

function Get-ZDefaultOfficeLanguage {
    # Windows display language if Office has it (fr-ch -> fr-fr), else en-us.
    param([string]$Culture = (Get-UICulture).Name)
    $codes = @(Get-ZOfficeLanguage).code
    $c = $Culture.ToLower()
    if ($codes -contains $c) { return $c }
    $same = @($codes | Where-Object { $_.Split('-')[0] -eq $c.Split('-')[0] })
    if ($same) { return $same[0] }
    'en-us'
}

function New-ZOdtXml {
    # configuration.xml for setup.exe /configure. Every value is checked against office.json first.
    param(
        [Parameter(Mandatory)]$Product,
        [ValidateSet('x64', 'x86')][string]$Arch = 'x64',
        [Parameter(Mandatory)][string[]]$Languages,
        [string]$Channel = 'Current',
        [string[]]$Exclude = @(),
        [switch]$RemoveMSI,
        [bool]$AutoUpdate = $true,
        [switch]$CloseApps
    )
    $known = @(Get-ZOfficeLanguage).code + 'MatchOS'
    foreach ($l in $Languages) { if ($known -notcontains $l) { throw "Unknown Office language: $l" } }
    if ($Product.channels -notcontains $Channel) { throw "Channel $Channel is not available for $($Product.id)" }
    foreach ($e in $Exclude) {
        if ($Product.apps -notcontains $e) { throw "$e is not part of $($Product.id)" }
        if ((Get-ZOfficeExcludable) -notcontains $e) { throw "$e cannot be excluded" }
    }
    if ($Product.platforms -notcontains $Arch) { throw "$Arch is not available for $($Product.id)" }

    $doc = [xml]'<Configuration/>'
    $root = $doc.DocumentElement
    function Add-El($Parent, $Name, [hashtable]$Attr = @{}) {
        $el = $doc.CreateElement($Name)
        foreach ($k in $Attr.Keys) { $el.SetAttribute($k, $Attr[$k]) }
        [void]$Parent.AppendChild($el)
        $el
    }
    $add = Add-El $root 'Add' @{ OfficeClientEdition = $(if ($Arch -eq 'x64') { '64' } else { '32' }); Channel = $Channel }
    $prod = Add-El $add 'Product' @{ ID = $Product.id }
    foreach ($l in $Languages) {
        # MatchOS needs a fallback in case Windows' language is not an Office language.
        if ($l -eq 'MatchOS') { $null = Add-El $prod 'Language' @{ ID = 'MatchOS'; Fallback = 'en-us' } }
        else { $null = Add-El $prod 'Language' @{ ID = $l } }
    }
    foreach ($e in $Exclude) { $null = Add-El $prod 'ExcludeApp' @{ ID = $e } }
    if ($RemoveMSI) { $null = Add-El $root 'RemoveMSI' }
    $null = Add-El $root 'Updates' @{ Enabled = $(if ($AutoUpdate) { 'TRUE' } else { 'FALSE' }) }
    $null = Add-El $root 'Display' @{ Level = 'Full'; AcceptEULA = 'TRUE' }
    if ($CloseApps) { $null = Add-El $root 'Property' @{ Name = 'FORCEAPPSHUTDOWN'; Value = 'TRUE' } }
    ConvertTo-ZXmlText $doc
}

function New-ZOdtRemoveXml {
    $doc = [xml]'<Configuration><Remove All="TRUE"/><Display Level="Full" AcceptEULA="TRUE"/><Property Name="FORCEAPPSHUTDOWN" Value="TRUE"/></Configuration>'
    ConvertTo-ZXmlText $doc
}

function ConvertTo-ZXmlText {
    param([Parameter(Mandatory)][xml]$Document)
    $settings = [Xml.XmlWriterSettings]::new()
    $settings.Indent = $true
    $settings.OmitXmlDeclaration = $true
    $sw = [IO.StringWriter]::new()
    $w = [Xml.XmlWriter]::Create($sw, $settings)
    $Document.Save($w)
    $w.Dispose()
    $sw.ToString()
}

function Get-ZOfficeQuickUrl {
    param([Parameter(Mandatory)][string]$ProductId, [Parameter(Mandatory)][string]$Arch, [Parameter(Mandatory)][string]$Language)
    'https://c2rsetup.officeapps.live.com/c2r/download.aspx?ProductreleaseID={0}&platform={1}&language={2}&version=O16GA' -f
    [uri]::EscapeDataString($ProductId), [uri]::EscapeDataString($Arch), [uri]::EscapeDataString($Language)
}

function Get-ZOfficeImageUrl {
    param([Parameter(Mandatory)][string]$ProductId, [Parameter(Mandatory)][string]$Language)
    'https://officecdn.microsoft.com/db/492350f6-3a01-4f97-b9c0-c7c6ddf67d60/media/{0}/{1}.img' -f
    [uri]::EscapeDataString($Language), [uri]::EscapeDataString($ProductId)
}

function Test-ZUrl {
    # HEAD request: does this download exist? (images are not available for every language)
    param([Parameter(Mandatory)][string]$Url)
    try {
        [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
        $req = [Net.HttpWebRequest]::Create($Url)
        $req.Method = 'HEAD'
        $req.Timeout = 10000
        $resp = $req.GetResponse()
        $ok = [int]$resp.StatusCode -eq 200
        $resp.Dispose()
        $ok
    }
    catch { $false }
}

function Save-ZSignedDownload {
    # Downloads an installer and refuses it unless Authenticode says "signed by Microsoft Corporation".
    param([Parameter(Mandatory)][string]$Url, [Parameter(Mandatory)][string]$Path)
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    $ProgressPreference = 'SilentlyContinue'
    Invoke-WebRequest -Uri $Url -OutFile $Path -UseBasicParsing -ErrorAction Stop
    $sig = Get-AuthenticodeSignature -FilePath $Path
    if ($sig.Status -ne 'Valid' -or $sig.SignerCertificate.Subject -notmatch 'O=Microsoft Corporation') {
        Remove-Item -LiteralPath $Path -Force -ErrorAction SilentlyContinue
        throw "Signature check failed for $Url ($($sig.Status))"
    }
    Write-ZLog "Downloaded and verified $Url"
}

function Get-ZOfficeWorkDir {
    $d = Join-Path (Get-ZDataDir) 'office'
    New-Item -ItemType Directory -Path $d -Force | Out-Null
    $d
}

function Stop-ZOfficeApp {
    Stop-Process -Name WINWORD, EXCEL, POWERPNT, OUTLOOK, ONENOTE, MSACCESS, MSPUB, lync, VISIO, WINPROJ -Force -ErrorAction SilentlyContinue
}

function Install-ZOffice {
    # quick: Microsoft's bootstrapper, extra languages as language packs. odt / remove: setup.exe /configure.
    # Returns $true when every installer exited with 0.
    param(
        [Parameter(Mandatory)][ValidateSet('quick', 'odt', 'remove')][string]$Mode,
        [string]$ProductId, [string]$Arch = 'x64', [string[]]$Languages = @(), [string]$Xml,
        [switch]$CloseApps, [switch]$Shortcuts, [hashtable]$Sync = @{}
    )
    $dir = Get-ZOfficeWorkDir
    if ($CloseApps -or $Mode -eq 'remove') { Stop-ZOfficeApp }
    $ok = $true
    if ($Mode -eq 'quick') {
        for ($i = 0; $i -lt $Languages.Count; $i++) {
            $id = if ($i -eq 0) { $ProductId } else { 'LanguagePack' }
            $exe = Join-Path $dir "c2r-$id-$($Languages[$i]).exe"
            $Sync.Status = (Get-ZString 'office.downloading') -f $Languages[$i]
            Save-ZSignedDownload (Get-ZOfficeQuickUrl $id $Arch $Languages[$i]) $exe
            $Sync.Status = (Get-ZString 'office.installing') -f $Languages[$i]
            $p = Start-Process -FilePath $exe -Wait -PassThru
            Write-ZLog "Office bootstrapper $id/$($Languages[$i]) exited with $($p.ExitCode)"
            if ($p.ExitCode -ne 0) { $ok = $false }
        }
    }
    else {
        $setup = Join-Path $dir 'setup.exe'
        $Sync.Status = Get-ZString 'office.downloadingOdt'
        Save-ZSignedDownload 'https://officecdn.microsoft.com/pr/wsus/setup.exe' $setup
        if ($Mode -eq 'remove') { $Xml = New-ZOdtRemoveXml }
        $null = [xml]$Xml  # never hand a broken file to setup.exe
        $cfg = Join-Path $dir $(if ($Mode -eq 'remove') { 'remove.xml' } else { 'configuration.xml' })
        [IO.File]::WriteAllText($cfg, $Xml, [Text.UTF8Encoding]::new($false))
        $Sync.Status = Get-ZString $(if ($Mode -eq 'remove') { 'office.removing' } else { 'office.installingOdt' })
        $p = Start-Process -FilePath $setup -ArgumentList '/configure', "`"$cfg`"" -Wait -PassThru
        Write-ZLog "Office setup /configure ($Mode) exited with $($p.ExitCode)"
        $ok = $p.ExitCode -eq 0
    }
    if ($ok -and $Shortcuts -and $Mode -ne 'remove') { New-ZOfficeShortcut }
    $Sync.Percent = 100
    $ok
}

function New-ZOfficeShortcut {
    # ODT has no desktop shortcut option: add them on the public desktop for the main apps.
    $root = @("$env:ProgramFiles\Microsoft Office\root\Office16", "${env:ProgramFiles(x86)}\Microsoft Office\root\Office16") |
        Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
    if (-not $root) { return }
    $desktop = [Environment]::GetFolderPath('CommonDesktopDirectory')
    $shell = New-Object -ComObject WScript.Shell
    foreach ($app in @{ Word = 'WINWORD.EXE'; Excel = 'EXCEL.EXE'; PowerPoint = 'POWERPNT.EXE'; Outlook = 'OUTLOOK.EXE' }.GetEnumerator()) {
        $exe = Join-Path $root $app.Value
        if (-not (Test-Path -LiteralPath $exe)) { continue }
        $lnk = $shell.CreateShortcut((Join-Path $desktop "$($app.Key).lnk"))
        $lnk.TargetPath = $exe
        $lnk.Save()
    }
}

function Save-ZOfficeImage {
    # Offline .img (several GB) with BITS, which survives network hiccups.
    param([Parameter(Mandatory)][string]$Url, [Parameter(Mandatory)][string]$Path, [hashtable]$Sync = @{})
    if (-not (Test-ZUrl $Url)) { throw (Get-ZString 'office.noImage') }
    $Sync.Status = Get-ZString 'office.downloadingImage'
    Start-BitsTransfer -Source $Url -Destination $Path -DisplayName 'Zenith Office image' -ErrorAction Stop
    Write-ZLog "Office image saved to $Path"
    $Sync.Percent = 100
    $true
}

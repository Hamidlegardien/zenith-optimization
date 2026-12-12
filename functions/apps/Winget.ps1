# winget first, Chocolatey only as a fallback the user agreed to (it is installed on demand).

function Test-ZWingetSuccess {
    # 0, already installed, no newer version, success + reboot needed.
    param([int]$Code)
    $Code -in 0, -1978335135, -1978335189, 3010, 1641
}

function Test-ZWinget { [bool](Get-Command winget -ErrorAction SilentlyContinue) }

function Get-ZInstalledPackageId {
    # "winget export" gives JSON of every package winget recognises: sturdier than parsing "winget list" columns.
    param([hashtable]$Sync = @{})
    if (-not (Test-ZWinget)) { return @() }
    $Sync.Status = Get-ZString 'apps.scanning'
    $file = Join-Path ([IO.Path]::GetTempPath()) ('zenith-export-{0}.json' -f [guid]::NewGuid())
    try {
        & winget export -o $file --accept-source-agreements --disable-interactivity 2>&1 | Out-Null
        if (-not (Test-Path -LiteralPath $file)) { return @() }
        $json = Get-Content -LiteralPath $file -Raw -Encoding UTF8 | ConvertFrom-Json
        @($json.Sources | ForEach-Object { $_.Packages } | ForEach-Object { $_.PackageIdentifier })
    }
    finally { Remove-Item -LiteralPath $file -ErrorAction SilentlyContinue }
}

function Invoke-ZWinget {
    # Returns $true on success. Output tail goes to the log.
    param(
        [Parameter(Mandatory)][ValidateSet('install', 'upgrade', 'uninstall')][string]$Action,
        [Parameter(Mandatory)][string]$Id,
        [string]$Source = 'winget'
    )
    $wingetArgs = @($Action, '--id', $Id, '--exact', '--source', $Source, '--silent', '--accept-source-agreements', '--disable-interactivity')
    if ($Action -ne 'uninstall') { $wingetArgs += '--accept-package-agreements' }
    $out = & winget @wingetArgs 2>&1 | Out-String
    $code = $LASTEXITCODE
    $tail = ($out -split "`r?`n" | Where-Object { $_.Trim() } | Select-Object -Last 3) -join ' | '
    $ok = Test-ZWingetSuccess $code
    Write-ZLog "winget $Action $Id -> $code ($tail)" -Level $(if ($ok) { 'INFO' } else { 'WARN' })
    $ok
}

function Get-ZChocoPath {
    $p = Join-Path $env:ProgramData 'chocolatey\bin\choco.exe'
    if (Test-Path -LiteralPath $p) { return $p }
    (Get-Command choco -ErrorAction SilentlyContinue).Source
}

function Install-ZChocolatey {
    # Official install script from chocolatey.org; only called after the user said yes.
    Write-ZLog 'Installing Chocolatey'
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    $script = (New-Object Net.WebClient).DownloadString('https://community.chocolatey.org/install.ps1')
    & ([scriptblock]::Create($script)) | Out-Null
    if (-not (Get-ZChocoPath)) { throw 'Chocolatey installation failed' }
}

function Invoke-ZChoco {
    param(
        [Parameter(Mandatory)][ValidateSet('install', 'upgrade', 'uninstall')][string]$Action,
        [Parameter(Mandatory)][string]$Id
    )
    if (-not (Get-ZChocoPath)) { Install-ZChocolatey }
    $out = & (Get-ZChocoPath) $Action $Id -y --no-progress 2>&1 | Out-String
    $code = $LASTEXITCODE
    Write-ZLog "choco $Action $Id -> $code ($(($out -split "`r?`n" | Where-Object { $_.Trim() } | Select-Object -Last 2) -join ' | '))"
    $code -in 0, 1641, 3010
}

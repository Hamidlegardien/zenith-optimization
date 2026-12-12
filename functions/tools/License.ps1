# Windows licence: read-only status and the official ways to activate with the user's own key.
# No bypass of any kind (no KMS emulator, MAS, HWID, Ohook). Keys are never written to the log or to disk.

function Get-ZLicenseInfo {
    $win = Get-CimInstance -ClassName SoftwareLicensingProduct -Filter "ApplicationID='55c92734-d682-4d71-983e-d6ec3f16059f' AND PartialProductKey IS NOT NULL" -ErrorAction SilentlyContinue |
        Select-Object -First 1
    $oem = (Get-CimInstance -ClassName SoftwareLicensingService -ErrorAction SilentlyContinue).OA3xOriginalProductKey
    [pscustomobject]@{
        Edition    = (Get-ZCurrentOS).Edition
        Channel    = if ($win) { [string]$win.ProductKeyChannel } else { '' }
        Status     = if ($win) { [int]$win.LicenseStatus } else { -1 }   # 1 = activated
        PartialKey = if ($win) { [string]$win.PartialProductKey } else { '' }
        HasOemKey  = [bool]$oem
        OemKeyMask = if ($oem) { 'XXXXX-XXXXX-XXXXX-XXXXX-' + $oem.Substring($oem.Length - 5) } else { '' }
    }
}

function Get-ZLicenseStatusKey {
    # SoftwareLicensingProduct.LicenseStatus -> translation key.
    param([int]$Status)
    switch ($Status) { 1 { 'license.status.activated' } 0 { 'license.status.unlicensed' } -1 { 'license.status.unknown' } default { 'license.status.grace' } }
}

function Test-ZProductKey {
    param([string]$Key)
    $Key -match '^[A-Za-z0-9]{5}(-[A-Za-z0-9]{5}){4}$'
}

function Install-ZProductKey {
    # slmgr /ipk then /ato with a key the user typed (or the OEM key from the BIOS). Returns $true if activated.
    param([Parameter(Mandatory)][string]$Key)
    if (-not (Test-ZProductKey $Key)) { throw (Get-ZString 'license.badKey') }
    $slmgr = Join-Path $env:SystemRoot 'System32\slmgr.vbs'
    $out = & cscript.exe //nologo $slmgr /ipk $Key.ToUpper() 2>&1 | Out-String
    if ($LASTEXITCODE -ne 0) { throw $out.Trim() }
    $out = & cscript.exe //nologo $slmgr /ato 2>&1 | Out-String
    Write-ZLog "Product key installed (ending $($Key.Substring($Key.Length - 5))), activation exit code $LASTEXITCODE"
    if ($LASTEXITCODE -ne 0) { throw $out.Trim() }
    $true
}

function Get-ZOemKey {
    # Full OEM key, only to hand to Install-ZProductKey; never displayed or logged.
    (Get-CimInstance -ClassName SoftwareLicensingService -ErrorAction SilentlyContinue).OA3xOriginalProductKey
}

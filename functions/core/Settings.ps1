function Get-ZDataDir {
    # ZENITH_DATA lets tests use a throwaway folder.
    $dir = if ($env:ZENITH_DATA) { $env:ZENITH_DATA } else { Join-Path $env:LOCALAPPDATA 'Zenith' }
    if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    $dir
}

function Get-ZSettingsObject {
    $file = Join-Path (Get-ZDataDir) 'settings.json'
    if (Test-Path -LiteralPath $file) {
        try { return (Get-Content -LiteralPath $file -Raw -Encoding UTF8 | ConvertFrom-Json) }
        catch { Write-ZLog "settings.json unreadable, using defaults: $_" -Level WARN }
    }
    [pscustomobject]@{}
}

function Get-ZSetting {
    param([Parameter(Mandatory)][string]$Name, $Default = $null)
    $s = Get-ZSettingsObject
    if ($s.PSObject.Properties[$Name]) { $s.$Name } else { $Default }
}

function Set-ZSetting {
    param([Parameter(Mandatory)][string]$Name, $Value)
    $s = Get-ZSettingsObject
    $s | Add-Member -NotePropertyName $Name -NotePropertyValue $Value -Force
    $s | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath (Join-Path (Get-ZDataDir) 'settings.json') -Encoding UTF8
}

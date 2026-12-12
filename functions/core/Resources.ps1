# Resources (XAML, JSON) come from $script:ZEmbedded in the compiled zenith.ps1, or from disk in dev mode.

function Get-ZResource {
    param(
        [Parameter(Mandatory)][string]$Path,
        [switch]$Optional
    )
    if ($script:ZEmbedded -and $script:ZEmbedded.ContainsKey($Path)) {
        return [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($script:ZEmbedded[$Path]))
    }
    $full = Join-Path $script:ZRoot $Path
    if (Test-Path -LiteralPath $full) { return [IO.File]::ReadAllText($full, [Text.Encoding]::UTF8) }
    if ($Optional) { return $null }
    throw "Resource not found: $Path"
}

function Get-ZResourceList {
    param([Parameter(Mandatory)][string]$Prefix)
    if ($script:ZEmbedded) {
        return @($script:ZEmbedded.Keys | Where-Object { $_.StartsWith($Prefix) } | Sort-Object)
    }
    $dir = Join-Path $script:ZRoot $Prefix
    if (-not (Test-Path -LiteralPath $dir)) { return @() }
    @(Get-ChildItem -LiteralPath $dir -File | Sort-Object Name | ForEach-Object { $Prefix + $_.Name })
}

function ConvertFrom-ZJsonHash {
    # Flat JSON object -> hashtable (PS 5.1 has no -AsHashtable).
    param([Parameter(Mandatory)][string]$Json)
    $h = @{}
    ($Json | ConvertFrom-Json).PSObject.Properties | ForEach-Object { $h[$_.Name] = $_.Value }
    $h
}

# Lists missing / extra / empty keys of every config/lang/*.json against en.json.
# Exit code 1 if a fully supported language (fr, en, ar) is incomplete; other languages are reported as beta.
param([string[]]$Required = @('en', 'fr', 'ar'))
$root = Split-Path -Parent $PSScriptRoot
. (Join-Path $root 'functions/core/Resources.ps1')

$read = { param($p) ConvertFrom-ZJsonHash ([IO.File]::ReadAllText($p, [Text.Encoding]::UTF8)) }
$langDir = Join-Path $root 'config/lang'
$en = & $read (Join-Path $langDir 'en.json')
$failed = $false

foreach ($file in Get-ChildItem -LiteralPath $langDir -Filter *.json | Sort-Object Name) {
    $code = $file.BaseName
    $t = & $read $file.FullName
    $missing = @($en.Keys | Where-Object { -not $t.ContainsKey($_) } | Sort-Object)
    $empty = @($t.Keys | Where-Object { [string]::IsNullOrWhiteSpace($t[$_]) } | Sort-Object)
    $extra = @($t.Keys | Where-Object { -not $en.ContainsKey($_) } | Sort-Object)
    $status = if ($missing.Count + $empty.Count -eq 0) { 'OK' } elseif ($code -in $Required) { 'FAIL' } else { 'BETA' }
    if ($status -eq 'FAIL') { $failed = $true }
    Write-Output ("[{0}] {1}: {2} missing, {3} empty, {4} unknown" -f $status, $code, $missing.Count, $empty.Count, $extra.Count)
    $missing | ForEach-Object { Write-Output "    missing: $_" }
    $empty | ForEach-Object { Write-Output "    empty:   $_" }
    $extra | ForEach-Object { Write-Output "    unknown: $_" }
}
exit [int]$failed

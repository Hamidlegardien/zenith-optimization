# Dev launcher: runs Zenith straight from the sources, no compile step.
$script:ZRoot = Split-Path -Parent $PSScriptRoot
$script:ZEntryPath = $PSCommandPath
$script:ZVersion = 'dev'
foreach ($file in Get-ChildItem -LiteralPath (Join-Path $script:ZRoot 'functions') -Recurse -Filter *.ps1 | Sort-Object FullName) {
    . $file.FullName
}
. (Join-Path $PSScriptRoot 'main.ps1')

# Dev launcher: runs Zenith straight from the sources, no compile step. Same CLI as zenith.ps1.
# The parameters are read by scripts/main.ps1, dot-sourced below.
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSReviewUnusedParameter', '')]
param([string]$Config, [switch]$Run, [switch]$NoUI, [switch]$Force, [switch]$Reboot)
$script:ZRoot = Split-Path -Parent $PSScriptRoot
$script:ZEntryPath = $PSCommandPath
$script:ZVersion = 'dev'
foreach ($file in Get-ChildItem -LiteralPath (Join-Path $script:ZRoot 'functions') -Recurse -Filter *.ps1 | Sort-Object FullName) {
    . $file.FullName
}
. (Join-Path $PSScriptRoot 'main.ps1')

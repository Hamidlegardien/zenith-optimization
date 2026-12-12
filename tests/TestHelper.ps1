# Dot-sourced by every test file: loads the sources like scripts/start.ps1 does, with a throwaway data folder.
$script:ZRoot = Split-Path -Parent $PSScriptRoot
$env:ZENITH_DATA = Join-Path ([IO.Path]::GetTempPath()) ("zenith-test-" + [guid]::NewGuid())
New-Item -ItemType Directory -Path $env:ZENITH_DATA -Force | Out-Null
foreach ($file in Get-ChildItem -LiteralPath (Join-Path $script:ZRoot 'functions') -Recurse -Filter *.ps1 | Sort-Object FullName) {
    . $file.FullName
}

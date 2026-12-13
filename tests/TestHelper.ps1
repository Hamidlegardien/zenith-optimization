# Dot-sourced by every test file: loads the sources like scripts/start.ps1 does, with a throwaway data folder.
$script:ZRoot = Split-Path -Parent $PSScriptRoot
$env:ZENITH_DATA = Join-Path ([IO.Path]::GetTempPath()) ("zenith-test-" + [guid]::NewGuid())
New-Item -ItemType Directory -Path $env:ZENITH_DATA -Force | Out-Null
foreach ($file in Get-ChildItem -LiteralPath (Join-Path $script:ZRoot 'functions') -Recurse -Filter *.ps1 | Sort-Object FullName) {
    . $file.FullName
}
# Sample dashboard: opening Home in a test must not start a background job (no dispatcher loop runs in tests).
$script:ZDashboard = [pscustomobject]@{ Windows = 'Windows 11 Pro'; Cpu = 'CPU'; Gpu = 'GPU'; Ram = '16 GB'; Disks = 'SSD'; SystemFree = '1 / 2 GB'
    Tpm = '2.0'; SecureBoot = $true; Uptime = [TimeSpan]::FromHours(3); Activated = $true; PowerPlan = 'Balanced'; Dns = '1.1.1.1'; Startup = 4; Recoverable = 1GB
}

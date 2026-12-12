# Application catalogue (config/applications.json) and the install queue.
# Entry: { id: "APP_x", name, category, winget, source?: "winget"|"msstore", choco? }
# winget may be null for apps that only exist on Chocolatey (installed only after the user agrees).

$script:ZApps = $null
$script:ZInstalledIds = $null   # winget package ids found on this PC (filled by a background scan)

function Get-ZApp {
    if (-not $script:ZApps) {
        $script:ZApps = @(Get-ZResource 'config/applications.json' | ConvertFrom-Json | ForEach-Object { $_ })
    }
    $script:ZApps
}

function Test-ZAppInstalled {
    param([Parameter(Mandatory)]$App)
    [bool]($App.winget -and $script:ZInstalledIds -and ($script:ZInstalledIds -contains $App.winget))
}

function Invoke-ZAppBatch {
    # Runs in the job runspace. $Sync.Items[id] = queued | running | ok | error (read by the Applications page).
    param(
        [Parameter(Mandatory)][string[]]$Ids,
        [ValidateSet('install', 'upgrade', 'uninstall')][string]$Action = 'install',
        [switch]$UseChoco,
        [hashtable]$Sync = @{}
    )
    $apps = @(Get-ZApp | Where-Object { $Ids -contains $_.id })
    if (-not $Sync.Items) { $Sync.Items = [hashtable]::Synchronized(@{}) }
    foreach ($a in $apps) { $Sync.Items[$a.id] = 'queued' }
    $ok = [System.Collections.Generic.List[object]]::new()
    $failed = [System.Collections.Generic.List[object]]::new()
    $hasWinget = Test-ZWinget
    for ($i = 0; $i -lt $apps.Count; $i++) {
        $a = $apps[$i]
        $Sync.Items[$a.id] = 'running'
        $Sync.Percent = [int](100 * $i / $apps.Count)
        $Sync.Status = (Get-ZString "apps.doing.$Action") -f $a.name
        $done = $false
        $err = ''
        try {
            if ($UseChoco -and $a.choco) { $done = Invoke-ZChoco $Action $a.choco }
            elseif (-not $a.winget) { $err = Get-ZString 'apps.chocoOnly' }
            elseif ($hasWinget) {
                $source = if ($a.source) { $a.source } else { 'winget' }
                $done = Invoke-ZWinget $Action $a.winget $source
            }
            else { $err = Get-ZString 'apps.noWinget' }
        }
        catch { $err = "$_" }
        if ($done) { $Sync.Items[$a.id] = 'ok'; $ok.Add($a.id) }
        else {
            $Sync.Items[$a.id] = 'error'
            $failed.Add([pscustomobject]@{ Id = $a.id; Title = $a.name; Error = $err; Choco = [bool]$a.choco })
        }
    }
    $Sync.Percent = 100
    [pscustomobject]@{ Ok = $ok.ToArray(); Failed = $failed.ToArray() }
}

function Invoke-ZUpgradeAll {
    param([hashtable]$Sync = @{})
    $Sync.Status = Get-ZString 'apps.doing.upgradeAll'
    $out = & winget upgrade --all --silent --accept-source-agreements --accept-package-agreements --disable-interactivity 2>&1 | Out-String
    Write-ZLog "winget upgrade --all -> $LASTEXITCODE ($(($out -split "`r?`n" | Where-Object { $_.Trim() } | Select-Object -Last 3) -join ' | '))"
    $Sync.Percent = 100
    Test-ZWingetSuccess $LASTEXITCODE
}

function ConvertFrom-ZAppSelection {
    # Validates an imported selection file: only known app ids survive (untrusted input).
    param([Parameter(Mandatory)][string]$Json)
    $known = @(Get-ZApp).id
    @(($Json | ConvertFrom-Json).apps | Where-Object { $_ -is [string] -and $known -contains $_ })
}

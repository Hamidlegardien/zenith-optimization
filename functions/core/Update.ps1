function Test-ZUpdate {
    # Latest release tag on GitHub if newer than this version, else $null. Silent when offline or no repo is configured.
    param([string]$Repo, [string]$Current, [hashtable]$Sync = @{})
    if ($Repo -notmatch '^[\w.-]+/[\w.-]+$' -or $Current -notmatch '^\d') { return $null }
    try {
        [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
        $r = Invoke-RestMethod -Uri "https://api.github.com/repos/$Repo/releases/latest" -TimeoutSec 8 -UseBasicParsing -Headers @{ 'User-Agent' = 'ZenithOptimization' }
        $latest = [string]$r.tag_name -replace '^v', ''
        $parse = { param($v) [version](($v -split '[-+]')[0]) }
        if ((& $parse $latest) -gt (& $parse $Current)) { return [pscustomobject]@{ Version = $latest; Url = [string]$r.html_url } }
    }
    catch { Write-ZLog "Update check skipped: $($_.Exception.Message)" -Level WARN }
    $Sync.Percent = 100
    $null
}

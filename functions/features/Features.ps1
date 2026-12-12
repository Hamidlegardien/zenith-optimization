# Optional Windows features (config/features.json). Reversible: enabling and disabling are symmetric.
# Runspace-safe: no script-scope variables are read here.

function Get-ZFeature { @(Get-ZResource 'config/features.json' | ConvertFrom-Json | ForEach-Object { $_ }) }

function Get-ZFeatureState {
    # Enabled | Disabled | Unavailable (a feature name missing = edition without it, e.g. Hyper-V on Home).
    param([hashtable]$Sync = @{})
    $Sync.Status = Get-ZString 'features.scanning'
    foreach ($f in Get-ZFeature) {
        $states = foreach ($n in $f.features) { (Get-WindowsOptionalFeature -Online -FeatureName $n -ErrorAction SilentlyContinue).State }
        $state = if (@($states | Where-Object { $_ }).Count -lt @($f.features).Count) { 'Unavailable' }
        elseif (-not ($states | Where-Object { "$_" -notin 'Enabled', 'EnablePending' })) { 'Enabled' }
        else { 'Disabled' }
        [pscustomobject]@{ Id = $f.id; State = $state }
    }
}

function Set-ZFeature {
    # Returns { Ok = ids, Failed = { Id, Title, Error }, Reboot = count }.
    param([string[]]$Enable = @(), [string[]]$Disable = @(), [hashtable]$Sync = @{})
    $ok = [System.Collections.Generic.List[string]]::new()
    $failed = [System.Collections.Generic.List[object]]::new()
    $reboot = 0
    $todo = @(Get-ZFeature | Where-Object { $Enable -contains $_.id -or $Disable -contains $_.id })
    for ($i = 0; $i -lt $todo.Count; $i++) {
        $f = $todo[$i]
        $on = $Enable -contains $f.id
        $Sync.Percent = [int](100 * $i / $todo.Count)
        $Sync.Status = (Get-ZString $(if ($on) { 'features.enabling' } else { 'features.disabling' })) -f (Get-ZString $f.title)
        try {
            foreach ($n in $f.features) {
                $r = if ($on) { Enable-WindowsOptionalFeature -Online -FeatureName $n -All -NoRestart -ErrorAction Stop }
                else { Disable-WindowsOptionalFeature -Online -FeatureName $n -NoRestart -ErrorAction Stop }
                if ($r.RestartNeeded) { $reboot++ }
            }
            Write-ZLog "Feature $($f.id) $(if ($on) { 'enabled' } else { 'disabled' })"
            $ok.Add($f.id)
        }
        catch {
            Write-ZLog "Feature $($f.id) failed: $_" -Level ERROR
            $failed.Add([pscustomobject]@{ Id = $f.id; Title = Get-ZString $f.title; Error = "$_" })
        }
    }
    $Sync.Percent = 100
    [pscustomobject]@{ Ok = $ok.ToArray(); Failed = $failed.ToArray(); Reboot = [int]($reboot -gt 0) }
}

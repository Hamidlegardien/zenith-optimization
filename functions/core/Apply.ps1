function Invoke-ZApplyBatch {
    # The bottom bar "Apply": one job for every selected change, whatever its page.
    # Ids are prefixed: ZT_ = tweak, AX_ = preinstalled app to remove, APP_ = application to install.
    param(
        [Parameter(Mandatory)][string[]]$Ids,
        [switch]$SkipRestorePoint,
        [switch]$PreventReinstall,
        [switch]$UseChoco,
        [hashtable]$Sync = @{}
    )
    $tweakIds = @($Ids | Where-Object { $_ -like 'ZT_*' })
    $appxIds = @($Ids | Where-Object { $_ -like 'AX_*' })
    $appIds = @($Ids | Where-Object { $_ -like 'APP_*' })
    $ok = [System.Collections.Generic.List[string]]::new()
    $failed = [System.Collections.Generic.List[object]]::new()
    $reboot = 0
    $explorer = 0

    # System changes need a restore point; installing apps alone does not.
    if (-not $SkipRestorePoint -and ($tweakIds -or $appxIds)) {
        $Sync.Status = Get-ZString 'job.restorePoint'
        if (-not (New-ZRestorePoint)) { return [pscustomobject]@{ RestorePointFailed = $true } }
    }
    if ($tweakIds) {
        $r = Invoke-ZTweakBatch -Ids $tweakIds -SkipRestorePoint -Sync $Sync
        $ok.AddRange([string[]]@($r.Ok))
        foreach ($f in @($r.Failed)) { $failed.Add($f) }
        $reboot += $r.Reboot
        $explorer += $r.Explorer
    }
    $appx = @(Get-ZAppx | Where-Object { $appxIds -contains $_.id })
    for ($i = 0; $i -lt $appx.Count; $i++) {
        $a = $appx[$i]
        $Sync.Percent = [int](100 * $i / $appx.Count)
        $Sync.Status = (Get-ZString 'debloat.removing') -f $a.name
        try { Remove-ZAppx $a -PreventReinstall:$PreventReinstall; $ok.Add($a.id) }
        catch {
            Write-ZLog "Appx $($a.id) removal failed: $_" -Level ERROR
            $failed.Add([pscustomobject]@{ Id = $a.id; Title = $a.name; Error = "$_" })
        }
    }
    if ($appIds) {
        $r = Invoke-ZAppBatch -Ids $appIds -Action install -UseChoco:$UseChoco -Sync $Sync
        $ok.AddRange([string[]]@($r.Ok))
        foreach ($f in @($r.Failed)) { $failed.Add($f) }
    }
    $Sync.Percent = 100
    [pscustomobject]@{
        RestorePointFailed = $false
        RestorePointDone   = $script:ZRestorePointDone
        Ok                 = $ok.ToArray()
        Failed             = $failed.ToArray()
        Reboot             = $reboot
        Explorer           = $explorer
    }
}

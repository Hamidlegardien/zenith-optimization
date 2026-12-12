$script:ZRestorePointDone = $false

function Get-ZRestorePoint {
    # Newest first. Needs admin; returns nothing otherwise.
    @(Get-CimInstance -Namespace root/default -ClassName SystemRestore -ErrorAction SilentlyContinue | ForEach-Object {
            [pscustomobject]@{
                Description = $_.Description
                Date        = [Management.ManagementDateTimeConverter]::ToDateTime($_.CreationTime)
            }
        } | Sort-Object Date -Descending)
}

function New-ZRestorePoint {
    # Returns $true if a restore point exists for this session. Uses CIM because Checkpoint-Computer is gone in PS 7.
    # -Force: create one even if this session already has one (button on the Log page).
    param([string]$Description = 'Zenith Optimization', [switch]$Force)
    if ($script:ZRestorePointDone -and -not $Force) { return $true }

    # Windows silently skips a new point if one was made in the last 24 h; lift that only for this call.
    $key = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\SystemRestore'
    $name = 'SystemRestorePointCreationFrequency'
    $old = (Get-ItemProperty -LiteralPath $key -Name $name -ErrorAction SilentlyContinue).$name
    try {
        New-ItemProperty -LiteralPath $key -Name $name -PropertyType DWord -Value 0 -Force | Out-Null
        $r = Invoke-CimMethod -Namespace root/default -ClassName SystemRestore -MethodName CreateRestorePoint -Arguments @{
            Description = $Description; RestorePointType = [uint32]12; EventType = [uint32]100
        } -ErrorAction Stop
        if ($r.ReturnValue -ne 0) { throw "CreateRestorePoint returned $($r.ReturnValue) (system protection disabled?)" }
        $script:ZRestorePointDone = $true
        Write-ZLog "Restore point created: $Description"
        return $true
    }
    catch {
        Write-ZLog "Restore point failed: $_" -Level ERROR
        return $false
    }
    finally {
        if ($null -eq $old) { Remove-ItemProperty -LiteralPath $key -Name $name -ErrorAction SilentlyContinue }
        else { New-ItemProperty -LiteralPath $key -Name $name -PropertyType DWord -Value $old -Force | Out-Null }
    }
}

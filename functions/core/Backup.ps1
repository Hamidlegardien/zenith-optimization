# Every value Zenith touches is saved here first; Restore-ZBackup puts the originals back.
# Session file: %LOCALAPPDATA%\Zenith\backup\<yyyyMMdd-HHmmss>.json = array of
#   { Kind: "Registry", Path, Name, Exists, Type, Value }   (Binary values stored as base64)

$script:ZSession = $null

function Start-ZSession {
    $id = '{0:yyyyMMdd-HHmmss}' -f (Get-Date)
    $dir = Join-Path (Get-ZDataDir) 'backup'
    New-Item -ItemType Directory -Path $dir -Force | Out-Null
    $script:ZSession = [pscustomobject]@{
        Id      = $id
        File    = Join-Path $dir "$id.json"
        Entries = [System.Collections.Generic.List[object]]::new()
    }
    $script:ZSession
}

function Backup-ZRegistryValue {
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][AllowEmptyString()][string]$Name
    )
    if (-not $script:ZSession) { Start-ZSession | Out-Null }
    # Only the first backup in a session is the true original.
    if ($script:ZSession.Entries | Where-Object { $_.Kind -eq 'Registry' -and $_.Path -eq $Path -and $_.Name -eq $Name }) { return }

    $entry = [ordered]@{ Kind = 'Registry'; Path = $Path; Name = $Name; Exists = $false; Type = $null; Value = $null }
    if (Test-Path -LiteralPath $Path) {
        $key = Get-Item -LiteralPath $Path
        if ($key.GetValueNames() -contains $Name) {
            $v = $key.GetValue($Name, $null, 'DoNotExpandEnvironmentNames')
            $entry.Exists = $true
            $entry.Type = $key.GetValueKind($Name).ToString()
            $entry.Value = if ($v -is [byte[]]) { [Convert]::ToBase64String($v) } else { $v }
        }
    }
    $script:ZSession.Entries.Add([pscustomobject]$entry)
    ConvertTo-Json -InputObject $script:ZSession.Entries.ToArray() -Depth 5 |
        Set-Content -LiteralPath $script:ZSession.File -Encoding UTF8
}

function Restore-ZBackup {
    # Returns the number of entries that could not be restored (0 = all good).
    param([Parameter(Mandatory)][string]$File)
    $failed = 0
    # No @() here: PS 5.1 ConvertFrom-Json emits the whole array as one object; foreach unrolls it.
    $entries = Get-Content -LiteralPath $File -Raw -Encoding UTF8 | ConvertFrom-Json
    foreach ($e in $entries) {
        if ($e.Kind -ne 'Registry') { continue }
        try {
            if ($e.Exists) {
                if (-not (Test-Path -LiteralPath $e.Path)) { New-Item -Path $e.Path -Force | Out-Null }
                $value = switch ($e.Type) {
                    'Binary' { [Convert]::FromBase64String($e.Value) }
                    'MultiString' { [string[]]@($e.Value) }
                    'DWord' { [int]$e.Value }
                    'QWord' { [long]$e.Value }
                    default { [string]$e.Value }
                }
                New-ItemProperty -LiteralPath $e.Path -Name $e.Name -PropertyType $e.Type -Value $value -Force | Out-Null
            }
            elseif (Test-Path -LiteralPath $e.Path) {
                Remove-ItemProperty -LiteralPath $e.Path -Name $e.Name -ErrorAction SilentlyContinue
            }
        }
        catch {
            $failed++
            Write-ZLog "Restore failed for $($e.Path)\$($e.Name): $_" -Level ERROR
        }
    }
    Write-ZLog "Restored backup $File ($failed failure(s))"
    $failed
}

# Registry access through .NET (exact value kinds, default value = name "", always the 64-bit view).
# Paths use PowerShell drive syntax: HKLM:\..., HKCU:\..., HKU:\..., HKCR:\...

function Get-ZRegBaseKey {
    param([Parameter(Mandatory)][string]$Path)
    if ($Path -notmatch '^(HKLM|HKCU|HKU|HKCR):\\(.+)$') { throw "Unsupported registry path: $Path" }
    $hive = @{ HKLM = 'LocalMachine'; HKCU = 'CurrentUser'; HKU = 'Users'; HKCR = 'ClassesRoot' }[$Matches[1]]
    $view = if ([Environment]::Is64BitOperatingSystem) { 'Registry64' } else { 'Default' }
    [pscustomobject]@{ Base = [Microsoft.Win32.RegistryKey]::OpenBaseKey($hive, $view); SubKey = $Matches[2] }
}

function ConvertTo-ZRegData {
    # JSON value -> the .NET type RegistryKey.SetValue expects. Leading comma keeps arrays from being unrolled.
    param([Parameter(Mandatory)][string]$Type, [AllowNull()]$Value)
    switch ($Type) {
        'DWord' {
            $n = [long]$Value
            if ($n -gt [int]::MaxValue) { $n -= 4294967296 }  # 0xFFFFFFFF written as 4294967295 in JSON
            return [int]$n
        }
        'QWord' { return [long]$Value }
        'Binary' { if ($Value -is [string]) { return , [Convert]::FromBase64String($Value) } return , [byte[]]@($Value) }
        'MultiString' { return , [string[]]@($Value) }
        'String' { return [string]$Value }
        'ExpandString' { return [string]$Value }
        default { throw "Unsupported registry type: $Type" }
    }
}

function Test-ZRegDataEqual {
    param([Parameter(Mandatory)][string]$Type, [AllowNull()]$Current, [AllowNull()]$Desired)
    $want = ConvertTo-ZRegData $Type $Desired
    (ConvertTo-Json -InputObject $Current -Compress) -ceq (ConvertTo-Json -InputObject $want -Compress)
}

function Get-ZRegValue {
    param([Parameter(Mandatory)][string]$Path, [Parameter(Mandatory)][AllowEmptyString()][string]$Name)
    $r = Get-ZRegBaseKey $Path
    $key = $r.Base.OpenSubKey($r.SubKey)
    $out = [pscustomobject]@{ KeyExists = [bool]$key; Exists = $false; Type = $null; Value = $null }
    if ($key) {
        try {
            if ($key.GetValueNames() -contains $Name) {
                $out.Exists = $true
                $out.Type = $key.GetValueKind($Name).ToString()
                $out.Value = $key.GetValue($Name, $null, 'DoNotExpandEnvironmentNames')
            }
        }
        finally { $key.Close() }
    }
    $out
}

function Set-ZRegValue {
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][AllowEmptyString()][string]$Name,
        [Parameter(Mandatory)][string]$Type,
        [AllowNull()]$Value
    )
    $r = Get-ZRegBaseKey $Path
    $data = ConvertTo-ZRegData $Type $Value
    $key = $r.Base.CreateSubKey($r.SubKey)
    try { $key.SetValue($Name, $data, [Microsoft.Win32.RegistryValueKind]$Type) }
    finally { $key.Close() }
}

function Remove-ZRegValue {
    # -RemoveEmptyKey deletes the key too if nothing is left in it (keys Zenith created, e.g. policy keys).
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][AllowEmptyString()][string]$Name,
        [switch]$RemoveEmptyKey
    )
    $r = Get-ZRegBaseKey $Path
    $key = $r.Base.OpenSubKey($r.SubKey, $true)
    if (-not $key) { return }
    try {
        $key.DeleteValue($Name, $false)
        $empty = $key.ValueCount -eq 0 -and $key.SubKeyCount -eq 0
    }
    finally { $key.Close() }
    if ($RemoveEmptyKey -and $empty) { $r.Base.DeleteSubKey($r.SubKey, $false) }
}

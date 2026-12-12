$script:ZLogLines = [System.Collections.Generic.List[string]]::new()
$script:ZLogFile = $null

function Initialize-ZLog {
    $dir = Join-Path (Get-ZDataDir) 'logs'
    New-Item -ItemType Directory -Path $dir -Force | Out-Null
    $script:ZLogFile = Join-Path $dir ('zenith-{0:yyyyMMdd-HHmmss}.log' -f (Get-Date))
    $script:ZLogFile
}

function Write-ZLog {
    param(
        [Parameter(Mandatory)][string]$Message,
        [ValidateSet('INFO', 'WARN', 'ERROR')][string]$Level = 'INFO'
    )
    $line = '{0:yyyy-MM-dd HH:mm:ss} [{1}] {2}' -f (Get-Date), $Level, $Message
    $script:ZLogLines.Add($line)
    if ($script:ZLogFile) { Add-Content -LiteralPath $script:ZLogFile -Value $line -Encoding UTF8 }
}

function Test-ZAdmin {
    $id = [Security.Principal.WindowsIdentity]::GetCurrent()
    ([Security.Principal.WindowsPrincipal]$id).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Get-ZElevationArgument {
    # From a file: rerun the file. From "irm | iex" there is no file, so rerun the same one-liner.
    param([string]$ScriptPath, [string]$Url, [string]$Arguments = '')
    $common = '-NoProfile -ExecutionPolicy Bypass -STA'
    if ($ScriptPath) { return "$common -File `"$ScriptPath`" $Arguments".TrimEnd() }
    if ($Url -notmatch '^https?://[^\s''"`;|&]+$') { throw "Invalid Zenith URL: $Url" }
    "$common -Command `"`$env:ZENITH_URL='$Url'; irm '$Url' | iex`""
}

function Start-ZElevated {
    param([string]$ScriptPath, [string]$Url, [string]$Arguments = '')
    $exe = (Get-Process -Id $PID).Path
    Start-Process -FilePath $exe -ArgumentList (Get-ZElevationArgument -ScriptPath $ScriptPath -Url $Url -Arguments $Arguments) -Verb RunAs
}

function Get-ZCliArgument {
    # Rebuilds the command line for the elevated relaunch (a relative -Config path is made absolute first).
    param([string]$Config, [switch]$Run, [switch]$NoUI, [switch]$Force, [switch]$Reboot)
    $out = @()
    if ($Config) {
        if ($Config -match '"') { throw "Invalid -Config value" }
        $c = if (Test-Path -LiteralPath $Config) { (Resolve-Path -LiteralPath $Config).Path } else { $Config }
        $out += "-Config `"$c`""
    }
    if ($Run) { $out += '-Run' }
    if ($NoUI) { $out += '-NoUI' }
    if ($Force) { $out += '-Force' }
    if ($Reboot) { $out += '-Reboot' }
    $out -join ' '
}

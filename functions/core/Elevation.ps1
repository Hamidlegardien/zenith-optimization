function Test-ZAdmin {
    $id = [Security.Principal.WindowsIdentity]::GetCurrent()
    ([Security.Principal.WindowsPrincipal]$id).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Get-ZElevationArgument {
    # From a file: rerun the file. From "irm | iex" there is no file, so rerun the same one-liner.
    param([string]$ScriptPath, [string]$Url)
    $common = '-NoProfile -ExecutionPolicy Bypass -STA'
    if ($ScriptPath) { return "$common -File `"$ScriptPath`"" }
    if ($Url -notmatch '^https?://[^\s''"`;|&]+$') { throw "Invalid Zenith URL: $Url" }
    "$common -Command `"`$env:ZENITH_URL='$Url'; irm '$Url' | iex`""
}

function Start-ZElevated {
    param([string]$ScriptPath, [string]$Url)
    $exe = (Get-Process -Id $PID).Path
    Start-Process -FilePath $exe -ArgumentList (Get-ZElevationArgument -ScriptPath $ScriptPath -Url $Url) -Verb RunAs
}

function ConvertTo-ZOSMajor {
    # Windows 11 still reports version 10.0; the build number is the only reliable split.
    param([Parameter(Mandatory)][int]$Build)
    if ($Build -ge 22000) { '11' } else { '10' }
}

function Get-ZOSInfo {
    $cv = Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion'
    $build = [int]$cv.CurrentBuildNumber
    [pscustomobject]@{
        Major          = ConvertTo-ZOSMajor $build
        Build          = $build
        UBR            = [int]$cv.UBR
        DisplayVersion = $cv.DisplayVersion
        Edition        = $cv.EditionID
        Arch           = [System.Runtime.InteropServices.RuntimeInformation]::OSArchitecture.ToString()
    }
}

function Get-ZCurrentOS {
    if (-not $script:ZOSInfo) { $script:ZOSInfo = Get-ZOSInfo }
    $script:ZOSInfo
}

function Test-ZOSCompatible {
    param(
        [Parameter(Mandatory)]$OSInfo,
        [Parameter(Mandatory)][string[]]$OS,
        [int]$MinBuild = 0
    )
    ($OS -contains $OSInfo.Major) -and ($OSInfo.Build -ge $MinBuild)
}

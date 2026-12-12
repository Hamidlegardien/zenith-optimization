# Preinstalled apps (config/appx.json), OneDrive and Edge removal.
# Entry: { id: "AX_x", name, category: ads|microsoft|optional, packages: [names or wildcards], recommended?, warning? }

$script:ZAppx = $null
$script:ZInstalledAppx = $null   # package names present on this PC (filled by a background scan)

function Get-ZAppx {
    if (-not $script:ZAppx) {
        $script:ZAppx = @(Get-ZResource 'config/appx.json' | ConvertFrom-Json | ForEach-Object { $_ })
    }
    $script:ZAppx
}

function Test-ZProtectedAppx {
    # True if a pattern could match a protected package (checked both ways: wildcards on either side).
    param([Parameter(Mandatory)][string]$Pattern)
    # Never removed, whatever the config says. Kept inside the function so the job runspace always has it.
    $protected = 'Microsoft.WindowsStore', 'Microsoft.StorePurchaseApp', 'Microsoft.DesktopAppInstaller', 'Microsoft.WindowsCalculator',
    'Microsoft.Windows.Photos', 'Microsoft.WindowsNotepad', 'Microsoft.WindowsTerminal', 'Microsoft.ScreenSketch',
    'Microsoft.Paint', 'Microsoft.SecHealthUI', 'Microsoft.VCLibs*', 'Microsoft.UI.Xaml*', 'Microsoft.NET.*',
    'Microsoft.WindowsAppRuntime*', 'MicrosoftWindows.Client.*', 'Microsoft.Windows.ShellExperienceHost',
    'Microsoft.Windows.StartMenuExperienceHost', 'Microsoft.AAD.BrokerPlugin', 'Microsoft.AccountsControl'
    foreach ($p in $protected) {
        if ($p -like $Pattern -or $Pattern -like $p) { return $true }
    }
    $false
}

function Get-ZInstalledAppxName {
    param([hashtable]$Sync = @{})
    $Sync.Status = Get-ZString 'debloat.scanning'
    # -AllUsers needs admin; tests run without it.
    $pkgs = try { Get-AppxPackage -AllUsers -ErrorAction Stop } catch { Get-AppxPackage }
    @($pkgs.Name | Sort-Object -Unique)
}

function Test-ZAppxInstalled {
    param([Parameter(Mandatory)]$Appx)
    if (-not $script:ZInstalledAppx) { return $false }
    foreach ($p in $Appx.packages) { if ($script:ZInstalledAppx -like $p) { return $true } }
    $false
}

function Remove-ZAppx {
    # Not reversible by Zenith: the app has to be reinstalled from the Microsoft Store.
    param([Parameter(Mandatory)]$Appx, [switch]$PreventReinstall)
    $ErrorActionPreference = 'Stop'
    foreach ($p in $Appx.packages) {
        if (Test-ZProtectedAppx $p) { throw "Refusing to remove protected package $p" }
        foreach ($pkg in @(Get-AppxPackage -AllUsers -Name $p)) {
            Remove-AppxPackage -Package $pkg.PackageFullName -AllUsers
            Write-ZLog "Removed appx $($pkg.PackageFullName)"
        }
        if ($PreventReinstall) {
            foreach ($prov in @(Get-AppxProvisionedPackage -Online | Where-Object DisplayName -Like $p)) {
                Remove-AppxProvisionedPackage -Online -PackageName $prov.PackageName | Out-Null
                Write-ZLog "Removed provisioned appx $($prov.PackageName)"
            }
        }
    }
}

function Get-ZOneDriveExe {
    @("$env:LOCALAPPDATA\Microsoft\OneDrive\OneDrive.exe", "$env:ProgramFiles\Microsoft OneDrive\OneDrive.exe",
        "${env:ProgramFiles(x86)}\Microsoft OneDrive\OneDrive.exe") | Where-Object { Test-Path -LiteralPath $_ }
}

function Test-ZOneDriveRemoved { -not (Get-ZOneDriveExe) }

function Test-ZOneDriveFolderRedirect {
    # True if Desktop / Documents / Pictures live inside OneDrive (folder backup on).
    $k = Get-ItemProperty -LiteralPath 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\User Shell Folders' -ErrorAction SilentlyContinue
    [bool](@($k.Desktop, $k.Personal, $k.'My Pictures') -match 'OneDrive')
}

function Uninstall-ZOneDrive {
    # Refuses while user folders are redirected: uninstalling then could hide files that only exist in the cloud.
    if (Test-ZOneDriveFolderRedirect) { throw (Get-ZString 'debloat.oneDriveRedirected') }
    Stop-Process -Name OneDrive -Force -ErrorAction SilentlyContinue
    if (-not ((Test-ZWinget) -and (Invoke-ZWinget uninstall 'Microsoft.OneDrive'))) {
        $setup = @("$env:SystemRoot\System32\OneDriveSetup.exe", "$env:SystemRoot\SysWOW64\OneDriveSetup.exe") |
            Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
        if ($setup) { Start-Process -FilePath $setup -ArgumentList '/uninstall' -Wait }
    }
    if (-not (Test-ZOneDriveRemoved)) { throw 'OneDrive is still installed' }
}

function Install-ZOneDrive {
    if (-not (Invoke-ZWinget install 'Microsoft.OneDrive')) { throw 'OneDrive reinstall failed' }
}

function Test-ZEdgeRemoved {
    -not (Test-Path -LiteralPath "${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe") -and
    -not (Test-Path -LiteralPath "$env:ProgramFiles\Microsoft\Edge\Application\msedge.exe")
}

function Remove-ZEdge {
    # Edge's own uninstaller. Microsoft only allows it in the EEA on recent builds. WebView2 is never touched.
    $setup = Get-ChildItem -Path "${env:ProgramFiles(x86)}\Microsoft\Edge\Application\*\Installer\setup.exe" -ErrorAction SilentlyContinue |
        Sort-Object FullName -Descending | Select-Object -First 1
    if (-not $setup) { throw 'Edge installer not found' }
    $p = Start-Process -FilePath $setup.FullName -ArgumentList '--uninstall', '--system-level', '--force-uninstall' -Wait -PassThru
    if (-not (Test-ZEdgeRemoved)) { throw ((Get-ZString 'debloat.edgeRefused') -f $p.ExitCode) }
}

function Install-ZEdge {
    if (-not (Invoke-ZWinget install 'Microsoft.Edge')) { throw 'Edge reinstall failed' }
}

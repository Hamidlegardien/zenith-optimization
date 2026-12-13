# Renders the main pages off screen to docs/screenshots/*.png for the README (no admin, nothing is changed).
param([string]$Lang = 'fr', [ValidateSet('Dark', 'Light')][string]$Theme = 'Dark')
$root = Split-Path -Parent $PSScriptRoot
. (Join-Path $root 'tests/TestHelper.ps1')   # loads the sources with a throwaway data folder
$out = Join-Path $root 'docs/screenshots'
New-Item -ItemType Directory -Path $out -Force | Out-Null
Import-ZLanguage $Lang
# Pages open without their background scans: show sample states instead of real ones.
$script:ZDashboard = [pscustomobject]@{ Windows = 'Windows 11 Pro 24H2 (26100.4061, X64)'; Cpu = 'AMD Ryzen 7 7800X3D'; Gpu = 'NVIDIA GeForce RTX 4070'
    Ram = '32 GB'; Disks = 'Samsung SSD 990 PRO (SSD)'; SystemFree = '412 / 931 GB'; Tpm = '2.0'; SecureBoot = $true; Uptime = [TimeSpan]::FromHours(27)
    Activated = $true; PowerPlan = 'Balanced'; Dns = '1.1.1.1, 1.0.0.1'; Startup = 7; Recoverable = 3.4GB
}
$script:ZInstalledIds = @('Brave.Brave', 'Valve.Steam', 'Discord.Discord', '#scanned')
$script:ZInstalledAppx = @('king.com.CandyCrushSaga', 'Clipchamp.Clipchamp', 'Microsoft.BingNews', '#scanned')
$script:ZFeatureStates = @{}
$script:ZLicense = [pscustomobject]@{ Edition = 'Professional'; Channel = 'Retail'; Status = 1; PartialKey = 'XXXXX'; HasOemKey = $false; OemKeyMask = '' }
Set-ZSetting 'theme' $Theme
# App icons: fetched once into a reusable temp cache so the Applications screenshot shows them.
$script:ZIconDir = Join-Path ([IO.Path]::GetTempPath()) 'zenith-icon-cache'
New-Item -ItemType Directory -Path $script:ZIconDir -Force | Out-Null
$null = Save-ZAppIcon
$w = New-ZMainWindow
$w.WindowStartupLocation = 'Manual'; $w.Left = -20000; $w.Top = 0; $w.ShowInTaskbar = $false
$w.Show()
foreach ($page in 'home', 'apps', 'tweaks', 'debloat', 'performance', 'network', 'office', 'profiles') {
    if ($page -eq 'tweaks') { Set-ZMode 'advanced' } elseif ($page -eq 'debloat') { Set-ZMode 'basic' }
    Select-ZNav $page
    # Skip the page fade-in, or the capture is taken while the page is still transparent.
    $ph = $script:ZControls.PageHost
    $ph.BeginAnimation([Windows.UIElement]::OpacityProperty, $null); $ph.Opacity = 1; $ph.RenderTransform = $null
    $w.UpdateLayout()
    $w.Dispatcher.Invoke([Action] {}, [Windows.Threading.DispatcherPriority]::Background)
    $content = $w.Content   # client area only, without the window frame
    $content.Background = $w.Background   # opaque, or text over transparent pixels looks faint
    $bmp = [Windows.Media.Imaging.RenderTargetBitmap]::new([int]$content.ActualWidth, [int]$content.ActualHeight, 96, 96, [Windows.Media.PixelFormats]::Pbgra32)
    $bmp.Render($content)
    $enc = [Windows.Media.Imaging.PngBitmapEncoder]::new()
    $enc.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($bmp))
    $fs = [IO.File]::Create((Join-Path $out "$page.png"))
    $enc.Save($fs); $fs.Dispose()
}
$w.Close()
Remove-Item -LiteralPath $env:ZENITH_DATA -Recurse -Force -ErrorAction SilentlyContinue
Write-Output "Screenshots written to $out"

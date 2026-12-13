$script:ZWindow = $null
$script:ZControls = @{}
$script:ZTheme = 'Dark'
$script:ZCurrentPage = 'home'

function Update-ZText {
    # Fill every TextBlock whose Tag is a translation key; "tip.*" tags become tooltips.
    param([Parameter(Mandatory)]$Root)
    foreach ($child in [Windows.LogicalTreeHelper]::GetChildren($Root)) {
        if ($child -isnot [Windows.DependencyObject]) { continue }
        if ($child -is [Windows.FrameworkElement] -and $child.Tag -is [string]) {
            if ($child.Tag.StartsWith('tip.')) { $child.ToolTip = Get-ZString $child.Tag }
            elseif ($child -is [Windows.Controls.TextBlock]) { $child.Text = Get-ZString $child.Tag }
        }
        Update-ZText $child
    }
}

function Get-ZSystemTheme {
    $v = (Get-ItemProperty -LiteralPath 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize' -Name AppsUseLightTheme -ErrorAction SilentlyContinue).AppsUseLightTheme
    if ($v -eq 0) { 'Dark' } else { 'Light' }
}

function Set-ZTheme {
    param([Parameter(Mandatory)][ValidateSet('Light', 'Dark')][string]$Theme)
    $dict = [Windows.Markup.XamlReader]::Parse((Get-ZResource "xaml/themes/$Theme.xaml"))
    $merged = $script:ZWindow.Resources.MergedDictionaries
    $merged.Clear()
    $merged.Add($dict)
    $script:ZTheme = $Theme
}

function Set-ZUILanguage {
    param([Parameter(Mandatory)][string]$Lang)
    Import-ZLanguage $Lang
    $w = $script:ZWindow
    $w.Title = Get-ZString 'app.title'
    # Mirrors the whole layout (sidebar goes right); technical values keep FlowDirection=LeftToRight in XAML.
    $w.FlowDirection = if (Test-ZRtl) { 'RightToLeft' } else { 'LeftToRight' }
    $w.FontFamily = [Windows.Media.FontFamily]::new((Get-ZString 'lang.font'))
    Update-ZText $w
    Update-ZSelectionCount
    if (-not $script:ZBusy) { $script:ZControls.StatusText.Text = Get-ZString 'bottom.ready' }
    Show-ZPage $script:ZCurrentPage
}

function Show-ZPage {
    param([Parameter(Mandatory)][string]$Id)
    $script:ZCurrentPage = $Id
    $script:ZTweaksPage = $null
    $script:ZAppsPage = $null
    $script:ZDebloatPage = $null
    $script:ZControls.PageTitle.Text = Get-ZString "nav.$Id"
    $page = if ($Id -eq 'apps') { Restore-ZAppsPage }   # reused as is when nothing it shows has changed
    $xaml = if (-not $page) { Get-ZResource "xaml/pages/$Id.xaml" -Optional }
    if ($page) { Write-Verbose "Reusing page $Id" }
    elseif ($xaml) {
        $page = [Windows.Markup.XamlReader]::Parse($xaml)
        Update-ZText $page
        $init = Get-Command "Initialize-Z$($Id)Page" -ErrorAction SilentlyContinue
        if ($init) { & $init $page }
    }
    else {
        $page = [Windows.Controls.TextBlock]::new()
        $page.Text = Get-ZString 'page.soon'
        $page.SetResourceReference([Windows.Controls.TextBlock]::ForegroundProperty, 'TextMuted')
    }
    $script:ZControls.PageHost.Content = $page
    # Short fade + rise so a page change reads as one clear step.
    $host_ = $script:ZControls.PageHost
    $ease = [Windows.Media.Animation.CubicEase]::new(); $ease.EasingMode = 'EaseOut'
    $fade = [Windows.Media.Animation.DoubleAnimation]::new(0, 1, [TimeSpan]::FromMilliseconds(180)); $fade.EasingFunction = $ease
    $host_.BeginAnimation([Windows.UIElement]::OpacityProperty, $fade)
    $move = [Windows.Media.TranslateTransform]::new(); $host_.RenderTransform = $move
    $rise = [Windows.Media.Animation.DoubleAnimation]::new(8, 0, [TimeSpan]::FromMilliseconds(180)); $rise.EasingFunction = $ease
    $move.BeginAnimation([Windows.Media.TranslateTransform]::YProperty, $rise)
}

function Invoke-ZSearch {
    # Global search: filters the current list page; from any other page, jumps to the first page with a match.
    $q = $script:ZControls.SearchBox.Text.Trim()
    switch ($script:ZCurrentPage) {
        { $_ -in 'tweaks', 'performance', 'network', 'updates' } { Update-ZTweakList; return }
        'apps' { Update-ZAppList; return }
        'debloat' { Update-ZTweakList; Update-ZAppxList; return }
    }
    if (-not $q) { return }
    $target = if (Get-ZApp | Where-Object { Test-ZTextMatch @($_.name) $q }) { 'apps' } else { 'tweaks' }
    ($script:ZControls.NavPanel.Children | Where-Object Tag -EQ $target).IsChecked = $true
}

function ConvertTo-ZBitmap {
    param([Parameter(Mandatory)][Windows.Media.ImageSource]$Image, [int]$Size = 64)
    $dv = [Windows.Media.DrawingVisual]::new()
    $dc = $dv.RenderOpen()
    $dc.DrawImage($Image, [Windows.Rect]::new(0, 0, $Size, $Size))
    $dc.Close()
    $bmp = [Windows.Media.Imaging.RenderTargetBitmap]::new($Size, $Size, 96, 96, [Windows.Media.PixelFormats]::Pbgra32)
    $bmp.Render($dv)
    $bmp
}

function New-ZMainWindow {
    # Builds and wires the window without showing it (tests use this too).
    Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase
    $w = [Windows.Markup.XamlReader]::Parse((Get-ZResource 'xaml/MainWindow.xaml'))
    $script:ZWindow = $w
    $script:ZControls = @{}
    foreach ($n in 'NavPanel', 'SearchBox', 'ModeBasic', 'ModeAdvanced', 'ThemeButton', 'LangBox', 'PageTitle',
        'PageHost', 'SelCount', 'StatusText', 'Progress', 'ApplyButton', 'ClearButton', 'RevertButton') {
        $script:ZControls[$n] = $w.FindName($n)
    }
    $w.Icon = ConvertTo-ZBitmap $w.Resources['Logo'] 256   # large frame: sharp in the taskbar and Alt+Tab

    $pref = Get-ZSetting 'theme' 'system'
    Set-ZTheme $(if ($pref -in 'Light', 'Dark') { $pref } else { Get-ZSystemTheme })
    $script:ZControls.ThemeButton.Add_Click({
            $t = if ($script:ZTheme -eq 'Dark') { 'Light' } else { 'Dark' }
            Set-ZTheme $t
            Set-ZSetting 'theme' $t
        })

    $script:ZControls.LangBox.ItemsSource = @(foreach ($code in Get-ZAvailableLanguage) {
            [pscustomobject]@{ Code = $code; Name = (ConvertFrom-ZJsonHash (Get-ZResource "config/lang/$code.json"))['lang.name'] }
        })
    Set-ZUILanguage $script:ZLang
    $script:ZControls.LangBox.SelectedValue = $script:ZLang
    $script:ZControls.LangBox.Add_SelectionChanged({
            $code = $script:ZControls.LangBox.SelectedValue
            if ($code -and $code -ne $script:ZLang) {
                Set-ZUILanguage $code
                Set-ZSetting 'language' $code
                Write-ZLog "Language set to $code"
            }
        })

    foreach ($rb in $script:ZControls.NavPanel.Children) {
        $rb.Add_Checked({ param($s) Show-ZPage $s.Tag })
    }

    # Basic / Advanced: set the saved mode before wiring, so loading does not count as a change.
    $script:ZMode = Get-ZSetting 'mode' 'basic'
    $script:ZControls.ModeAdvanced.IsChecked = $script:ZMode -eq 'advanced'
    $script:ZControls.ModeBasic.IsChecked = $script:ZMode -ne 'advanced'
    $script:ZControls.ModeBasic.Add_Checked({ Set-ZMode 'basic' })
    $script:ZControls.ModeAdvanced.Add_Checked({ Set-ZMode 'advanced' })

    $script:ZControls.SearchBox.Add_TextChanged({ Invoke-ZSearch })
    $script:ZControls.ApplyButton.Add_Click({ Invoke-ZAction 'apply' })
    $script:ZControls.RevertButton.Add_Click({ Invoke-ZAction 'undo' })
    $script:ZControls.ClearButton.Add_Click({
            $script:ZSelection.Clear()
            Update-ZSelectionCount
            Show-ZPage $script:ZCurrentPage
        })
    Show-ZPage $script:ZCurrentPage
    # zenith.ps1 -Config <preset> without -Run: the preset is selected, the user reviews and applies.
    if ($script:ZStartupPreset) { Add-ZPresetToSelection $script:ZStartupPreset; $script:ZStartupPreset = $null }
    $w
}

function Set-ZShellIdentity {
    # Own taskbar group, so Windows shows Zenith's icon instead of PowerShell's; console hidden while the window is open.
    param([bool]$HideConsole)
    if (-not ('Zenith.Native' -as [type])) {
        Add-Type -Namespace Zenith -Name Native -MemberDefinition @'
[DllImport("shell32.dll")] public static extern int SetCurrentProcessExplicitAppUserModelID([MarshalAs(UnmanagedType.LPWStr)] string id);
[DllImport("kernel32.dll")] public static extern IntPtr GetConsoleWindow();
[DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr hWnd, int nCmdShow);
'@
    }
    [void][Zenith.Native]::SetCurrentProcessExplicitAppUserModelID('ZenithOptimization.App')
    $console = [Zenith.Native]::GetConsoleWindow()
    if ($console -ne [IntPtr]::Zero) { [void][Zenith.Native]::ShowWindow($console, $(if ($HideConsole) { 0 } else { 5 })) }
}

function Show-ZMainWindow {
    $w = New-ZMainWindow
    try { Set-ZShellIdentity -HideConsole $true } catch { Write-ZLog "Taskbar identity not set: $_" -Level WARN }
    # Windows' network modules take ~1.5 s to load the first time: do it while the user reads the home page,
    # not when they open Network / Performance.
    $w.Add_ContentRendered({
            $w.Dispatcher.BeginInvoke([Action]{
                    $ProgressPreference = 'SilentlyContinue'
                    Import-Module NetAdapter, DnsClient, NetTCPIP -ErrorAction SilentlyContinue
                }, [Windows.Threading.DispatcherPriority]::ApplicationIdle) | Out-Null
        })
    try { $w.ShowDialog() | Out-Null }
    finally { try { Set-ZShellIdentity -HideConsole $false } catch { Write-Verbose 'console already visible' } }
}

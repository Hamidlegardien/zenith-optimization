function Show-ZMessage {
    # Returns 'OK', 'Yes' or 'No'. YesNo defaults to No so Enter never confirms a change by accident.
    param(
        [Parameter(Mandatory)][string]$Text,
        [ValidateSet('OK', 'YesNo')][string]$Buttons = 'OK',
        [ValidateSet('Information', 'Warning', 'Error', 'Question')][string]$Icon = 'Information'
    )
    $options = if (Test-ZRtl) { [Windows.MessageBoxOptions]'RtlReading, RightAlign' } else { [Windows.MessageBoxOptions]::None }
    $default = if ($Buttons -eq 'YesNo') { 'No' } else { 'OK' }
    [Windows.MessageBox]::Show($script:ZWindow, $Text, (Get-ZString 'app.title'), $Buttons, $Icon, $default, $options).ToString()
}

function Show-ZNotification {
    # Windows notification at the end of a long task, only if Zenith is not the active window.
    param([Parameter(Mandatory)][string]$Text)
    if (-not $script:ZWindow -or $script:ZWindow.IsActive) { return }
    try {
        Add-Type -AssemblyName System.Windows.Forms, System.Drawing
        $icon = [System.Windows.Forms.NotifyIcon]::new()
        $icon.Icon = [System.Drawing.SystemIcons]::Information
        $icon.Visible = $true
        $icon.ShowBalloonTip(6000, (Get-ZString 'app.title'), $Text, [System.Windows.Forms.ToolTipIcon]::Info)
        # Remove the tray icon once the balloon is gone.
        $timer = [Windows.Threading.DispatcherTimer]::new()
        $timer.Interval = [TimeSpan]::FromSeconds(8)
        $timer.Tag = $icon
        $timer.Add_Tick({ param($s) $s.Stop(); $s.Tag.Dispose() })
        $timer.Start()
    }
    catch { Write-ZLog "Notification failed: $_" -Level WARN }
}

function Show-ZTextDialog {
    param([Parameter(Mandatory)][string]$Title, [Parameter(Mandatory)][AllowEmptyString()][string]$Text)
    $dlg = [Windows.Markup.XamlReader]::Parse((Get-ZResource 'xaml/dialogs/Text.xaml'))
    # Styles and theme brushes live in the main window's resources.
    $dlg.Resources.MergedDictionaries.Add($script:ZWindow.Resources)
    $dlg.Owner = $script:ZWindow
    $dlg.Title = $Title
    $dlg.FlowDirection = $script:ZWindow.FlowDirection
    $dlg.FontFamily = $script:ZWindow.FontFamily
    Update-ZText $dlg
    $dlg.FindName('Body').Text = $Text
    [void]$dlg.ShowDialog()
}

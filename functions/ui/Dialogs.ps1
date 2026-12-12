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

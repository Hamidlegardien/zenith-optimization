function Initialize-ZhomePage {
    # Called by Show-ZPage 'home' (name built as Initialize-Z<id>Page).
    param([Parameter(Mandatory)]$Page)
    $os = Get-ZCurrentOS
    $Page.FindName('OneClickButton').Add_Click({ Invoke-ZRecommended })
    $Page.FindName('HomeOS').Text = "Windows $($os.Major) $($os.Edition)"
    $Page.FindName('HomeVersion').Text = $os.DisplayVersion
    $Page.FindName('HomeBuild').Text = "$($os.Build).$($os.UBR)"
    $Page.FindName('HomeArch').Text = $os.Arch
    $Page.FindName('HomeAdmin').Text = Get-ZString $(if (Test-ZAdmin) { 'common.yes' } else { 'common.no' })
}

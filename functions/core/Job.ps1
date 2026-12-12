# Long actions run in a separate runspace so the window never freezes.
# The UI polls a synchronized hashtable with a DispatcherTimer: no PowerShell code ever runs on a foreign thread.
# shortcut: one job at a time (action buttons are disabled meanwhile), add a queue if Phase 3 installs need it.

$script:ZJob = $null

function New-ZJobPowerShell {
    # A [PowerShell] whose runspace knows every Zenith function and the shared state they need.
    $iss = [Management.Automation.Runspaces.InitialSessionState]::CreateDefault()
    $iss.ExecutionPolicy = 'Bypass'
    foreach ($f in Get-ChildItem function: | Where-Object Name -Match '^[A-Za-z]+-Z[A-Za-z]') {
        $iss.Commands.Add([Management.Automation.Runspaces.SessionStateFunctionEntry]::new($f.Name, $f.Definition))
    }
    foreach ($n in 'ZRoot', 'ZEmbedded', 'ZStrings', 'ZStringsEn', 'ZLang', 'ZLogFile', 'ZLogLines', 'ZSession',
        'ZOSInfo', 'ZRestorePointDone', 'ZTweaks', 'ZRequirementCache', 'ZApps', 'ZAppx') {
        $v = Get-Variable -Name $n -Scope Script -ValueOnly -ErrorAction SilentlyContinue
        $iss.Variables.Add([Management.Automation.Runspaces.SessionStateVariableEntry]::new($n, $v, ''))
    }
    [PowerShell]::Create($iss)
}

function Start-ZJob {
    # $OnComplete receives ($Result, $Errors, $Context) on the UI thread; $OnTick receives $Sync every 200 ms.
    # Returns $false if a job is already running.
    param(
        [Parameter(Mandatory)][string]$Command,
        [hashtable]$Parameters = @{},
        [hashtable]$Context = @{},
        [Parameter(Mandatory)][scriptblock]$OnComplete,
        [scriptblock]$OnTick
    )
    if ($script:ZJob) { return $false }
    $sync = [hashtable]::Synchronized(@{ Percent = 0; Status = ''; Items = [hashtable]::Synchronized(@{}) })
    $ps = New-ZJobPowerShell
    [void]$ps.AddCommand($Command).AddParameters($Parameters).AddParameter('Sync', $sync)
    $timer = [Windows.Threading.DispatcherTimer]::new()
    $timer.Interval = [TimeSpan]::FromMilliseconds(200)
    $script:ZJob = @{ PS = $ps; Handle = $ps.BeginInvoke(); Sync = $sync; Context = $Context; OnComplete = $OnComplete
        OnTick = $OnTick; Timer = $timer }
    $timer.Add_Tick({ Update-ZJob })
    $timer.Start()
    $true
}

function ConvertFrom-ZJobOutput {
    # One object stays an object (batch results); several stay a list (scans, latency tests).
    param([AllowNull()]$Output)
    $items = @($Output | ForEach-Object { $_ })
    if ($items.Count -eq 0) { return $null }
    if ($items.Count -eq 1) { return $items[0] }
    , $items
}

function Update-ZJob {
    $j = $script:ZJob
    if (-not $j) { return }
    $script:ZControls.Progress.Value = $j.Sync.Percent
    $script:ZControls.StatusText.Text = $j.Sync.Status
    if ($j.OnTick) {
        try { & $j.OnTick $j.Sync } catch { Write-ZLog "Job tick handler failed: $_" -Level WARN }
    }
    if (-not $j.Handle.IsCompleted) { return }

    $j.Timer.Stop()
    $script:ZJob = $null
    $result = $null
    $errors = @()
    try {
        $result = ConvertFrom-ZJobOutput $j.PS.EndInvoke($j.Handle)
        $errors = @($j.PS.Streams.Error)
    }
    catch { $errors = @($_) }
    finally {
        $j.PS.Runspace.Dispose()
        $j.PS.Dispose()
    }
    foreach ($e in $errors) { Write-ZLog "Job error: $e" -Level ERROR }
    if (-not $j.Context.Quiet) { Show-ZNotification (Get-ZString $(if ($errors) { 'notify.doneWithErrors' } else { 'notify.done' })) }
    try { & $j.OnComplete $result $errors $j.Context }
    catch { Write-ZLog "Job completion handler failed: $($_ | Out-String)" -Level ERROR }
}

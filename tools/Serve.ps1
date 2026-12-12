# Serves zenith.ps1 on http://localhost:<port>/ to test "irm | iex" locally. Any path returns the file.
param(
    [int]$Port = 8080,
    [string]$File = (Join-Path (Split-Path -Parent $PSScriptRoot) 'zenith.ps1')
)
$listener = [Net.HttpListener]::new()
$listener.Prefixes.Add("http://localhost:$Port/")
$listener.Start()
Write-Output "Serving $File on http://localhost:$Port/zenith.ps1"
try {
    while ($listener.IsListening) {
        $ctx = $listener.GetContext()
        $bytes = [IO.File]::ReadAllBytes($File)
        $ctx.Response.ContentType = 'text/plain; charset=utf-8'
        $ctx.Response.OutputStream.Write($bytes, 0, $bytes.Length)
        $ctx.Response.Close()
    }
}
finally { $listener.Stop() }

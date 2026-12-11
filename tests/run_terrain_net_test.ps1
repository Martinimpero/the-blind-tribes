# Two-instance networking test: a headless host and a headless client on localhost with a
# simulated 100 ms round trip. Exit 0 = every check on both sides passed.
#   ./tests/run_net_test.ps1 [-Latency 100]
param([int]$Latency = 100, [int]$Port = 24681)
$godot = $env:GODOT
if (-not $godot) {
    $godot = (Get-ChildItem "$env:LOCALAPPDATA\Microsoft\WinGet\Packages" -Recurse -Filter "*console.exe" -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -like "Godot*" } | Select-Object -First 1).FullName
}
if (-not $godot) { Write-Error "Godot not found. Set `$env:GODOT."; exit 2 }
$proj = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
$tmp = Join-Path $env:TEMP "blindtribes_tnet"
New-Item -ItemType Directory -Force $tmp | Out-Null
$hostArgs = @("--headless", "--path", "`"$proj`"", "res://terrain/terrain_net_test.tscn", "--", "--host", "--latency=$Latency", "--port=$Port")
$cliArgs  = @("--headless", "--path", "`"$proj`"", "res://terrain/terrain_net_test.tscn", "--", "--join=127.0.0.1", "--latency=$Latency", "--port=$Port")
$h = Start-Process $godot -ArgumentList $hostArgs -PassThru -NoNewWindow -RedirectStandardOutput "$tmp\host.txt" -RedirectStandardError "$tmp\host.err"
Start-Sleep -Seconds 3
$c = Start-Process $godot -ArgumentList $cliArgs -PassThru -NoNewWindow -RedirectStandardOutput "$tmp\client.txt" -RedirectStandardError "$tmp\client.err"
$null = $h.WaitForExit(60000); $null = $c.WaitForExit(60000)
if (-not $h.HasExited) { $h.Kill() }
if (-not $c.HasExited) { $c.Kill() }
$out = (Get-Content "$tmp\host.txt", "$tmp\client.txt", "$tmp\host.err", "$tmp\client.err" -ErrorAction SilentlyContinue)
$out | Where-Object { $_ -match "NETTEST|NET:|SCRIPT ERROR|^ERROR" -and $_ -notmatch "leaked" } | Write-Host
$bad = $out | Where-Object { $_ -match "NETTEST FAIL|SCRIPT ERROR|^ERROR:" -and $_ -notmatch "leaked|Pages in use|resources still in use" }
$done = ($out | Where-Object { $_ -match "NETTEST DONE" }).Count
if ($bad -or $done -ne 2) { Write-Host "`nNET TEST FAILED (finished sides: $done of 2)"; exit 1 }
Write-Host "`nNET TEST PASSED"
exit 0

# Lobby / session-flow test (M2): two headless instances on localhost. Exit 0 = all checks passed.
#   ./tests/run_lobby_test.ps1 [-Lost]    (-Lost: the host disappears and the guest must notice)
param([int]$Port = 24690, [switch]$Lost)
$godot = $env:GODOT
if (-not $godot) {
    $godot = (Get-ChildItem "$env:LOCALAPPDATA\Microsoft\WinGet\Packages" -Recurse -Filter "*console.exe" -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -like "Godot*" } | Select-Object -First 1).FullName
}
if (-not $godot) { Write-Error "Godot not found. Set `$env:GODOT."; exit 2 }
$proj = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
$tmp = Join-Path $env:TEMP "blindtribes_lobby"
New-Item -ItemType Directory -Force $tmp | Out-Null
$extra = @(); if ($Lost) { $extra = @("lostcase") }
$hostArgs = @("--headless", "--path", "`"$proj`"", "res://tests/lobby_flow_test.tscn", "--", "host", "--port=$Port") + $extra
$cliArgs  = @("--headless", "--path", "`"$proj`"", "res://tests/lobby_flow_test.tscn", "--", "client", "--port=$Port") + $extra
$h = Start-Process $godot -ArgumentList $hostArgs -PassThru -NoNewWindow -RedirectStandardOutput "$tmp\host.txt" -RedirectStandardError "$tmp\host.err"
Start-Sleep -Seconds 3
$c = Start-Process $godot -ArgumentList $cliArgs -PassThru -NoNewWindow -RedirectStandardOutput "$tmp\client.txt" -RedirectStandardError "$tmp\client.err"
$null = $h.WaitForExit(150000); $null = $c.WaitForExit(150000)
if (-not $h.HasExited) { $h.Kill() }
if (-not $c.HasExited) { $c.Kill() }
$out = (Get-Content "$tmp\host.txt", "$tmp\client.txt", "$tmp\host.err", "$tmp\client.err" -ErrorAction SilentlyContinue)
$out | Where-Object { $_ -match "LOBBYTEST|SCRIPT ERROR|^ERROR" -and $_ -notmatch "leaked" } | Write-Host
$bad = $out | Where-Object { $_ -match "LOBBYTEST FAIL|SCRIPT ERROR|^ERROR:" -and $_ -notmatch "leaked|Pages in use|resources still in use" }
$done = ($out | Where-Object { $_ -match "LOBBYTEST DONE" }).Count
if ($bad -or $done -ne 2) { Write-Host "`nLOBBY TEST FAILED (finished sides: $done of 2)"; exit 1 }
Write-Host "`nLOBBY TEST PASSED"
exit 0

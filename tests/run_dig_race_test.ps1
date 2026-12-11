# Terrain edits inside the playable game (M3 groundwork): two headless instances. Exit 0 = all checks passed.
#   ./tests/run_terrain_game_test.ps1
param([int]$Port = 24752, [int]$Latency = 0)
$godot = $env:GODOT
if (-not $godot) {
    $godot = (Get-ChildItem "$env:LOCALAPPDATA\Microsoft\WinGet\Packages" -Recurse -Filter "*console.exe" -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -like "Godot*" } | Select-Object -First 1).FullName
}
if (-not $godot) { Write-Error "Godot not found. Set `$env:GODOT."; exit 2 }
$proj = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
$tmp = Join-Path $env:TEMP "blindtribes_dr"
New-Item -ItemType Directory -Force $tmp | Out-Null
$extra = @(); if ($Latency -gt 0) { $extra = @("--latency=$Latency") }
$hostArgs = @("--headless", "--path", "`"$proj`"", "res://tests/terrain_dig_race_test.tscn", "--", "host", "--port=$Port") + $extra
$cliArgs  = @("--headless", "--path", "`"$proj`"", "res://tests/terrain_dig_race_test.tscn", "--", "client", "--port=$Port") + $extra
$h = Start-Process $godot -ArgumentList $hostArgs -PassThru -NoNewWindow -RedirectStandardOutput "$tmp\host.txt" -RedirectStandardError "$tmp\host.err"
Start-Sleep -Seconds 3
$c = Start-Process $godot -ArgumentList $cliArgs -PassThru -NoNewWindow -RedirectStandardOutput "$tmp\client.txt" -RedirectStandardError "$tmp\client.err"
$null = $h.WaitForExit(150000); $null = $c.WaitForExit(150000)
if (-not $h.HasExited) { $h.Kill() }
if (-not $c.HasExited) { $c.Kill() }
$out = (Get-Content "$tmp\host.txt", "$tmp\client.txt", "$tmp\host.err", "$tmp\client.err" -ErrorAction SilentlyContinue)
$out | Where-Object { $_ -match "RACETEST|SCRIPT ERROR|^ERROR" -and $_ -notmatch "leaked" } | Write-Host
$bad = $out | Where-Object { $_ -match "RACETEST FAIL|SCRIPT ERROR|^ERROR:" -and $_ -notmatch "leaked|Pages in use|resources still in use" }
$done = ($out | Where-Object { $_ -match "RACETEST DONE" }).Count
$fin = $out | Where-Object { $_ -match "RACETEST FINAL" } | ForEach-Object { ($_ -replace "^.*FINAL (host|client) ", "") } | Sort-Object -Unique
if ($fin.Count -ne 1) { Write-Host "TERRAINS DIFFER OR MISSING: $($fin -join ' | ')"; $bad = $true }
if ($bad -or $done -ne 2) { Write-Host "`nDIG RACE TEST FAILED (finished sides: $done of 2)"; exit 1 }
Write-Host "`nDIG RACE TEST PASSED"
exit 0

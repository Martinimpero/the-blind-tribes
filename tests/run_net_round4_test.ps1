# Four instances: one hunter (host) and three hiders (guests). Exit 0 = all checks passed.
#   ./tests/run_net_round4_test.ps1
param([int]$Port = 24698)
$godot = $env:GODOT
if (-not $godot) {
    $godot = (Get-ChildItem "$env:LOCALAPPDATA\Microsoft\WinGet\Packages" -Recurse -Filter "*console.exe" -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -like "Godot*" } | Select-Object -First 1).FullName
}
if (-not $godot) { Write-Error "Godot not found. Set `$env:GODOT."; exit 2 }
$proj = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
$tmp = Join-Path $env:TEMP "blindtribes_nr4"
New-Item -ItemType Directory -Force $tmp | Out-Null
$procs = @()
$h = Start-Process $godot -ArgumentList @("--headless", "--path", "`"$proj`"", "res://tests/net_round4_test.tscn", "--", "host", "--port=$Port") -PassThru -NoNewWindow -RedirectStandardOutput "$tmp\host.txt" -RedirectStandardError "$tmp\host.err"
$procs += $h
Start-Sleep -Seconds 3
foreach ($i in 1..3) {
    $procs += Start-Process $godot -ArgumentList @("--headless", "--path", "`"$proj`"", "res://tests/net_round4_test.tscn", "--", "client", "--port=$Port") -PassThru -NoNewWindow -RedirectStandardOutput "$tmp\c$i.txt" -RedirectStandardError "$tmp\c$i.err"
    Start-Sleep -Seconds 1
}
foreach ($p in $procs) { $null = $p.WaitForExit(240000) }
foreach ($p in $procs) { if (-not $p.HasExited) { $p.Kill() } }
$files = @("$tmp\host.txt", "$tmp\host.err") + (1..3 | ForEach-Object { "$tmp\c$_.txt"; "$tmp\c$_.err" })
$out = (Get-Content $files -ErrorAction SilentlyContinue)
$out | Where-Object { $_ -match "RND4|SCRIPT ERROR|^ERROR" -and $_ -notmatch "leaked" } | Write-Host
$bad = $out | Where-Object { $_ -match "RND4 FAIL|SCRIPT ERROR|^ERROR:" -and $_ -notmatch "leaked|Pages in use|resources still in use|max channels" }
$done = ($out | Where-Object { $_ -match "RND4 DONE" }).Count
if ($bad -or $done -ne 4) { Write-Host "`nNET ROUND 4 TEST FAILED (finished sides: $done of 4)"; exit 1 }
Write-Host "`nNET ROUND 4 TEST PASSED"
exit 0

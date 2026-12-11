# Simulated co-op session: two headless instances, a bot on each side plays a whole session on localhost with a
# simulated 100 ms round trip. Prints a transcript and the outcome.
#   ./tests/run_sim.ps1 [-Latency 100] [-Terrain SEED]   (-Terrain plays in a generated terrain cave)
param([int]$Latency = 100, [int]$Port = 24681, [int]$Terrain = -1)
$godot = $env:GODOT
if (-not $godot) {
    $godot = (Get-ChildItem "$env:LOCALAPPDATA\Microsoft\WinGet\Packages" -Recurse -Filter "*console.exe" -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -like "Godot*" } | Select-Object -First 1).FullName
}
if (-not $godot) { Write-Error "Godot not found. Set `$env:GODOT."; exit 2 }
$proj = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
$tmp = Join-Path $env:TEMP "blindtribes_net_$Port"
New-Item -ItemType Directory -Force $tmp | Out-Null
$hostArgs = @("--headless", "--path", "`"$proj`"", "--", "--host", "--sim", "--latency=$Latency", "--port=$Port") + $(if ($Terrain -ge 0) { @("--terrain=$Terrain") } else { @() })
$cliArgs  = @("--headless", "--path", "`"$proj`"", "--", "--join=127.0.0.1", "--sim", "--latency=$Latency", "--port=$Port") + $(if ($Terrain -ge 0) { @("--terrain=$Terrain") } else { @() })
$h = Start-Process $godot -ArgumentList $hostArgs -PassThru -NoNewWindow -RedirectStandardOutput "$tmp\host.txt" -RedirectStandardError "$tmp\host.err"
Start-Sleep -Seconds 3
$c = Start-Process $godot -ArgumentList $cliArgs -PassThru -NoNewWindow -RedirectStandardOutput "$tmp\client.txt" -RedirectStandardError "$tmp\client.err"
$null = $h.WaitForExit(500000); $null = $c.WaitForExit(30000)
if (-not $h.HasExited) { $h.Kill() }
if (-not $c.HasExited) { $c.Kill() }
$out = (Get-Content "$tmp\host.txt", "$tmp\host.err", "$tmp\client.txt", "$tmp\client.err" -ErrorAction SilentlyContinue)
$out | Where-Object { $_ -match "SIM |NET:|SCRIPT ERROR|^ERROR" -and $_ -notmatch "leaked" } | Write-Host
if ($out | Where-Object { $_ -match "SCRIPT ERROR|^ERROR:" -and $_ -notmatch "leaked|Pages in use|resources still in use" }) { exit 1 }

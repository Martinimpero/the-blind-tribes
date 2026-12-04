# Two-instance network test against the EXPORTED tester build (run tools/make_tester_build.ps1 first).
$exe = (Resolve-Path (Join-Path $PSScriptRoot "..\build\package\TheBlindTribes.exe")).Path
$tmp = Join-Path $env:TEMP "bt_exe"; New-Item -ItemType Directory -Force $tmp | Out-Null
$h = Start-Process $exe -ArgumentList @("--headless","--","--host","--net-test","--latency=100","--port=24780") -PassThru -RedirectStandardOutput "$tmp\h.txt" -RedirectStandardError "$tmp\h.err"
Start-Sleep -Seconds 4
$c = Start-Process $exe -ArgumentList @("--headless","--","--join=127.0.0.1","--net-test","--latency=100","--port=24780") -PassThru -RedirectStandardOutput "$tmp\c.txt" -RedirectStandardError "$tmp\c.err"
$null = $h.WaitForExit(90000); $null = $c.WaitForExit(30000)
if (-not $h.HasExited) { $h.Kill() }; if (-not $c.HasExited) { $c.Kill() }
Get-Content "$tmp\h.txt","$tmp\c.txt" | Where-Object { $_ -match "NETTEST (PASS|FAIL|DONE)" } | ForEach-Object { $_.Substring(0,[Math]::Min(110,$_.Length)) }

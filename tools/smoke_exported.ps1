# Unattended smoke test of the EXPORTED tester build: two instances of TheBlindTribes.exe on this machine, headless,
# host + guest play one very short round through lobby, ready, start, hiding, hunt and result. Exit 0 = both sides finished.
#   ./tools/smoke_exported.ps1 [-Zip build/BlindTribes-Playtest.zip] [-Port 24711]
param([string]$Zip = "build/BlindTribes-Playtest.zip", [int]$Port = 24711)
$root = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
$dir = Join-Path $env:TEMP "blindtribes_smoke"
if (Test-Path $dir) { Remove-Item -Recurse -Force $dir }
New-Item -ItemType Directory -Force $dir | Out-Null
Expand-Archive -Path (Join-Path $root $Zip) -DestinationPath $dir
$exe = Join-Path $dir "TheBlindTribes.exe"
$h = Start-Process $exe -ArgumentList @("--headless", "--", "--autoplay=host", "--port=$Port") -PassThru -NoNewWindow -RedirectStandardOutput "$dir\host.txt" -RedirectStandardError "$dir\host.err"
Start-Sleep -Seconds 4
$c = Start-Process $exe -ArgumentList @("--headless", "--", "--autoplay=join:127.0.0.1:$Port") -PassThru -NoNewWindow -RedirectStandardOutput "$dir\guest.txt" -RedirectStandardError "$dir\guest.err"
$null = $h.WaitForExit(90000); $null = $c.WaitForExit(90000)
if (-not $h.HasExited) { $h.Kill() }
if (-not $c.HasExited) { $c.Kill() }
$hostOut = Get-Content "$dir\host.txt", "$dir\host.err" -ErrorAction SilentlyContinue
$guestOut = Get-Content "$dir\guest.txt", "$dir\guest.err" -ErrorAction SilentlyContinue
($hostOut + $guestOut) | Where-Object { $_ -match "SMOKE|SCRIPT ERROR|^ERROR" -and $_ -notmatch "leaked|Pages in use|resources still in use" } | Write-Host
$ok = (($hostOut -match "SMOKE: done").Count -eq 1) -and (($guestOut -match "SMOKE: done").Count -eq 1)
$bad = ($hostOut + $guestOut) | Where-Object { $_ -match "SCRIPT ERROR" }
if (-not $ok -or $bad) { Write-Host "`nSMOKE TEST FAILED"; exit 1 }
Write-Host "`nSMOKE TEST PASSED"
exit 0

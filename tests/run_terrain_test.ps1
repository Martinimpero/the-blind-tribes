# Runs the headless test suite. Exit code 0 = all assertions passed AND no engine errors.
#   ./tests/run_tests.ps1                       (finds Godot under winget Packages)
#   $env:GODOT = "C:\path\to\godot.console.exe"; ./tests/run_tests.ps1
$godot = $env:GODOT
if (-not $godot) {
    $godot = (Get-ChildItem "$env:LOCALAPPDATA\Microsoft\WinGet\Packages" -Recurse -Filter "*console.exe" -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -like "Godot*" } | Select-Object -First 1).FullName
}
if (-not $godot) { Write-Error "Godot not found. Set `$env:GODOT."; exit 2 }
$out = & $godot --headless --path (Join-Path $PSScriptRoot "..") res://tests/terrain_test.tscn 2>&1 | ForEach-Object { "$_" }
$out | Write-Host
# Script/engine errors do not change Godot's exit code, so scan for them (leak noise at exit is ignored).
$errors = $out | Where-Object { $_ -match "SCRIPT ERROR|^ERROR:" -and $_ -notmatch "leaked|BUG: Unreferenced|Pages in use|resources still in use" }
if ($errors) { Write-Host "`nEngine errors found:"; $errors | Write-Host; exit 1 }
exit $LASTEXITCODE

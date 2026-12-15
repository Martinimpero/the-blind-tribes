# Builds the tester package: build\BlindTribes-Playtest.zip (single exe + Play.bat + handout; the old handcrafted launchers started the retired co-op game and are gone).
# Needs Godot 4.7.2 with its export templates installed (they are).
$godot = $env:GODOT
if (-not $godot) {
    $godot = (Get-ChildItem "$env:LOCALAPPDATA\Microsoft\WinGet\Packages" -Recurse -Filter "*console.exe" -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -like "Godot*" } | Select-Object -First 1).FullName
}
$root = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
$pkg = Join-Path $root "build\package"
Remove-Item $pkg -Recurse -Force -ErrorAction SilentlyContinue
New-Item -ItemType Directory -Force $pkg | Out-Null
& $godot --headless --path $root --export-release "Windows Desktop" (Join-Path $pkg "TheBlindTribes.exe") | Out-Null
Set-Content (Join-Path $pkg "Play.bat") "@echo off`r`nstart `"`" TheBlindTribes.exe" -Encoding ascii
Copy-Item (Join-Path $root "docs\PLAYTEST.md") (Join-Path $pkg "README-PLAYTEST.txt")
Copy-Item (Join-Path $root "docs\SESSION_SETUP.md") (Join-Path $pkg "SESSION_SETUP.txt")
Copy-Item (Join-Path $root "docs\VOICE.md") (Join-Path $pkg "VOICE.txt")
$zip = Join-Path $root "build\BlindTribes-Playtest.zip"
Remove-Item $zip -Force -ErrorAction SilentlyContinue
Compress-Archive -Path "$pkg\*" -DestinationPath $zip
Write-Host "Built $zip"

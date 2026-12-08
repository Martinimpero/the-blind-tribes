# Builds the tester package: build\BlindTribes-Playtest.zip (single exe + launchers + handout).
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
Set-Content (Join-Path $pkg "Host.bat") "@echo off`r`nstart `"`" TheBlindTribes.exe -- --host" -Encoding ascii
Set-Content (Join-Path $pkg "Join.bat") "@echo off`r`nset /p IP=Host IP address (127.0.0.1 if same PC): `r`nstart `"`" TheBlindTribes.exe -- --join=%IP%" -Encoding ascii
Set-Content (Join-Path $pkg "Solo.bat") "@echo off`r`nstart `"`" TheBlindTribes.exe -- --solo" -Encoding ascii
Set-Content (Join-Path $pkg "Menu.bat") "@echo off`r`nstart `"`" TheBlindTribes.exe" -Encoding ascii
Set-Content (Join-Path $pkg "Host-Terrain.bat") "@echo off`r`nstart `"`" TheBlindTribes.exe -- --host --terrain=1" -Encoding ascii
Set-Content (Join-Path $pkg "Join-Terrain.bat") "@echo off`r`nset /p IP=Host IP address (127.0.0.1 if same PC): `r`nstart `"`" TheBlindTribes.exe -- --join=%IP% --terrain=1" -Encoding ascii
Copy-Item (Join-Path $root "docs\PLAYTEST.md") (Join-Path $pkg "README-PLAYTEST.txt")
$zip = Join-Path $root "build\BlindTribes-Playtest.zip"
Remove-Item $zip -Force -ErrorAction SilentlyContinue
Compress-Archive -Path "$pkg\*" -DestinationPath $zip
Write-Host "Built $zip"

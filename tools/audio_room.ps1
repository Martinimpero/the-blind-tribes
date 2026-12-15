# DEV: opens two copies of the game side by side on this PC, joined to each other in the audio test room (no hunter, everybody is a
# hider, no timer), so you can test the voices with yourself. Use HEADPHONES. Just talk (open mic; only the focused window transmits); the other
# window is the listener (click it to move that player). F8 = your voice as the hunter's growl; chitter = what a hunter would hear.
#   ./tools/audio_room.ps1 [-Exe path\to\TheBlindTribes.exe]   (default: the Godot project, run through the editor build)
param([string]$Exe = "", [int]$Port = 24733)
$root = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
if ($Exe -ne "") {
    $run = $Exe; $pre = @()
} else {
    $run = (Get-ChildItem "$env:LOCALAPPDATA\Microsoft\WinGet\Packages" -Recurse -Filter "Godot_v*win64.exe" -ErrorAction SilentlyContinue | Select-Object -First 1).FullName
    $pre = @("--path", $root)
}
$common = @("--audio-room", "--port=$Port")
Start-Process $run -ArgumentList ($pre + @("--position", "0,60", "--resolution", "960x540", "--") + $common + @("--autoplay=host"))
Start-Sleep -Seconds 4
Start-Process $run -ArgumentList ($pre + @("--position", "960,60", "--resolution", "960x540", "--") + $common + @("--autoplay=join:127.0.0.1:$Port"))
Write-Host "Two windows are starting. Headphones on. Just talk: the focused window is the speaker."

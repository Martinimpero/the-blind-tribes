# Starts one side of a co-op session.
#   ./play_coop.ps1 host [-Latency 100]
#   ./play_coop.ps1 join 192.168.1.20 [-Latency 100]     (use 127.0.0.1 on the same PC)
#   ./play_coop.ps1 bot [127.0.0.1] [-Latency 100]       a bot plays the second player (no window; log in the TEMP folder, blindtribes_bot.txt)
param([Parameter(Mandatory)][ValidateSet("host", "join", "bot")][string]$Role, [string]$Ip = "127.0.0.1", [int]$Latency = 0)

function Find-Godot([string]$Pattern) {
    if ($env:GODOT) { return $env:GODOT }
    return (Get-ChildItem "$env:LOCALAPPDATA\Microsoft\WinGet\Packages" -Recurse -Filter "*.exe" -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -like $Pattern } | Select-Object -First 1).FullName
}

$proj = $PSScriptRoot
$quotedProj = '"' + $proj + '"'

if ($Role -eq "bot") {
    $godot = Find-Godot "Godot*console.exe"
    $log = Join-Path $env:TEMP "blindtribes_bot.txt"
    Start-Process $godot -ArgumentList @("--headless", "--path", $quotedProj, "--", "--join=$Ip", "--bot", "--latency=$Latency") -WindowStyle Hidden -RedirectStandardOutput $log
    Write-Host "Bot started (joins $Ip). Log: $log"
    return
}

$godot = Find-Godot "Godot*win64.exe"
$net = if ($Role -eq "host") { "--host" } else { "--join=$Ip" }
Start-Process $godot -ArgumentList @("--path", $quotedProj, "--", $net, "--latency=$Latency")

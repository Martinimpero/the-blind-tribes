# Starts one side of a co-op session (a window, not headless).
#   ./play_coop.ps1 host [-Latency 100]
#   ./play_coop.ps1 join 192.168.1.20 [-Latency 100]     (use 127.0.0.1 on the same PC)
#   ./play_coop.ps1 bot [127.0.0.1] [-Latency 100]       a bot plays the second player (no window; log in the TEMP folder, blindtribes_bot.txt)
param([Parameter(Mandatory)][ValidateSet("host", "join", "bot")][string]$Role, [string]$Ip = "127.0.0.1", [int]$Latency = 0)
$godot = $env:GODOT
if (-not $godot) {
    $godot = (Get-ChildItem "$env:LOCALAPPDATA\Microsoft\WinGet\Packages" -Recurse -Filter "*.exe" -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -like "Godot*win64.exe" } | Select-Object -First 1).FullName
}
$proj = $PSScriptRoot
if ($Role -eq "bot") {
    $console = (Get-ChildItem "$env:LOCALAPPDATA\Microsoft\WinGet\Packages" -Recurse -Filter "*console.exe" -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -like "Godot*" } | Select-Object -First 1).FullName
    $log = Join-Path $env:TEMP "blindtribes_bot.txt"
    Start-Process $console -ArgumentList @("--headless", "--path", "`\"$proj`\"", "--", "--join=$Ip", "--bot", "--latency=$Latency") -WindowStyle Hidden -RedirectStandardOutput $log
    Write-Host "Bot started (joins $Ip). Log: $log"
    return
}
$net = if ($Role -eq "host") { "--host" } else { "--join=$Ip" }
Start-Process $godot -ArgumentList @("--path", "`"$proj`"", "--", $net, "--latency=$Latency")

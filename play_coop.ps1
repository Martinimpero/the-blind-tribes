# Starts one side of a co-op session (a window, not headless).
#   ./play_coop.ps1 host [-Latency 100]
#   ./play_coop.ps1 join 192.168.1.20 [-Latency 100]     (use 127.0.0.1 on the same PC)
param([Parameter(Mandatory)][ValidateSet("host", "join")][string]$Role, [string]$Ip = "127.0.0.1", [int]$Latency = 0)
$godot = $env:GODOT
if (-not $godot) {
    $godot = (Get-ChildItem "$env:LOCALAPPDATA\Microsoft\WinGet\Packages" -Recurse -Filter "*.exe" -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -like "Godot*win64.exe" } | Select-Object -First 1).FullName
}
$proj = $PSScriptRoot
$net = if ($Role -eq "host") { "--host" } else { "--join=$Ip" }
Start-Process $godot -ArgumentList @("--path", "`"$proj`"", "--", $net, "--latency=$Latency")

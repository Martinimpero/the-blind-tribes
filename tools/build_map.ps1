# Authors and bakes a Blender-sourced map into maps/<name>.btmap (and art/maps/<name>.blend).
#   ./tools/build_map.ps1 [-Name cathedral]
param([string]$Name = "cathedral")
$blender = $env:BLENDER
if (-not $blender) { $blender = (Get-ChildItem "C:\Program Files\Blender Foundation" -Recurse -Filter blender.exe -ErrorAction SilentlyContinue | Sort-Object FullName -Descending | Select-Object -First 1).FullName }
if (-not $blender) { Write-Error "Blender not found. Set `$env:BLENDER."; exit 2 }
$proj = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
& $blender -b --python (Join-Path $PSScriptRoot "blender\$Name.py") -- $proj

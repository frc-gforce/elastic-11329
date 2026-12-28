# Builds dist\GForce-Elastic.zip: the Windows build + VC++ runtime + a
# double-click installer, ready to send to another driver station laptop.
# Usage (after `flutter build windows --release`):
#   powershell -ExecutionPolicy Bypass -File tools\make-package.ps1
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
$build = Join-Path $root 'build\windows\x64\runner\Release'
if (-not (Test-Path (Join-Path $build 'elastic_dashboard.exe'))) {
    throw "No build found at $build. Run: flutter build windows --release"
}

$dist = Join-Path $root 'dist'
$stage = Join-Path $dist 'GForce-Elastic'
if (Test-Path $stage) { Remove-Item $stage -Recurse -Force }
New-Item -ItemType Directory -Force $stage | Out-Null

Copy-Item $build (Join-Path $stage 'app') -Recurse

# Ship the Visual C++ runtime next to the exe (like stock WPILib Elastic) so it
# runs on laptops without the VC++ redistributable.
$vcSource = @('C:\Users\Public\wpilib\2026\elastic.original', 'C:\Windows\System32') |
    Where-Object { Test-Path (Join-Path $_ 'vcruntime140.dll') } | Select-Object -First 1
foreach ($dll in 'concrt140', 'msvcp140', 'msvcp140_1', 'msvcp140_2', 'msvcp140_atomic_wait',
                 'msvcp140_codecvt_ids', 'vcruntime140', 'vcruntime140_1', 'vcruntime140_threads') {
    $src = Join-Path $vcSource "$dll.dll"
    if (Test-Path $src) { Copy-Item $src (Join-Path $stage 'app') }
}

Copy-Item (Join-Path $PSScriptRoot 'package\*') $stage

$zip = Join-Path $dist 'GForce-Elastic.zip'
if (Test-Path $zip) { Remove-Item $zip -Force }
Compress-Archive -Path $stage -DestinationPath $zip -CompressionLevel Optimal
Remove-Item $stage -Recurse -Force

$mb = [math]::Round((Get-Item $zip).Length / 1MB, 1)
Write-Host "Package ready: $zip ($mb MB)"

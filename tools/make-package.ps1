# Builds the Windows app + VC++ runtime, ready for another driver station laptop, as
#   dist\GForce-Elastic-Setup.exe  one file that installs it (needs Inno Setup 6)
#   dist\GForce-Elastic.zip        the same without an installer program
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

$iscc = @("${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe", "$env:LOCALAPPDATA\Programs\Inno Setup 6\ISCC.exe") |
    Where-Object { Test-Path $_ } | Select-Object -First 1
if ($iscc) {
    $info = (Get-Item (Join-Path $build 'elastic_dashboard.exe')).VersionInfo
    $version = '{0}.{1}.{2}' -f $info.FileMajorPart, $info.FileMinorPart, $info.FileBuildPart
    & $iscc /Qp "/DAppDir=$stage\app" "/DOutDir=$dist" "/DVersion=$version" (Join-Path $PSScriptRoot 'installer.iss')
    if ($LASTEXITCODE -ne 0) { throw 'Inno Setup failed' }
    Write-Host "Installer ready: $(Join-Path $dist 'GForce-Elastic-Setup.exe')"
} elseif ($env:CI) {
    throw 'Inno Setup 6 is missing'
} else {
    Write-Host 'No installer exe: Inno Setup 6 is not on this computer (GitHub makes it).'
}
Remove-Item $stage -Recurse -Force

$mb = [math]::Round((Get-Item $zip).Length / 1MB, 1)
Write-Host "Package ready: $zip ($mb MB)"

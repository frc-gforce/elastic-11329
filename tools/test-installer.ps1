# Installs GForce-Elastic-Setup.exe, starts the app and removes it again. GitHub runs this before every release.
# It changes C:\Users\Public\wpilib, so it only runs on GitHub.
$ErrorActionPreference = 'Stop'
if (-not $env:CI) { throw 'Only for GitHub: it installs and removes programs.' }
$setup = Join-Path (Split-Path $PSScriptRoot) 'dist\GForce-Elastic-Setup.exe'
$wpilib = 'C:\Users\Public\wpilib\2026\elastic'
$app = "$env:LOCALAPPDATA\Programs\G-Force Elastic"

function Check($what, $ok) {
    if (-not $ok) { throw "FAIL $what" }
    Write-Host "PASS $what"
}
function Run($file, $arguments) {
    $process = Start-Process $file $arguments -PassThru -Wait
    Check "$(Split-Path $file -Leaf) ends well ($($process.ExitCode))" ($process.ExitCode -eq 0)
}
$quiet = '/VERYSILENT', '/SUPPRESSMSGBOXES', '/NORESTART'

# A WPILib with its own Elastic
New-Item -ItemType Directory -Force $wpilib | Out-Null
Set-Content "$wpilib\original.txt" 'from WPILib'

Run $setup ($quiet + '/TASKS=desktopicon,driverstation')
Check 'the app is installed' (Test-Path "$app\elastic_dashboard.exe")
Check 'with its data' (Test-Path "$app\data\app.so")
Check 'with the VC++ runtime' (Test-Path "$app\vcruntime140.dll")
Check 'the Driver Station gets it too' (Test-Path "$wpilib\elastic_dashboard.exe")
Check 'the Elastic of WPILib is kept' (Test-Path "$wpilib.original\original.txt")
Check 'there is a shortcut' (Test-Path "$([Environment]::GetFolderPath('Desktop'))\G-Force Elastic.lnk")

foreach ($exe in "$app\elastic_dashboard.exe", "$wpilib\elastic_dashboard.exe") {
    $process = Start-Process $exe -PassThru
    Start-Sleep 8
    Check "$exe starts and stays open" (-not $process.HasExited)
    $process | Stop-Process -Force
    Start-Sleep 1
}

Run $setup ($quiet + '/TASKS=desktopicon,driverstation')
Check 'an update keeps the Elastic of WPILib' (Test-Path "$wpilib.original\original.txt")

Run "$app\unins000.exe" $quiet
Start-Sleep 3
Check 'removing it removes the app' (-not (Test-Path "$app\elastic_dashboard.exe"))
Check 'and WPILib has its own Elastic again' ((Test-Path "$wpilib\original.txt") -and -not (Test-Path "$wpilib.original"))
Write-Host 'ALL PASSED'

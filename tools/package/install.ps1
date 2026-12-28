# Installs G-Force Elastic where the Driver Station looks for Elastic.
# Run it with Install.bat (double-click). Needs WPILib 2026 or newer.
param(
    # WPILib folders to install into. Default: every installed year since 2026.
    [string[]]$Target
)
$ErrorActionPreference = 'Stop'
$app = Join-Path $PSScriptRoot 'app'

if (-not (Test-Path (Join-Path $app 'elastic_dashboard.exe'))) {
    throw "The 'app' folder is missing. Extract the whole zip first, then run Install.bat from the extracted folder."
}
if (-not $Target) {
    $Target = Get-ChildItem 'C:\Users\Public\wpilib' -Directory -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -match '^20\d\d$' -and [int]$_.Name -ge 2026 } |
        ForEach-Object { Join-Path $_.FullName 'elastic' }
}
if (-not $Target) {
    throw 'WPILib 2026 or newer was not found. Install WPILib first, then run this again.'
}

# Only close the Elastic that is about to be replaced
$running = Get-Process elastic_dashboard -ErrorAction SilentlyContinue | Where-Object {
    $path = $_.Path
    $path -and ($Target | Where-Object { $path.StartsWith("$_\", 'OrdinalIgnoreCase') })
}
if ($running) {
    Write-Host 'Closing Elastic...'
    $running | ForEach-Object { $_.CloseMainWindow() | Out-Null }
    $running | Wait-Process -Timeout 8 -ErrorAction SilentlyContinue
    $running | Where-Object { -not $_.HasExited } | Stop-Process -Force
    Start-Sleep -Seconds 1
}

foreach ($folder in $Target) {
    $backup = "$folder.original"
    if ((Test-Path $folder) -and -not (Test-Path $backup)) {
        Write-Host "Backing up the original Elastic to $backup"
        Copy-Item $folder $backup -Recurse
    }
    if (Test-Path $folder) { Remove-Item $folder -Recurse -Force }
    Copy-Item $app $folder -Recurse

    # Files from a downloaded zip are marked "from the internet"; clear that so
    # Windows doesn't block the app when the Driver Station starts it.
    Get-ChildItem $folder -Recurse -File | Unblock-File
    Write-Host "Installed G-Force Elastic to $folder"
}
Write-Host ''
Write-Host 'In the Driver Station: Setup tab -> Dashboard Type -> Elastic.'

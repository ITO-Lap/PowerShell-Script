$ErrorActionPreference = 'Stop'
$minVersion = [version]'26.05'
$paths = @(
    'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*',
    'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*'
)

function Get-OutdatedSevenZip {
    Get-ItemProperty $paths -ErrorAction SilentlyContinue |
        Where-Object { $_.DisplayName -like '7-Zip*' } |
        Where-Object {
            # Pull the first dotted version number out of DisplayVersion (handles "24.09", "24.09.00.0", etc.)
            $m = [regex]::Match([string]$_.DisplayVersion, '\d+(\.\d+)+')
            if (-not $m.Success) { return $true }   # unknown version -> treat as outdated
            [version]$m.Value -lt $minVersion
        }
}

$apps = @(Get-OutdatedSevenZip)

if ($apps.Count -eq 0) {
    Write-Output "No 7-Zip versions below $minVersion found"
    exit 0
}

# Close running instances so files aren't locked
Get-Process -Name 7zFM, 7zG, 7z -ErrorAction SilentlyContinue | Stop-Process -Force

foreach ($app in $apps) {
    try {
        $us = $app.UninstallString
        if ($app.WindowsInstaller -eq 1 -or $us -match 'msiexec') {
            # MSI install: PSChildName is the product code GUID
            $p = Start-Process msiexec.exe -ArgumentList "/x $($app.PSChildName) /qn /norestart" -Wait -PassThru
        }
        else {
            # EXE install: _?= forces Uninstall.exe to run synchronously
            $exe = $us -replace '"', ''
            $dir = Split-Path $exe -Parent
            $p = Start-Process $exe -ArgumentList "/S", "_?=$dir" -Wait -PassThru
            if (Test-Path $dir) { Remove-Item $dir -Recurse -Force -ErrorAction SilentlyContinue }
        }
        Write-Output "Uninstalled $($app.DisplayName) $($app.DisplayVersion) (exit $($p.ExitCode))"
    }
    catch {
        Write-Output "Failed to uninstall $($app.DisplayName): $_"
    }
}

# Verify
$left = @(Get-OutdatedSevenZip)
if ($left.Count -gt 0) { Write-Output "7-Zip below $minVersion still present"; exit 1 }
exit 0
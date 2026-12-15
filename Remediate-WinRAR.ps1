$ErrorActionPreference = 'Stop'
$paths = @(
    'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*',
    'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*'
)

# Close running instances so files aren't locked
Get-Process -Name WinRAR, Rar, UnRAR -ErrorAction SilentlyContinue | Stop-Process -Force

$apps = Get-ItemProperty $paths -ErrorAction SilentlyContinue |
        Where-Object { $_.DisplayName -like 'WinRAR*' }

foreach ($app in $apps) {
    try {
        $us = $app.UninstallString
        if ($app.WindowsInstaller -eq 1 -or $us -match 'msiexec') {
            $p = Start-Process msiexec.exe -ArgumentList "/x $($app.PSChildName) /qn /norestart" -Wait -PassThru
        }
        else {
            # EXE install: WinRAR's uninstaller supports /S for silent
            $exe = ($us -replace '"', '').Trim()
            $p = Start-Process $exe -ArgumentList '/S' -Wait -PassThru
        }
        Write-Output "Uninstalled $($app.DisplayName) $($app.DisplayVersion) (exit $($p.ExitCode))"
    }
    catch {
        Write-Output "Failed to uninstall $($app.DisplayName): $_"
    }
}

# Clean up leftover install folders
foreach ($d in "$env:ProgramFiles\WinRAR", "${env:ProgramFiles(x86)}\WinRAR") {
    if (Test-Path $d) { Remove-Item $d -Recurse -Force -ErrorAction SilentlyContinue }
}

# Verify
$left = Get-ItemProperty $paths -ErrorAction SilentlyContinue |
        Where-Object { $_.DisplayName -like 'WinRAR*' }
if ($left) { Write-Output "WinRAR still present"; exit 1 }
exit 0
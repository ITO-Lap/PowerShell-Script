$minVersion = [version]'11.0.24'
$paths = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*',
         'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*'
$failed = $false

try {
    $old = Get-ItemProperty $paths -ErrorAction SilentlyContinue |
        Where-Object { $_.DisplayName -like 'Apache Tomcat*' } |
        Where-Object {
            $v = $null
            -not [version]::TryParse($_.DisplayVersion, [ref]$v) -or $v -lt $minVersion
        }

    foreach ($app in $old) {
        $cmd = $app.UninstallString
        if (-not $cmd) { Write-Output "No uninstall string: $($app.DisplayName)"; $failed = $true; continue }

        # Tomcat's installer is NSIS-based: path to Uninstall.exe, silent switch is /S
        $exe = ($cmd -replace '^"?([^"]+?\.exe)"?.*$', '$1')
        $dir = Split-Path $exe -Parent

        if (-not (Test-Path $exe)) { Write-Output "Uninstaller missing: $exe"; $failed = $true; continue }

        # _?= makes the NSIS uninstaller run in place so -Wait actually waits
        $p = Start-Process -FilePath $exe -ArgumentList "/S _?=$dir" -Wait -PassThru
        Write-Output "$($app.DisplayName) $($app.DisplayVersion): exit code $($p.ExitCode)"

        if ($p.ExitCode -ne 0) { $failed = $true; continue }
        Remove-Item $exe -Force -ErrorAction SilentlyContinue
    }

    if ($failed) { exit 1 }
    exit 0
}
catch {
    Write-Output "Error: $($_.Exception.Message)"
    exit 1
}
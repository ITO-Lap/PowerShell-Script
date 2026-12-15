param(
    # Update    = upgrade in place via winget (default)
    # Uninstall = remove outdated Git for Windows
    [ValidateSet('Update', 'Uninstall')]
    [string]$Action = 'Update',

    # In Update mode, uninstall if the upgrade fails to bring Git up to the minimum version
    [switch]$UninstallOnFailure
)

$ErrorActionPreference = 'Stop'
$minVersion = [version]'2.56.0.2'
$paths = @(
    'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*',
    'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*',
    'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*'
)

function ConvertTo-GitVersion([string]$raw) {
    # Normalise "2.47.1.windows.2" -> 2.47.1.2; "2.47.1" -> 2.47.1
    $m = [regex]::Match(($raw -replace '\.windows\.', '.'), '\d+(\.\d+)+')
    if ($m.Success) { [version]$m.Value } else { $null }
}

function Get-OutdatedGit {
    Get-ItemProperty $paths -ErrorAction SilentlyContinue |
        Where-Object { $_.DisplayName -eq 'Git' -or $_.PSChildName -eq 'Git_is1' } |
        Where-Object {
            $v = ConvertTo-GitVersion $_.DisplayVersion
            ($null -eq $v) -or ($v -lt $minVersion)   # unknown version -> treat as outdated
        }
}

function Uninstall-Git($app) {
    $exe = ($app.UninstallString -replace '"', '').Trim()
    $p = Start-Process $exe -ArgumentList '/VERYSILENT', '/NORESTART', '/SUPPRESSMSGBOXES' -Wait -PassThru
    Write-Output "Uninstalled $($app.DisplayName) $($app.DisplayVersion) (exit $($p.ExitCode))"
}

function Get-Winget {
    $cmd = Get-Command winget.exe -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
    # SYSTEM context (Intune/SCCM) doesn't have winget on PATH
    $found = Get-ChildItem "$env:ProgramFiles\WindowsApps\Microsoft.DesktopAppInstaller_*_8wekyb3d8bbwe\winget.exe" `
                -ErrorAction SilentlyContinue | Sort-Object FullName -Descending | Select-Object -First 1
    if ($found) { $found.FullName }
}

$apps = @(Get-OutdatedGit)
if ($apps.Count -eq 0) {
    Write-Output "No Git versions below $minVersion found"
    exit 0
}

# Close Git processes running from the install location so files aren't locked
foreach ($app in $apps) {
    $dir = $app.InstallLocation
    if ($dir) {
        Get-Process -ErrorAction SilentlyContinue |
            Where-Object { $_.Path -and $_.Path -like "$($dir.TrimEnd('\'))\*" } |
            Stop-Process -Force -ErrorAction SilentlyContinue
    }
}

if ($Action -eq 'Update') {
    try {
        $winget = Get-Winget
        if (-not $winget) { throw "winget not found" }
        $wargs = 'upgrade', '--id', 'Git.Git', '--exact', '--silent', '--force',
                 '--accept-package-agreements', '--accept-source-agreements'
        $p = Start-Process $winget -ArgumentList $wargs -Wait -PassThru -NoNewWindow
        Write-Output "winget upgrade Git.Git (exit $($p.ExitCode))"
    }
    catch {
        Write-Output "Update failed: $_"
    }
}

$left = @(Get-OutdatedGit)

if ($left.Count -gt 0 -and ($Action -eq 'Uninstall' -or $UninstallOnFailure)) {
    foreach ($app in $left) {
        try { Uninstall-Git $app }
        catch { Write-Output "Failed to uninstall $($app.DisplayName) $($app.DisplayVersion): $_" }
    }
    $left = @(Get-OutdatedGit)
}

# Verify
if ($left.Count -gt 0) { Write-Output "Git below $minVersion still present"; exit 1 }
Write-Output "Git is compliant (>= $minVersion) or removed"
exit 0

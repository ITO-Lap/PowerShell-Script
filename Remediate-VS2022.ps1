$logDir = "$env:ProgramData\VSUpdate"
New-Item $logDir -ItemType Directory -Force | Out-Null
Start-Transcript "$logDir\update_$(Get-Date -f yyyyMMdd_HHmmss).log" | Out-Null

$base      = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer"
$setup     = "$base\setup.exe"
$vswhere   = "$base\vswhere.exe"

# Don't update under an open IDE or running installer; retry next cycle
if (Get-Process devenv, vs_installer, setup -ErrorAction SilentlyContinue) {
    Write-Output "VS or installer running, skipping this cycle"
    Stop-Transcript | Out-Null; exit 1
}

# 1. Update the Installer itself
$p = Start-Process $setup -ArgumentList "/update --quiet --norestart" -Wait -PassThru
Write-Output "Installer update exit code: $($p.ExitCode)"

# 2. Update each VS 2022 instance
$instances = & $vswhere -version "[17.0,18.0)" -products * -format json | ConvertFrom-Json
$final = 0
foreach ($i in $instances) {
    Write-Output "Updating $($i.displayName) at $($i.installationPath)"
    $args = "update --installPath `"$($i.installationPath)`" --quiet --norestart --force"
    $p = Start-Process $setup -ArgumentList $args -Wait -PassThru
    Write-Output "Exit code: $($p.ExitCode)"
    if ($p.ExitCode -notin 0, 3010) { $final = $p.ExitCode }
}

Stop-Transcript | Out-Null
exit $final   # 0 = ok, 3010 treated as success (reboot pending)
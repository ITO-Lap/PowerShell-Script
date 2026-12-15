$ErrorActionPreference = 'Continue'
$TargetVersion = [version]'18.12.1'
$TimeoutSec    = 1500   # stay under Intune's ~30 min script limit

# OPTIONAL: path to a fixed-version bootstrapper (e.g. vs_professional.exe for 18.12.1)
# on a share or local cache. Leave empty to use the installer's normal update channel.
$Bootstrapper  = ''

$LogDir  = 'C:\ProgramData\Zinnia\Logs'
$Log     = Join-Path $LogDir 'VS2026-Update.log'
$VsRoot  = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer'
$vswhere = Join-Path $VsRoot 'vswhere.exe'
$setup   = Join-Path $VsRoot 'setup.exe'

New-Item -ItemType Directory -Path $LogDir -Force | Out-Null
function Log($m) { "$(Get-Date -Format s) $m" | Add-Content -Path $Log; Write-Output $m }

function Get-Outdated {
    @(& $vswhere -all -prerelease -products * -format json | ConvertFrom-Json |
        Where-Object {
            $_.installationVersion -like '18.*' -and
            $_.catalog.productDisplayVersion -match '^\d+\.\d+\.\d+' -and
            [version]$Matches[0] -lt $TargetVersion
        })
}

function Invoke-Installer($exe, $argList, $tag) {
    $out = Join-Path $LogDir "$tag-stdout.log"
    $err = Join-Path $LogDir "$tag-stderr.log"
    $p = Start-Process -FilePath $exe -ArgumentList $argList -PassThru -WindowStyle Hidden `
         -RedirectStandardOutput $out -RedirectStandardError $err
    if (-not $p.WaitForExit($TimeoutSec * 1000)) {
        Log "$tag timed out after $TimeoutSec s; leaving it running, will re-evaluate next cycle"
        return -1
    }
    return $p.ExitCode
}

try {
    if (-not ((Test-Path $vswhere) -and (Test-Path $setup))) { Log 'VS Installer not found'; exit 0 }

    $targets = Get-Outdated
    if ($targets.Count -eq 0) { Log 'Nothing to update'; exit 0 }

    # Avoid colliding with a running installer
    $busy = Get-Process -Name setup, vs_installer, vs_installershell, vs_bootstrapper, vs_professional, vs_enterprise, vs_community -ErrorAction SilentlyContinue |
            Where-Object { $_.Path -like '*Microsoft Visual Studio*' -or $_.Path -like '*vs_*' }
    if ($busy) { Log 'Installer already running; retry next cycle'; exit 1 }

    # Disk space
    $free = (Get-PSDrive -Name ($env:SystemDrive.TrimEnd(':'))).Free / 1GB
    if ($free -lt 15) { Log "Only $([int]$free) GB free on system drive; aborting"; exit 1 }

    # Pending reboot (informational)
    if (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending') {
        Log 'WARNING: Windows reboot pending; this can block the update'
    }

    # Close VS and related processes
    'devenv','msbuild','VBCSCompiler','vcpkgsrv','ServiceHub*','Microsoft.ServiceHub*','PerfWatson2',
    'vstest.console','testhost*','MSBuildTaskHost','Microsoft.VisualStudio.Setup.Service' | ForEach-Object {
        Get-Process -Name $_ -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
    }

    # Connectivity pre-check (SYSTEM account, no proxy auth)
    if (-not $Bootstrapper) {
        try { Invoke-WebRequest 'https://aka.ms/vs/18/stable/channel' -UseBasicParsing -TimeoutSec 30 | Out-Null; Log 'Channel reachable' }
        catch { Log "WARNING: cannot reach VS channel as SYSTEM: $($_.Exception.Message)" }
    }

    # Step 1: update the installer itself (best effort)
    $rc = Invoke-Installer $setup @('update','--installerOnly','--quiet','--norestart') 'installer-update'
    Log "Installer self-update exit code: $rc"

    # Step 2: update each VS 2026 instance
    $reboot = $false
    foreach ($i in $targets) {
        $path = $i.installationPath
        Log "Updating $($i.displayName) $($i.catalog.productDisplayVersion) at $path"

        if ($Bootstrapper -and (Test-Path $Bootstrapper)) {
            $rc = Invoke-Installer $Bootstrapper @('update','--installPath',"`"$path`"",'--quiet','--norestart','--force') 'product-update'
        } else {
            $rc = Invoke-Installer $setup @('update','--installPath',"`"$path`"",'--quiet','--norestart','--force') 'product-update'
        }
        Log "Product update exit code: $rc"

        switch ($rc) {
            0     { }
            3010  { $reboot = $true }
            1641  { $reboot = $true }
            -1    { exit 1 }
            default { Log "FAILED for $path. See $LogDir\product-update-stderr.log and C:\Windows\Temp\dd_*.log" }
        }
    }

    # Verify
    $still = Get-Outdated
    if ($still.Count -gt 0) {
        Log "Still outdated: $(($still | ForEach-Object { $_.catalog.productDisplayVersion }) -join ', ')"
        exit 1
    }
    Log "Update complete. Reboot pending: $reboot"
    exit 0
}
catch {
    Log "Unhandled error: $($_.Exception.Message)"
    exit 1
}
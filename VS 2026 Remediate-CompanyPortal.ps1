<#
 Intune Remediation - REMEDIATION: force-install Company Portal and self-heal failed installs
 Run as: SYSTEM, 64-bit PowerShell
 Escalation per attempt: install -> repair services/Store -> re-register -> reset Intune IME state -> offline fallback
#>
$ErrorActionPreference = 'Continue'

# ---------- Config ----------
$PackageName    = 'Microsoft.CompanyPortal'
$StoreId        = '9WZDNCRFJ3PZ'                                    # Company Portal in MS Store
$IntuneAppId    = '5bd10ac7-dabe-4678-842f-eeaafc7a0df4'            # Intune app ID from the portal URL
$OfflinePackage = 'C:\ProgramData\IntuneRemediation\CompanyPortal.msixbundle'  # optional fallback (stage it yourself)
$MaxAttempts    = 3
$LogDir         = 'C:\ProgramData\IntuneRemediation'
$LogFile        = Join-Path $LogDir 'CompanyPortal.log'
# -----------------------------

New-Item -ItemType Directory -Path $LogDir -Force | Out-Null
function Log($m) { "$(Get-Date -Format s)  $m" | Tee-Object -FilePath $LogFile -Append | Out-Null; Write-Output $m }

function Test-CP {
    $p = Get-AppxPackage -AllUsers -Name $PackageName -ErrorAction SilentlyContinue | Select-Object -First 1
    return [bool]($p -and $p.Status -eq 'Ok' -and (Test-Path $p.InstallLocation))
}

function Get-Winget {
    $c = Get-ChildItem 'C:\Program Files\WindowsApps\Microsoft.DesktopAppInstaller_*_x64__8wekyb3d8bbwe\winget.exe' `
         -ErrorAction SilentlyContinue | Sort-Object { [version]($_.Directory.Name -split '_')[1] } -Descending | Select-Object -First 1
    if ($c) { $c.FullName }
}

function Repair-Services {
    Log 'Fix: ensuring Store/servicing services are running'
    foreach ($s in 'InstallService','ClipSVC','AppXSVC','wuauserv','BITS','DoSvc','UsoSvc') {
        $svc = Get-Service $s -ErrorAction SilentlyContinue
        if (-not $svc) { continue }
        if ($svc.StartType -eq 'Disabled') { Set-Service $s -StartupType Manual }
        if ($svc.Status -ne 'Running')     { Start-Service $s -ErrorAction SilentlyContinue }
    }
}

function Repair-StoreAndAppInstaller {
    Log 'Fix: re-registering Microsoft Store and App Installer'
    foreach ($n in 'Microsoft.WindowsStore','Microsoft.DesktopAppInstaller','Microsoft.StorePurchaseApp') {
        Get-AppxPackage -AllUsers -Name $n -ErrorAction SilentlyContinue | ForEach-Object {
            $m = Join-Path $_.InstallLocation 'AppxManifest.xml'
            if (Test-Path $m) { Add-AppxPackage -DisableDevelopmentMode -Register $m -ErrorAction SilentlyContinue }
        }
    }
    # Clear Store cache
    Start-Process wsreset.exe -ArgumentList '-q' -WindowStyle Hidden -Wait -ErrorAction SilentlyContinue
}

function Remove-BrokenCP {
    $p = Get-AppxPackage -AllUsers -Name $PackageName -ErrorAction SilentlyContinue
    if ($p -and $p.Status -ne 'Ok') {
        Log "Fix: removing broken Company Portal ($($p.Status))"
        $p | Remove-AppxPackage -AllUsers -ErrorAction SilentlyContinue
    }
    # Clear stale pending/failed deployment state
    Get-ChildItem 'C:\ProgramData\Microsoft\Windows\AppRepository\Packages' -Directory -Filter "$PackageName*" -ErrorAction SilentlyContinue |
        Where-Object { -not (Get-AppxPackage -AllUsers -PackageTypeFilter Main -Name $PackageName -ErrorAction SilentlyContinue) } | Out-Null
}

function Reset-IntuneAppState {
    # Clears IME's cached "failed / retry limit reached" state so the app is re-evaluated and re-attempted
    Log "Fix: resetting Intune Management Extension state for app $IntuneAppId"
    $root = 'HKLM:\SOFTWARE\Microsoft\IntuneManagementExtension\Win32Apps'
    if (Test-Path $root) {
        Get-ChildItem $root -ErrorAction SilentlyContinue | ForEach-Object {
            Get-ChildItem $_.PSPath -ErrorAction SilentlyContinue |
                Where-Object { $_.PSChildName -like "$IntuneAppId*" } |
                ForEach-Object { Log "  removing $($_.Name)"; Remove-Item $_.PSPath -Recurse -Force -ErrorAction SilentlyContinue }
        }
    }
    Restart-Service IntuneManagementExtension -Force -ErrorAction SilentlyContinue
}

function Install-ViaWinget {
    $wg = Get-Winget
    if (-not $wg) { Log 'winget not found'; return }
    Log 'Install: winget (msstore)'
    & $wg source update --disable-interactivity 2>&1 | Out-Null
    $out = & $wg install --id $StoreId --source msstore --silent --accept-package-agreements --accept-source-agreements --disable-interactivity 2>&1
    Log ($out | Select-Object -Last 5 | Out-String)
}

function Install-ViaStoreCmdlet {
    Log 'Install: Store UpdateScanMethod / wsreset -i'
    Start-Process wsreset.exe -ArgumentList '-i' -WindowStyle Hidden -ErrorAction SilentlyContinue
    Start-Sleep -Seconds 90
}

function Install-Offline {
    if (-not (Test-Path $OfflinePackage)) { return }
    Log "Install: offline package $OfflinePackage"
    Add-AppxProvisionedPackage -Online -PackagePath $OfflinePackage -SkipLicense -ErrorAction SilentlyContinue | Out-Null
}

# ---------------- Main ----------------
Log "=== Remediation start on $env:COMPUTERNAME ==="
if (Test-CP) { Log 'Already healthy, nothing to do'; exit 0 }

for ($i = 1; $i -le $MaxAttempts; $i++) {
    Log "--- Attempt $i of $MaxAttempts ---"
    Repair-Services
    if ($i -ge 2) { Remove-BrokenCP; Repair-StoreAndAppInstaller }
    if ($i -ge 3) { Reset-IntuneAppState }

    Install-ViaWinget
    if (Test-CP) { Log 'Success via winget'; break }

    Install-ViaStoreCmdlet
    if (Test-CP) { Log 'Success via Store reinstall'; break }

    Install-Offline
    if (Test-CP) { Log 'Success via offline package'; break }

    Start-Sleep -Seconds (30 * $i)
}

# Always clear stale IME failure state once so Intune doesn't stay stuck on a prior failure
if (Test-CP) { Reset-IntuneAppState; Log '=== Remediation succeeded ==='; exit 0 }
Log '=== Remediation FAILED after all attempts - see log, offline package fallback may be needed ==='
exit 1

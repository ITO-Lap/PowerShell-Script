<#
 Intune Remediation - DETECTION: Company Portal
 Exit 0 = compliant, Exit 1 = non-compliant (triggers remediation)
 Run as: SYSTEM, 64-bit PowerShell
#>
$PackageName = 'Microsoft.CompanyPortal'
try {
    $pkg = Get-AppxPackage -AllUsers -Name $PackageName -ErrorAction Stop |
           Sort-Object Version -Descending | Select-Object -First 1
    $prov = Get-AppxProvisionedPackage -Online -ErrorAction SilentlyContinue |
            Where-Object DisplayName -eq $PackageName

    if (-not $pkg)                    { Write-Output 'Company Portal NOT installed'; exit 1 }
    if ($pkg.Status -ne 'Ok')         { Write-Output "Company Portal broken, status: $($pkg.Status)"; exit 1 }
    if (-not (Test-Path $pkg.InstallLocation)) { Write-Output 'Company Portal install folder missing'; exit 1 }
    if (-not $prov)                   { Write-Output 'Installed but not provisioned for new users'; exit 1 }

    Write-Output "Company Portal OK, version $($pkg.Version)"
    exit 0
} catch {
    Write-Output "Detection error: $($_.Exception.Message)"
    exit 1
}

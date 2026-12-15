# Exit 0 = compliant / not applicable, Exit 1 = needs remediation
$TargetVersion = [version]'18.12.1'
$vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'

if (-not (Test-Path $vswhere)) { Write-Output 'VS Installer not present'; exit 0 }

$instances = @(& $vswhere -all -prerelease -products * -format json | ConvertFrom-Json |
    Where-Object { $_.installationVersion -like '18.*' })

if ($instances.Count -eq 0) { Write-Output 'No VS 2026 instance'; exit 0 }

$outdated = foreach ($i in $instances) {
    $v = $i.catalog.productDisplayVersion
    if ($v -match '^\d+\.\d+\.\d+' -and [version]$Matches[0] -lt $TargetVersion) {
        "$($i.displayName) $v at $($i.installationPath)"
    }
}

if ($outdated) { Write-Output "Outdated: $($outdated -join '; ')"; exit 1 }
Write-Output 'Compliant'; exit 0
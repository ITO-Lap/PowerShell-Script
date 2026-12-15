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

$outdated = @(
    Get-ItemProperty $paths -ErrorAction SilentlyContinue |
        Where-Object { $_.DisplayName -eq 'Git' -or $_.PSChildName -eq 'Git_is1' } |
        Where-Object {
            $v = ConvertTo-GitVersion $_.DisplayVersion
            ($null -eq $v) -or ($v -lt $minVersion)   # unknown version -> non-compliant
        }
)

if ($outdated.Count -gt 0) {
    $list = ($outdated | ForEach-Object { "$($_.DisplayName) $($_.DisplayVersion)" }) -join '; '
    Write-Output "Non-compliant: $list (minimum $minVersion)"
    exit 1
}

Write-Output "Compliant: no Git below $minVersion"
exit 0

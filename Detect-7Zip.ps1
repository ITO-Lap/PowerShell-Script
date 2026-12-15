$paths = @(
    'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*',
    'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*'
)
$apps = Get-ItemProperty $paths -ErrorAction SilentlyContinue |
        Where-Object { $_.DisplayName -like '7-Zip*' }

if ($apps) {
    Write-Output ("7-Zip detected: " + (($apps | ForEach-Object { "$($_.DisplayName) $($_.DisplayVersion)" }) -join '; '))
    exit 1   # non-compliant -> triggers remediation
}
Write-Output "7-Zip not installed"
exit 0
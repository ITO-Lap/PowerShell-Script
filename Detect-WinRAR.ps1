$paths = @(
    'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*',
    'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*'
)
$apps = Get-ItemProperty $paths -ErrorAction SilentlyContinue |
        Where-Object { $_.DisplayName -like 'WinRAR*' }

if ($apps) {
    Write-Output ("WinRAR detected: " + (($apps | ForEach-Object { "$($_.DisplayName) $($_.DisplayVersion)" }) -join '; '))
    exit 1
}
Write-Output "WinRAR not installed"
exit 0
$minVersion = [version]'11.0.24'
$paths = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*',
         'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*'

try {
    $old = Get-ItemProperty $paths -ErrorAction SilentlyContinue |
        Where-Object { $_.DisplayName -like 'Apache Tomcat*' } |
        Where-Object {
            $v = $null
            -not [version]::TryParse($_.DisplayVersion, [ref]$v) -or $v -lt $minVersion
        }

    if ($old) {
        Write-Output "Non-compliant: $(($old | ForEach-Object { "$($_.DisplayName) $($_.DisplayVersion)" }) -join '; ')"
        exit 1
    }
    Write-Output "Compliant: no Tomcat below $minVersion"
    exit 0
}
catch {
    Write-Output "Error: $($_.Exception.Message)"
    exit 1
}
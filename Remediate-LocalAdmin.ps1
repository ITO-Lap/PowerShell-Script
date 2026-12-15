try {
    $admin = Get-LocalUser | Where-Object { $_.SID.Value -like 'S-1-5-21-*-500' }
    if (-not $admin) { Write-Output "Built-in administrator not found"; exit 1 }

    Enable-LocalUser -SID $admin.SID.Value -ErrorAction Stop

    if ((Get-LocalUser -SID $admin.SID.Value).Enabled) {
        Write-Output "Enabled $($admin.Name)"
        exit 0
    }
    Write-Output "Enable command ran but account is still disabled"
    exit 1
}
catch {
    Write-Output "Error: $($_.Exception.Message)"
    exit 1
}
try {
    # Built-in admin is identified by SID ending in -500, so renamed accounts are covered
    $admin = Get-LocalUser | Where-Object { $_.SID.Value -like 'S-1-5-21-*-500' }

    if (-not $admin) { Write-Output "Built-in administrator not found"; exit 0 }
    if ($admin.Enabled) { Write-Output "Compliant: $($admin.Name) is enabled"; exit 0 }

    Write-Output "Non-compliant: $($admin.Name) is disabled"
    exit 1
}
catch {
    Write-Output "Error: $($_.Exception.Message)"
    exit 1
}
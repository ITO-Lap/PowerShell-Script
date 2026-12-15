$ErrorActionPreference = "Stop"

$packageIds = @{
    Node   = "OpenJS.NodeJS.LTS"
    Git    = "Git.Git"
    Claude = "Anthropic.ClaudeCode"
}

$logDir = "$env:ProgramData\Microsoft\IntuneManagementExtension\Logs"
$logPath = Join-Path $logDir "ClaudeCode-Install.log"

if (-not (Test-Path $logDir)) {
    New-Item -Path $logDir -ItemType Directory -Force | Out-Null
}

Start-Transcript -Path $logPath -Force

function Get-WingetCmd {
    $candidates = @(
        "$env:LocalAppData\Microsoft\WindowsApps\winget.exe",
        "$env:ProgramFiles\WindowsApps\Microsoft.DesktopAppInstaller_8wekyb3d8bbwe\winget.exe"
    )

    foreach ($candidate in $candidates) {
        if (Test-Path $candidate) {
            Write-Host "Using winget: $candidate"
            return $candidate
        }
    }

    $cmd = Get-Command winget -ErrorAction SilentlyContinue
    if ($cmd) {
        Write-Host "Using winget from PATH: $($cmd.Source)"
        return $cmd.Source
    }

    try {
        $latest = Get-ChildItem "$env:ProgramFiles\WindowsApps\Microsoft.DesktopAppInstaller_*_8wekyb3d8bbwe\winget.exe" -ErrorAction Stop |
            Sort-Object FullName |
            Select-Object -Last 1

        if ($latest) {
            Write-Host "Using winget: $($latest.FullName)"
            return $latest.FullName
        }
    }
    catch {
    }

    throw "winget.exe was not found."
}

function Test-WingetPackageInstalled {
    param(
        [Parameter(Mandatory = $true)]
        [string]$WingetCmd,

        [Parameter(Mandatory = $true)]
        [string]$PackageId
    )

    $output = & $WingetCmd list --id $PackageId --exact --accept-source-agreements 2>&1
    $exitCode = $LASTEXITCODE

    if ($exitCode -eq 0 -and ($output | Out-String) -match [regex]::Escape($PackageId)) {
        return $true
    }

    return $false
}

function Install-WingetPackage {
    param(
        [Parameter(Mandatory = $true)]
        [string]$WingetCmd,

        [Parameter(Mandatory = $true)]
        [string]$PackageId,

        [string]$Scope = "machine"
    )

    Write-Host "Installing $PackageId ..."
    & $WingetCmd install `
        --id $PackageId `
        --exact `
        --source winget `
        --silent `
        --accept-package-agreements `
        --accept-source-agreements `
        --scope $Scope

    $exitCode = $LASTEXITCODE
    if ($exitCode -ne 0) {
        throw "Install failed for $PackageId with exit code $exitCode"
    }

    Write-Host "$PackageId installed successfully."
}

try {
    $winget = Get-WingetCmd

    if (Test-WingetPackageInstalled -WingetCmd $winget -PackageId $packageIds.Node) {
        Write-Host "Node.js already installed."
    }
    else {
        Install-WingetPackage -WingetCmd $winget -PackageId $packageIds.Node -Scope "machine"
    }

    if (Test-WingetPackageInstalled -WingetCmd $winget -PackageId $packageIds.Git) {
        Write-Host "Git already installed."
    }
    else {
        Install-WingetPackage -WingetCmd $winget -PackageId $packageIds.Git -Scope "machine"
    }

    if (Test-WingetPackageInstalled -WingetCmd $winget -PackageId $packageIds.Claude) {
        Write-Host "Claude Code already installed."
    }
    else {
        Install-WingetPackage -WingetCmd $winget -PackageId $packageIds.Claude -Scope "user"
    }
    
    [System.Environment]::SetEnvironmentVariable(
    $envName,
    "$env:LOCALAPPDATA\Programs\Git\usr\bin\bash.exe",
    [System.EnvironmentVariableTarget]::User
    )

    Write-Host "All required software is installed."
    Stop-Transcript
    exit 0
}
catch {
    Write-Host "ERROR: $($_.Exception.Message)"
    Stop-Transcript
    exit 1
}
$vswhere = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
if (-not (Test-Path $vswhere)) { Write-Output "VS not installed"; exit 0 }

$instances = & $vswhere -version "[17.0,18.0)" -products * -format json | ConvertFrom-Json
if (-not $instances) { Write-Output "No VS 2022 instances"; exit 0 }

$outdated = $false
foreach ($i in $instances) {
    try {
        $channel = Invoke-RestMethod -Uri $i.channelUri -UseBasicParsing -TimeoutSec 30
        $vsItem  = $channel.channelItems | Where-Object id -eq 'Microsoft.VisualStudio.Manifests.VisualStudio'
        $manifest = Invoke-RestMethod -Uri $vsItem.payloads[0].url -UseBasicParsing -TimeoutSec 60
        $latest  = [version]$manifest.info.buildVersion
    } catch {
        Write-Output "Could not read channel manifest for $($i.displayName): $_"
        exit 0   # don't remediate on network failure
    }

    $current = [version]$i.installationVersion
    Write-Output "$($i.displayName): installed $current, latest $latest"
    if ($current -lt $latest) { $outdated = $true }
}

if ($outdated) { exit 1 } else { exit 0 }
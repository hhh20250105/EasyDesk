[CmdletBinding()]
param()
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
$projectRoot = Split-Path -Parent $PSScriptRoot
$manifest = Get-Content -LiteralPath (Join-Path $projectRoot 'versions.json') -Raw | ConvertFrom-Json
$architecture = if ($env:PROCESSOR_ARCHITEW6432) { $env:PROCESSOR_ARCHITEW6432 } else { $env:PROCESSOR_ARCHITECTURE }
if ($architecture -ne 'AMD64') { throw 'This project pins Windows x64 packages. Review versions.json for this CPU before proceeding.' }
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
$cacheDir = Join-Path $projectRoot '.cache'
New-Item -ItemType Directory -Path $cacheDir -Force | Out-Null
foreach ($package in @($manifest.easytier, $manifest.rustdesk)) {
    $target = Join-Path $cacheDir $package.file
    if (-not (Test-Path -LiteralPath $target)) {
        $partial = "$target.partial"
        Invoke-WebRequest -Uri $package.url -OutFile $partial -UseBasicParsing -TimeoutSec 180
        if ((Get-FileHash -LiteralPath $partial -Algorithm SHA256).Hash -ine $package.sha256) {
            throw "SHA256 mismatch: $($package.file). Do not run this file."
        }
        Move-Item -LiteralPath $partial -Destination $target -Force
    }
    if ((Get-FileHash -LiteralPath $target -Algorithm SHA256).Hash -ine $package.sha256) {
        throw "SHA256 mismatch: $($package.file). Remove the invalid cache file and retry."
    }
    Write-Host "Verified $($package.file)"
}
$msi = Join-Path $cacheDir $manifest.rustdesk.file
if ((Get-AuthenticodeSignature -LiteralPath $msi).Status -ne 'Valid') {
    throw 'RustDesk MSI signature validation failed.'
}
Write-Host 'Packages ready. No system service has been installed by this script.'

[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][ValidateSet('A', 'B')][string]$Node,
    [string]$PairingFile,
    [switch]$PrepareOnly
)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent $PSScriptRoot
$manifest = Get-Content -LiteralPath (Join-Path $projectRoot 'versions.json') -Raw | ConvertFrom-Json
$localDir = Join-Path $projectRoot '.local'
$pairingPath = Join-Path $localDir 'pairing.json'
$nodePath = Join-Path $localDir 'node.json'
$statePath = Join-Path $localDir 'state.json'
$configPath = Join-Path $localDir 'easytier.toml'
$passwordPath = Join-Path $localDir 'rustdesk-password.txt'
$easytierDir = Join-Path $projectRoot 'EasyTier'
$rustdeskExe = Join-Path $projectRoot 'RustDesk\rustdesk.exe'
$peerNode = if ($Node -eq 'A') { 'B' } else { 'A' }
$localIP = $manifest.nodes.$Node
$peerIP = $manifest.nodes.$peerNode

function Write-PrivateText([string]$Path, [string]$Content) {
    [IO.File]::WriteAllText($Path, $Content, (New-Object Text.UTF8Encoding($false)))
}
function New-RandomHex([int]$Bytes) {
    $buffer = New-Object byte[] $Bytes
    $rng = [Security.Cryptography.RandomNumberGenerator]::Create()
    try { $rng.GetBytes($buffer) } finally { $rng.Dispose() }
    return ([BitConverter]::ToString($buffer)).Replace('-', '').ToLowerInvariant()
}
function Write-State([string]$Stage, [string]$Message) {
    $state = [ordered]@{ node = $Node; stage = $Stage; localIP = $localIP; peerIP = $peerIP;
        updatedAt = (Get-Date).ToUniversalTime().ToString('o'); message = $Message }
    Write-PrivateText $statePath ($state | ConvertTo-Json)
}
function Invoke-RustDesk([string[]]$CliArguments) {
    # No transcript: --password passes through a short-lived process command line.
    # Do not print arguments, record a transcript or include them in diagnostics.
    $process = Start-Process -FilePath $rustdeskExe -ArgumentList $CliArguments -PassThru -Wait -WindowStyle Hidden
    if ($process.ExitCode -ne 0) { throw 'RustDesk management command failed; inspect local settings without exposing credentials.' }
}

New-Item -ItemType Directory -Path $localDir -Force | Out-Null
$acl = New-Object Security.AccessControl.DirectorySecurity
$acl.SetAccessRuleProtection($true, $false)
$allowedSids = @([Security.Principal.WindowsIdentity]::GetCurrent().User,
    (New-Object Security.Principal.SecurityIdentifier('S-1-5-18')),
    (New-Object Security.Principal.SecurityIdentifier('S-1-5-32-544')))
foreach ($sid in $allowedSids) {
    $rule = New-Object Security.AccessControl.FileSystemAccessRule($sid, 'FullControl', 'ContainerInherit,ObjectInherit', 'None', 'Allow')
    $acl.AddAccessRule($rule)
}
$currentAcl = Get-Acl -LiteralPath $localDir
$currentRules = @($currentAcl.GetAccessRules($true, $true, [Security.Principal.SecurityIdentifier]))
$unexpectedRules = @($currentRules | Where-Object {
    $_.IdentityReference.Value -notin @($allowedSids | ForEach-Object { $_.Value }) -or
    $_.AccessControlType -ne 'Allow' -or $_.FileSystemRights -ne 'FullControl'
})
# Preserve an already-correct ACL; reapplying it through Set-Acl can require
# SeSecurityPrivilege on a later non-elevated run despite unchanged permissions.
if (-not ($currentAcl.AreAccessRulesProtected -and $currentRules.Count -eq 3 -and $unexpectedRules.Count -eq 0)) {
    Set-Acl -LiteralPath $localDir -AclObject $acl
}
if (Test-Path -LiteralPath $nodePath) {
    $existing = Get-Content -LiteralPath $nodePath -Raw | ConvertFrom-Json
    if ($existing.node -ne $Node) { throw 'This checkout is already assigned to the other node. Do not change node identity in place.' }
}
if ($PairingFile) {
    $imported = Get-Content -LiteralPath $PairingFile -Raw | ConvertFrom-Json
    if (Test-Path -LiteralPath $pairingPath) {
        $current = Get-Content -LiteralPath $pairingPath -Raw | ConvertFrom-Json
        if ($current.networkName -ne $imported.networkName -or $current.networkSecret -ne $imported.networkSecret) {
            throw 'An existing pairing differs from the supplied pairing. Refusing to silently switch networks.'
        }
    }
    $pairing = $imported
} elseif (Test-Path -LiteralPath $pairingPath) {
    $pairing = Get-Content -LiteralPath $pairingPath -Raw | ConvertFrom-Json
} elseif ($Node -eq 'A') {
    $pairing = [pscustomobject]@{ schemaVersion = 1; networkName = ('yuanchen-' + (New-RandomHex 12)); networkSecret = (New-RandomHex 32) }
} else {
    throw 'Node B needs the existing pairing.json from A. Use -PairingFile; never generate a different secret on B.'
}
if ($pairing.schemaVersion -ne 1 -or $pairing.networkName -notmatch '^yuanchen-[a-f0-9]{24}$' -or $pairing.networkSecret -notmatch '^[a-f0-9]{64}$') {
    throw 'Unexpected pairing format. Obtain the original pairing file from A.'
}
Write-PrivateText $pairingPath ($pairing | ConvertTo-Json)
Write-PrivateText $nodePath ([ordered]@{ node = $Node; localIP = $localIP; peerIP = $peerIP } | ConvertTo-Json)
if (-not (Test-Path -LiteralPath $passwordPath)) { Write-PrivateText $passwordPath (New-RandomHex 16) }
$instancePath = Join-Path $localDir 'instance-id.txt'
if (-not (Test-Path -LiteralPath $instancePath)) { Write-PrivateText $instancePath ([guid]::NewGuid().ToString()) }
$instanceID = (Get-Content -LiteralPath $instancePath -Raw).Trim()
$peerBlocks = foreach ($uri in $manifest.sharedPeers) { "[[peer]]`nuri = $($uri | ConvertTo-Json -Compress)" }
$toml = @"
instance_name = "yuanchen-$Node"
instance_id = "$instanceID"
hostname = "yuanchen-$Node"
ipv4 = "$localIP/24"
dhcp = false
listeners = ["tcp://0.0.0.0:11010", "udp://0.0.0.0:11010"]

[network_identity]
network_name = "$($pairing.networkName)"
network_secret = "$($pairing.networkSecret)"

$($peerBlocks -join "`n`n")

[flags]
private_mode = true
disable_encryption = false
disable_upnp = true
relay_network_whitelist = ""
accept_dns = false
enable_exit_node = false
"@
Write-PrivateText $configPath $toml
if ($PrepareOnly) {
    if (-not (Test-Path -LiteralPath $statePath)) { Write-State 'prepared' 'Local pairing and configuration prepared; services not installed.' }
    Write-Host "Prepared node $Node ($localIP). Credentials are in .local; do not upload that directory."
    return
}
$principal = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    throw 'Configuration prepared. Run Setup-Node.ps1 from an Administrator PowerShell to install services.'
}

try {
    Write-State 'installing' 'Installing software and services. End-to-end remote access is not yet verified.'
    & (Join-Path $PSScriptRoot 'Get-Software.ps1')
    $existingRustDesk = Get-CimInstance Win32_Service -Filter "Name='RustDesk'" -ErrorAction SilentlyContinue
    if ($existingRustDesk -and $existingRustDesk.PathName -notlike ('*' + $rustdeskExe + '*')) {
        throw 'RustDesk is already installed elsewhere. Migrate it deliberately; this script will not replace that installation.'
    }
    $existingET = @(Get-CimInstance Win32_Service | Where-Object { $_.PathName -match 'easytier' })
    foreach ($service in $existingET) {
        if ($service.PathName -notlike ('*' + $easytierDir + '*')) { throw 'Another EasyTier service exists outside this project. Resolve the conflict first.' }
        Stop-Service -Name $service.Name -ErrorAction Stop
    }
    $extractDir = Join-Path $projectRoot '.cache\easytier-extracted'
    Expand-Archive -LiteralPath (Join-Path $projectRoot ('.cache\' + $manifest.easytier.file)) -DestinationPath $extractDir -Force
    $source = @(Get-ChildItem -LiteralPath $extractDir -Filter easytier-core.exe -Recurse)[0].DirectoryName
    New-Item -ItemType Directory -Path $easytierDir -Force | Out-Null
    Get-ChildItem -LiteralPath $source | Copy-Item -Destination $easytierDir -Force
    $coreExe = Join-Path $easytierDir 'easytier-core.exe'
    $cliExe = Join-Path $easytierDir 'easytier-cli.exe'
    # The configuration checker prints the full configuration. Keep its output private.
    & $coreExe --config-file $configPath --disable-env-parsing --check-config *> (Join-Path $localDir 'config-check.txt')
    if ($LASTEXITCODE -ne 0) { throw 'EasyTier config validation failed. Inspect .local/config-check.txt privately.' }
    if (-not (Test-Path -LiteralPath $rustdeskExe)) {
        $msi = Join-Path $projectRoot ('.cache\' + $manifest.rustdesk.file)
        $msiLog = Join-Path $localDir 'rustdesk-msi.log'
        $installFolder = Join-Path $projectRoot 'RustDesk'
        $arguments = '/i "{0}" /qn /norestart INSTALLFOLDER="{1}" /L*v "{2}"' -f $msi, $installFolder, $msiLog
        $installerProcess = Start-Process msiexec.exe -ArgumentList $arguments -Wait -PassThru -WindowStyle Hidden
        if ($installerProcess.ExitCode -notin @(0, 3010)) { throw "RustDesk MSI failed with code $($installerProcess.ExitCode). See private MSI log." }
    }
    if (-not (Test-Path -LiteralPath $rustdeskExe)) { throw 'RustDesk executable not found at the requested install location.' }
    Start-Service -Name RustDesk
    Set-Service -Name RustDesk -StartupType Automatic

    if ($existingET.Count -eq 0) {
        & $cliExe service install --core-path $coreExe --service-work-dir $easytierDir -- --config-file $configPath --disable-env-parsing --rpc-portal '127.0.0.1:15888' --file-log-dir (Join-Path $projectRoot 'logs') --file-log-level warn --file-log-size 10 --file-log-count 3 *> (Join-Path $localDir 'easytier-service-install.txt')
        if ($LASTEXITCODE -ne 0) { throw 'EasyTier service installation failed. Inspect private installation output.' }
    }
    & $cliExe service start *> (Join-Path $localDir 'easytier-service-start.txt')
    if ($LASTEXITCODE -ne 0) { throw 'EasyTier service failed to start.' }

    # Narrow RustDesk rules created by the MSI to the paired machine.
    $oldRules = @(Get-NetFirewallApplicationFilter -Program $rustdeskExe -ErrorAction SilentlyContinue |
        Get-NetFirewallRule | Where-Object { $_.Direction -eq 'Inbound' -and $_.Action -eq 'Allow' })
    foreach ($rule in $oldRules) { $rule | Set-NetFirewallRule -RemoteAddress $peerIP }
    $ruleNames = @('Yuanchen-RustDesk', 'Yuanchen-EasyTier-TCP', 'Yuanchen-EasyTier-UDP', 'Yuanchen-Ping')
    foreach ($name in $ruleNames) { Get-NetFirewallRule -Name $name -ErrorAction SilentlyContinue | Remove-NetFirewallRule }
    New-NetFirewallRule -Name $ruleNames[0] -DisplayName 'Yuanchen RustDesk from paired node' -Direction Inbound -Action Allow -Program $rustdeskExe -Protocol TCP -LocalPort 21118 -RemoteAddress $peerIP -Profile Any | Out-Null
    New-NetFirewallRule -Name $ruleNames[1] -DisplayName 'Yuanchen EasyTier TCP transport' -Direction Inbound -Action Allow -Program $coreExe -Protocol TCP -Profile Any | Out-Null
    New-NetFirewallRule -Name $ruleNames[2] -DisplayName 'Yuanchen EasyTier UDP transport' -Direction Inbound -Action Allow -Program $coreExe -Protocol UDP -Profile Any | Out-Null
    New-NetFirewallRule -Name $ruleNames[3] -DisplayName 'Yuanchen ping from paired node' -Direction Inbound -Action Allow -Protocol ICMPv4 -IcmpType 8 -LocalAddress $localIP -RemoteAddress $peerIP -Profile Any | Out-Null

    Start-Sleep -Seconds 3
    Invoke-RustDesk @('--password', (Get-Content -LiteralPath $passwordPath -Raw).Trim())
    foreach ($setting in @(@('whitelist', $peerIP), @('direct-access-port', '21118'), @('verification-method', 'use-permanent-password'), @('approve-mode', 'password'), @('direct-server', 'Y'))) {
        Invoke-RustDesk @('--option', $setting[0], $setting[1])
    }
    Write-State 'installed-needs-verification' 'Installation commands completed. Verify RustDesk settings, virtual IP and peer connection; reboot test remains pending.'
    Write-Host "Installed node $Node. Run scripts\Test-Node.ps1, check RustDesk settings, then test from the other computer."
} catch {
    Write-PrivateText (Join-Path $localDir 'last-error.txt') ($_ | Out-String)
    Write-State 'installation-incomplete' 'Installation stopped. Inspect the error locally; do not publish .local or raw configuration output.'
    throw
}

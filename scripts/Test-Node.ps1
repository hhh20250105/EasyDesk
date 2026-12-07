[CmdletBinding()]
param()
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent $PSScriptRoot
$nodePath = Join-Path $projectRoot '.local\node.json'
if (-not (Test-Path -LiteralPath $nodePath)) { throw 'No node configuration. Read docs/DEPLOYMENT.md first.' }
$node = Get-Content -LiteralPath $nodePath -Raw | ConvertFrom-Json
$services = @(Get-CimInstance Win32_Service | Where-Object { $_.Name -eq 'RustDesk' -or $_.PathName -like ('*' + (Join-Path $projectRoot 'EasyTier') + '*') } | Select-Object Name,State,StartMode)
$localAddressPresent = @((Get-NetIPAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue) | Where-Object IPAddress -eq $node.localIP).Count -gt 0
$listenerPresent = @(Get-NetTCPConnection -State Listen -LocalPort 21118 -ErrorAction SilentlyContinue).Count -gt 0
$rustdeskSettings = 'Run this diagnostic as Administrator to verify RustDesk option readback and firewall scopes.'
$firewallScopes = @()
$principal = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
if ($principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    $exe = Join-Path $projectRoot 'RustDesk\rustdesk.exe'
    $checks = [ordered]@{}
    foreach ($setting in @(@('whitelist', $node.peerIP), @('direct-access-port', '21118'), @('verification-method', 'use-permanent-password'), @('approve-mode', 'password'), @('direct-server', 'Y'))) {
        $outputPath = Join-Path $projectRoot ('.local\readback-' + $setting[0] + '.txt')
        $p = Start-Process -FilePath $exe -ArgumentList @('--option', $setting[0]) -RedirectStandardOutput $outputPath -Wait -PassThru -WindowStyle Hidden
        $value = ([string](Get-Content -LiteralPath $outputPath -Raw)).Trim()
        $checks[$setting[0]] = ($p.ExitCode -eq 0 -and $value -eq $setting[1])
    }
    $rustdeskSettings = $checks
    $firewallScopes = @(Get-NetFirewallApplicationFilter -Program $exe -ErrorAction SilentlyContinue |
        Get-NetFirewallRule | Where-Object { $_.Direction -eq 'Inbound' -and $_.Action -eq 'Allow' -and $_.Enabled -eq 'True' } |
        ForEach-Object { [pscustomobject]@{ name = $_.Name; remoteAddress = @($_ | Get-NetFirewallAddressFilter | Select-Object -ExpandProperty RemoteAddress) } })
}
$client = New-Object Net.Sockets.TcpClient
$peerPortReachable = $false
try {
    $pending = $client.ConnectAsync($node.peerIP, 21118)
    $peerPortReachable = $pending.Wait(5000) -and $client.Connected
} catch { $peerPortReachable = $false } finally { $client.Dispose() }
$report = [ordered]@{ node = $node.node; localIP = $node.localIP; peerIP = $node.peerIP;
    services = $services; localVirtualIPPresent = $localAddressPresent;
    localRustDeskPortListening = $listenerPresent; peerRustDeskPortReachable = $peerPortReachable;
    rustdeskSettingsMatchExpected = $rustdeskSettings; rustdeskInboundFirewallScopes = $firewallScopes;
    note = 'A reachable port does not verify login, screen control or reboot recovery. Complete the manual acceptance checks.' }
$report | ConvertTo-Json -Depth 5
$cli = Join-Path $projectRoot 'EasyTier\easytier-cli.exe'
if (Test-Path -LiteralPath $cli) {
    Write-Host 'EasyTier routes (may contain hostnames and addresses; review before sharing):'
    & $cli -p '127.0.0.1:15888' route
}

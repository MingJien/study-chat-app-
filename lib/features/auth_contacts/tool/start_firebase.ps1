param([string]$HostAddress)
$ErrorActionPreference = 'Stop'
& (Join-Path $PSScriptRoot 'sync_dev.ps1')
if (!$HostAddress) {
  $interface = Get-NetIPConfiguration | Where-Object { $_.IPv4DefaultGateway -and $_.IPv4Address } | Select-Object -First 1
  $HostAddress = $interface.IPv4Address.IPAddress | Select-Object -First 1
}
$parsedHost = $null
if (!$HostAddress -or ![Net.IPAddress]::TryParse($HostAddress, [ref]$parsedHost) -or $parsedHost.AddressFamily -ne [Net.Sockets.AddressFamily]::InterNetwork -or $HostAddress -in @('0.0.0.0','127.0.0.1')) {
  throw 'Truyền -HostAddress là IPv4 LAN máy tính, ví dụ 192.168.1.10.'
}
$moduleRoot = Split-Path $PSScriptRoot -Parent
$workspaceRoot = [IO.Path]::GetFullPath((Join-Path $moduleRoot '../../..'))
$runnerRoot = Join-Path $workspaceRoot 'dev/auth_contacts_app'
if (!(Test-Path -LiteralPath (Join-Path $runnerRoot 'pubspec.yaml'))) { $runnerRoot = Join-Path $workspaceRoot 'docs/members/tv1/dev/auth_contacts_app' }
$config = Get-Content -LiteralPath (Join-Path $runnerRoot 'firebase.json') -Raw | ConvertFrom-Json
$config.emulators.auth.host = $HostAddress
$config.emulators.database.host = $HostAddress
$config | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath (Join-Path $runnerRoot 'firebase.local.json') -Encoding utf8
Set-Content -LiteralPath (Join-Path $runnerRoot '.emulator-host') -Value $HostAddress -Encoding utf8
Write-Host "Firebase Emulator host: $HostAddress. Keep this terminal running."
Push-Location -LiteralPath $runnerRoot
try { & npx.cmd firebase emulators:start --config firebase.local.json --project demo-auth-contacts --only auth,database }
finally { Pop-Location }

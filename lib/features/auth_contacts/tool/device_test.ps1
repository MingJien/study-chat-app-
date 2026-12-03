param([string]$Device = 'emulator-5554', [string]$AdbPath, [string]$Suite = 'integration_test')
$ErrorActionPreference = 'Stop'
if ($Device -notmatch '^emulator-\d+$') { throw 'Chỉ tự động đổi mạng trên Android Emulator.' }
if (!$AdbPath) {
  $adbCommand = Get-Command adb -ErrorAction SilentlyContinue
  if ($adbCommand) { $AdbPath = $adbCommand.Source }
  else { $AdbPath = Join-Path $env:LOCALAPPDATA 'Android/Sdk/platform-tools/adb.exe' }
}
if (!(Test-Path -LiteralPath $AdbPath)) { throw 'Truyền -AdbPath đến adb.exe của Android SDK.' }
& (Join-Path $PSScriptRoot 'sync_dev.ps1')
$moduleRoot = Split-Path $PSScriptRoot -Parent
$workspaceRoot = [IO.Path]::GetFullPath((Join-Path $moduleRoot '../../..'))
$runnerRoot = Join-Path $workspaceRoot 'dev/auth_contacts_app'
if (!(Test-Path -LiteralPath (Join-Path $runnerRoot 'pubspec.yaml'))) { $runnerRoot = Join-Path $workspaceRoot 'docs/members/tv1/dev/auth_contacts_app' }
$hostFile = Join-Path $runnerRoot '.emulator-host'
if (!(Test-Path -LiteralPath $hostFile)) { throw 'Chạy start_firebase.ps1 ở terminal khác trước.' }
$emulatorHost = (Get-Content -LiteralPath $hostFile -Raw).Trim()
$runRoot = Join-Path ([IO.Path]::GetTempPath()) ('tv1_device_' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $runRoot | Out-Null
foreach ($entry in @('lib','test','android','integration_test','pubspec.yaml','pubspec.lock','analysis_options.yaml','.metadata')) {
  $source = Join-Path $runnerRoot $entry
  if (Test-Path -LiteralPath $source) { Copy-Item -LiteralPath $source -Destination $runRoot -Recurse -Force }
}
$wifiEnabled = ((& $AdbPath -s $Device shell settings get global wifi_on) -join '').Trim() -eq '1'
$dataEnabled = ((& $AdbPath -s $Device shell settings get global mobile_data) -join '').Trim() -eq '1'
$fixture = $null
$bytes = New-Object byte[] 32
$random = [Security.Cryptography.RandomNumberGenerator]::Create(); $random.GetBytes($bytes); $random.Dispose()
$fixtureToken = [Convert]::ToBase64String($bytes)
$env:TV1_TEST_FIXTURE_TOKEN = $fixtureToken
$testEmailBaseUrl = "http://${emulatorHost}:18787"
Push-Location -LiteralPath $runRoot
try {
  & flutter pub get
  if ($LASTEXITCODE -ne 0) { throw 'flutter pub get failed' }
  $helper = Join-Path $PSScriptRoot 'network_emulator.mjs'
  $fixture = Start-Process -FilePath (Get-Command node).Source -ArgumentList @("`"$helper`"", "`"$AdbPath`"", $Device, $testEmailBaseUrl) -WindowStyle Hidden -PassThru -RedirectStandardOutput (Join-Path $runRoot 'network.log') -RedirectStandardError (Join-Path $runRoot 'network-error.log')
  $ready = $false
  for ($attempt = 0; $attempt -lt 20; $attempt++) {
    try { $ready = (Invoke-RestMethod 'http://127.0.0.1:9098/health' -TimeoutSec 1).ready; if ($ready) { break } } catch {}
    Start-Sleep -Milliseconds 250
  }
  if (!$ready) { throw 'Network fixture failed; inspect network-error.log.' }
  & flutter test $Suite -d $Device --dart-define=USE_EMULATORS=true "--dart-define=EMULATOR_HOST=$emulatorHost" "--dart-define=ACCOUNT_EMAIL_BASE_URL=$testEmailBaseUrl" "--dart-define=TEST_FIXTURE_TOKEN=$fixtureToken" --reporter expanded
  if ($LASTEXITCODE -ne 0) { throw 'Android TV1 test failed' }
  Write-Host "Verified Android TV1. Runner: $runRoot"
} finally {
  try { Invoke-RestMethod 'http://127.0.0.1:9098/stop' -Headers @{Authorization="Bearer $fixtureToken"} -TimeoutSec 5 | Out-Null } catch {}
  & $AdbPath -s $Device shell svc wifi $(if ($wifiEnabled) { 'enable' } else { 'disable' })
  & $AdbPath -s $Device shell svc data $(if ($dataEnabled) { 'enable' } else { 'disable' })
  if ($fixture -and !$fixture.HasExited) { Stop-Process -Id $fixture.Id }
  Pop-Location
}

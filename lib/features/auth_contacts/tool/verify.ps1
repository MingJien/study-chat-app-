param([switch]$CaptureUi)
$ErrorActionPreference = 'Stop'
& (Join-Path $PSScriptRoot 'sync_dev.ps1')
$moduleRoot = Split-Path $PSScriptRoot -Parent
$workspaceRoot = [IO.Path]::GetFullPath((Join-Path $moduleRoot '../../..'))
$runnerRoot = Join-Path $workspaceRoot 'dev/auth_contacts_app'
if (!(Test-Path -LiteralPath (Join-Path $runnerRoot 'pubspec.yaml'))) { $runnerRoot = Join-Path $workspaceRoot 'docs/members/tv1/dev/auth_contacts_app' }
$runRoot = Join-Path ([IO.Path]::GetTempPath()) ('tv1_verify_' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $runRoot | Out-Null
foreach ($entry in @('lib','test','android','integration_test','pubspec.yaml','pubspec.lock','analysis_options.yaml','.metadata')) {
  $source = Join-Path $runnerRoot $entry
  if (Test-Path -LiteralPath $source) { Copy-Item -LiteralPath $source -Destination $runRoot -Recurse -Force }
}
Push-Location -LiteralPath $runRoot
try {
  & flutter pub get
  if ($LASTEXITCODE -ne 0) { throw 'flutter pub get failed' }
  & flutter analyze --no-pub
  if ($LASTEXITCODE -ne 0) { throw 'flutter analyze failed' }
  if ($CaptureUi) { & flutter test --no-pub --dart-define=CAPTURE_UI=true }
  else { & flutter test --no-pub }
  if ($LASTEXITCODE -ne 0) { throw 'flutter test failed' }
  Write-Host "Verified TV1. Temporary runner: $runRoot"
} finally { Pop-Location }

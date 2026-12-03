param([switch]$PrepareOnly)
$ErrorActionPreference = 'Stop'
& (Join-Path $PSScriptRoot 'sync_dev.ps1')
$moduleRoot = Split-Path $PSScriptRoot -Parent
$workspaceRoot = [IO.Path]::GetFullPath((Join-Path $moduleRoot '../../..'))
$runnerRoot = Join-Path $workspaceRoot 'dev/auth_contacts_app'
if (!(Test-Path -LiteralPath (Join-Path $runnerRoot 'pubspec.yaml'))) { $runnerRoot = Join-Path $workspaceRoot 'docs/members/tv1/dev/auth_contacts_app' }
$hostFile = Join-Path $runnerRoot '.emulator-host'
if (!(Test-Path -LiteralPath $hostFile)) { throw 'Chạy start_firebase.ps1 trước để tạo địa chỉ Emulator.' }
$emulatorHost = (Get-Content -LiteralPath $hostFile -Raw).Trim()
$runRoot = Join-Path ([IO.Path]::GetTempPath()) ('tv1_vscode_' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $runRoot | Out-Null
foreach ($entry in @('lib','test','android','integration_test','.vscode','pubspec.yaml','pubspec.lock','analysis_options.yaml','.metadata')) {
  $source = Join-Path $runnerRoot $entry
  if (Test-Path -LiteralPath $source) { Copy-Item -LiteralPath $source -Destination $runRoot -Recurse -Force }
}
@{ EMULATOR_HOST = $emulatorHost } | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $runRoot '.local-run.json') -Encoding utf8
# Some launchers pass GIT_CONFIG_COUNT without all corresponding values.
# Limit this correction to Flutter children in the generated VS Code runner.
@{'dart.env'=@{GIT_CONFIG_COUNT='0'}} | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath (Join-Path $runRoot '.vscode/settings.json') -Encoding utf8
Set-Content -LiteralPath (Join-Path $runnerRoot '.vscode-run-path') -Value $runRoot -Encoding utf8
Push-Location -LiteralPath $runRoot
try {
  & flutter pub get
  if ($LASTEXITCODE -ne 0) { throw 'flutter pub get failed' }
} finally { Pop-Location }
if (!$PrepareOnly) { & code --new-window $runRoot --goto (Join-Path $runRoot 'lib/main.dart') }
Write-Host "VS Code runner: $runRoot"
Write-Host 'Chọn TV1 - Android (Firebase Emulator), nhấn F5. Source Git gốc ở lib/features/auth_contacts; runner này là bản sinh để tránh lỗi đường dẫn tiếng Việt.'

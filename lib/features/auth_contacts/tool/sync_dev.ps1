$ErrorActionPreference = 'Stop'
$moduleRoot = Split-Path $PSScriptRoot -Parent
$workspaceRoot = [IO.Path]::GetFullPath((Join-Path $moduleRoot '../../..'))
$runnerRoot = Join-Path $workspaceRoot 'dev/auth_contacts_app'
if (!(Test-Path -LiteralPath (Join-Path $runnerRoot 'pubspec.yaml'))) { $runnerRoot = Join-Path $workspaceRoot 'docs/members/tv1/dev/auth_contacts_app' }
if (!(Test-Path -LiteralPath (Join-Path $runnerRoot 'pubspec.yaml'))) { throw 'Missing dev runner' }
function Reset-GeneratedFolder([string]$folder) {
  $absoluteTarget = [IO.Path]::GetFullPath($folder)
  $allowedPrefix = [IO.Path]::GetFullPath($runnerRoot) + [IO.Path]::DirectorySeparatorChar
  if (!$absoluteTarget.StartsWith($allowedPrefix, [StringComparison]::OrdinalIgnoreCase)) {
    throw "Generated path is outside dev runner: $absoluteTarget"
  }
  if (Test-Path -LiteralPath $absoluteTarget) { Remove-Item -LiteralPath $absoluteTarget -Recurse -Force }
  New-Item -ItemType Directory -Force -Path $absoluteTarget | Out-Null
}
$targetModule = Join-Path $runnerRoot 'lib/features/auth_contacts'
Reset-GeneratedFolder $targetModule
foreach ($entry in @('auth_contacts.dart','domain','data','presentation','assets','integration')) {
  Copy-Item -LiteralPath (Join-Path $moduleRoot $entry) -Destination $targetModule -Recurse -Force
}
# The shared shell still imports the legacy preview widgets until TV1 is wired.
$sharedWidget = Join-Path $workspaceRoot 'lib/core/widgets/feature_placeholder.dart'
$previewWidget = Join-Path $moduleRoot 'presentation/auth_contacts_placeholder.dart'
if (Test-Path -LiteralPath $previewWidget) {
  if (!(Test-Path -LiteralPath $sharedWidget)) { throw 'Missing shared feature placeholder widget' }
  $targetWidgets = Join-Path $runnerRoot 'lib/core/widgets'
  New-Item -ItemType Directory -Force -Path $targetWidgets | Out-Null
  Copy-Item -LiteralPath $sharedWidget -Destination $targetWidgets -Force
}
$testSource = Join-Path $workspaceRoot 'test/auth_contacts'
if (Test-Path -LiteralPath $testSource) {
  $targetTests = Join-Path $runnerRoot 'test/auth_contacts'
  Reset-GeneratedFolder $targetTests
  foreach ($entry in (Get-ChildItem -LiteralPath $testSource)) {
    Copy-Item -LiteralPath $entry.FullName -Destination $targetTests -Recurse -Force
  }
}
Write-Host 'TV1 sources and tests synchronized into the isolated dev runner.'

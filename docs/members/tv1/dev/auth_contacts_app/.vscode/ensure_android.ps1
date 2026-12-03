param([int]$Port = 5554)

$ErrorActionPreference = 'Stop'
$workspace = Split-Path $PSScriptRoot -Parent
$properties = Join-Path $workspace 'android/local.properties'
$configuredSdk = $null
if (Test-Path -LiteralPath $properties) {
  $sdkEntry = Select-String -LiteralPath $properties -Pattern '^sdk\.dir\s*=' | Select-Object -First 1
  if ($sdkEntry) {
    $configuredSdk = ($sdkEntry.Line -split '=', 2)[1].Trim().Replace('\\', '\').Replace('\:', ':')
  }
}
$sdk = @($configuredSdk, $env:ANDROID_HOME, $env:ANDROID_SDK_ROOT, (Join-Path $env:LOCALAPPDATA 'Android/Sdk')) |
  Where-Object { $_ -and (Test-Path -LiteralPath (Join-Path $_ 'platform-tools/adb.exe')) } |
  Select-Object -First 1
if (!$sdk) { throw 'ADB was not found. Check the Android SDK in Android Studio or flutter doctor.' }

$adb = Join-Path $sdk 'platform-tools/adb.exe'
$serial = "emulator-$Port"

function Get-EmulatorState {
  $devices = & $adb devices
  if ($LASTEXITCODE -ne 0) { throw 'ADB could not list Android devices.' }
  foreach ($line in $devices) {
    if ($line -match "^$serial\s+(\S+)") { return $Matches[1] }
  }
}

$emulatorProcess = $null
if (!(Get-EmulatorState)) {
  $emulator = Join-Path $sdk 'emulator/emulator.exe'
  if (!(Test-Path -LiteralPath $emulator)) { throw 'Android Emulator is missing from the Android SDK.' }
  $avds = @(& $emulator -list-avds | Where-Object { $_.Trim() })
  if ($LASTEXITCODE -ne 0 -or $avds.Count -eq 0) {
    throw 'No Android Virtual Device was found. Create one in Android Studio Device Manager before running TV1.'
  }
  if ($env:TV1_ANDROID_AVD) {
    if ($env:TV1_ANDROID_AVD -notin $avds) { throw 'TV1_ANDROID_AVD does not match an installed Android Virtual Device.' }
    $avd = $env:TV1_ANDROID_AVD
  } elseif ('Medium_Phone_API_37.0' -in $avds) {
    $avd = 'Medium_Phone_API_37.0'
  } else {
    $avd = $avds[0]
  }
  if ($avd -notmatch '^[a-zA-Z0-9_.-]+$') { throw 'The Android Virtual Device name is invalid.' }
  $logFolder = Join-Path $workspace '.dart_tool'
  New-Item -ItemType Directory -Path $logFolder -Force | Out-Null
  $emulatorProcess = Start-Process -FilePath $emulator -ArgumentList @('-avd', $avd, '-port', "$Port", '-no-boot-anim') -PassThru -WindowStyle Normal `
    -RedirectStandardOutput (Join-Path $logFolder 'tv1-emulator.log') `
    -RedirectStandardError (Join-Path $logFolder 'tv1-emulator-error.log')
  Write-Host "Starting Android Virtual Device $avd ($serial)."
}

$deadline = [DateTime]::UtcNow.AddMinutes(3)
while ([DateTime]::UtcNow -lt $deadline) {
  if ((Get-EmulatorState) -eq 'device') {
    $booted = & $adb -s $serial shell getprop sys.boot_completed 2>$null
    if ($LASTEXITCODE -eq 0 -and ($booted -join '').Trim() -eq '1') {
      Write-Host "$serial is ready."
      exit 0
    }
  }
  if ($emulatorProcess -and $emulatorProcess.HasExited -and $emulatorProcess.ExitCode -ne 0) {
    throw 'Android Emulator could not start. See .dart_tool/tv1-emulator-error.log.'
  }
  Start-Sleep -Seconds 2
}
throw "$serial did not finish booting. Check the Android Emulator window and run TV1 again."

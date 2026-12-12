$ErrorActionPreference = 'Stop'

$RepoRoot = Split-Path -Parent $PSScriptRoot
Push-Location $RepoRoot
try {
    $FirebaseConfig = Join-Path $RepoRoot 'config\firebase.android.json'
    $KeyProperties = Join-Path $RepoRoot 'android\key.properties'
    $NativeConfig = Join-Path $RepoRoot 'android\app\google-services.json'

    if (-not (Test-Path $FirebaseConfig)) {
        throw "Missing $FirebaseConfig. Copy config\firebase.android.example.json and fill in your Firebase values."
    }
    if (-not (Test-Path $KeyProperties)) {
        throw "Missing $KeyProperties. Release signing requires android\key.properties and android\app\upload-keystore.jks."
    }
    if (-not (Test-Path $NativeConfig)) {
        throw "Missing $NativeConfig. Download the Android configuration for vn.classroom.study_chat_app from the same Firebase project."
    }
    $cloud = Get-Content -Raw -LiteralPath $FirebaseConfig | ConvertFrom-Json
    $native = Get-Content -Raw -LiteralPath $NativeConfig | ConvertFrom-Json
    $client = $native.client | Where-Object { $_.client_info.android_client_info.package_name -eq 'vn.classroom.study_chat_app' }
    if ($native.project_info.project_id -ne $cloud.FIREBASE_PROJECT_ID -or
        $native.project_info.project_number -ne $cloud.FIREBASE_SENDER_ID -or
        $client.client_info.mobilesdk_app_id -ne $cloud.FIREBASE_APP_ID) {
        throw 'Firebase Android configuration files must identify the same Android app.'
    }

    # Pre-cache prebuilt Android sqlite3 binaries so Dart's build hook reuses them locally
    # even on Windows machines with proxy/custom CA stores.
    $sqliteAssets = @{
        'download-a42fa9d0' = 'libsqlite3.arm.android.so'
        'download-0c2d3bfc' = 'libsqlite3.arm64.android.so'
        'download-949965f0' = 'libsqlite3.x64.android.so'
        'download-3888ba23' = 'libsqlite3.ia32.android.so'
    }
    $sharedCacheRoot = Join-Path $RepoRoot '.dart_tool\hooks_runner\shared\sqlite3\build'
    foreach ($entry in $sqliteAssets.GetEnumerator()) {
        $targetDir = Join-Path $sharedCacheRoot $entry.Key
        $targetFile = Join-Path $targetDir 'libsqlite3.so'
        if (-not (Test-Path $targetFile)) {
            New-Item -ItemType Directory -Force -Path $targetDir | Out-Null
            $url = "https://github.com/simolus3/sqlite3.dart/releases/download/sqlite3-3.5.2/$($entry.Value)"
            Write-Host "Pre-caching $($entry.Value)..." -ForegroundColor DarkCyan
            Invoke-WebRequest -Uri $url -UseBasicParsing -OutFile $targetFile
        }
    }

    Write-Host 'Building signed release APK...' -ForegroundColor Cyan
    $packageConfig = Join-Path $RepoRoot '.dart_tool\package_config.json'
    if (Test-Path $packageConfig) {
        flutter build apk --release --no-pub --dart-define-from-file=config/firebase.android.json
    } else {
        flutter build apk --release --dart-define-from-file=config/firebase.android.json
    }
    if ($LASTEXITCODE -ne 0) {
        exit $LASTEXITCODE
    }

    $ApkPath = Join-Path $RepoRoot 'build\app\outputs\flutter-apk\app-release.apk'
    if (-not (Test-Path $ApkPath)) {
        throw "Expected APK not found at $ApkPath"
    }

    $SizeMb = [Math]::Round((Get-Item $ApkPath).Length / 1MB, 2)
    Write-Host "Build succeeded: $ApkPath ($SizeMb MB)" -ForegroundColor Green
}
finally {
    Pop-Location
}

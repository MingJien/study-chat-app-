# Run once in the user's authenticated PowerShell terminal to upload release secrets to GitHub Actions.
$ErrorActionPreference = 'Stop'

$repoRoot = Split-Path -Parent $PSScriptRoot
$repo = 'MingJien/study-chat-app-'

Push-Location $repoRoot
try {
    function Assert-Success([string]$step) {
        if ($LASTEXITCODE -ne 0) {
            throw "$step failed (exit $LASTEXITCODE)."
        }
    }

    gh auth status
    Assert-Success 'GitHub CLI authentication'

    $keystorePath = Join-Path $repoRoot 'android\app\upload-keystore.jks'
    $keyPropsPath = Join-Path $repoRoot 'android\key.properties'
    $firebaseConfigPath = Join-Path $repoRoot 'config\firebase.android.json'
    $googleServicesPath = Join-Path $repoRoot 'android\app\google-services.json'

    foreach ($required in @($keystorePath, $keyPropsPath, $firebaseConfigPath)) {
        if (-not (Test-Path $required)) {
            throw "Missing required local file: $required"
        }
    }

    Write-Host "Uploading GitHub Actions secrets to $repo (values are not printed)..." -ForegroundColor Cyan

    $keystoreBase64 = [Convert]::ToBase64String([IO.File]::ReadAllBytes($keystorePath))
    $keystoreBase64 | gh secret set ANDROID_KEYSTORE_BASE64 --repo $repo
    Assert-Success 'Set ANDROID_KEYSTORE_BASE64'

    Get-Content -Raw -Path $keyPropsPath | gh secret set ANDROID_KEY_PROPERTIES --repo $repo
    Assert-Success 'Set ANDROID_KEY_PROPERTIES'

    Get-Content -Raw -Path $firebaseConfigPath | gh secret set FIREBASE_ANDROID_JSON --repo $repo
    Assert-Success 'Set FIREBASE_ANDROID_JSON'

    if (Test-Path $googleServicesPath) {
        Get-Content -Raw -Path $googleServicesPath | gh secret set GOOGLE_SERVICES_JSON --repo $repo
        Assert-Success 'Set GOOGLE_SERVICES_JSON'
    }

    Write-Host 'Secrets registered on GitHub:' -ForegroundColor Green
    gh secret list --repo $repo
    Assert-Success 'List GitHub secrets'
}
finally {
    Pop-Location
}

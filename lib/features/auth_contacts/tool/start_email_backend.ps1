$ErrorActionPreference = 'Stop'
$moduleRoot = Split-Path $PSScriptRoot -Parent
$workspaceRoot = [IO.Path]::GetFullPath((Join-Path $moduleRoot '../../..'))
$runnerRoot = Join-Path $workspaceRoot 'dev/auth_contacts_app'
if (!(Test-Path -LiteralPath (Join-Path $runnerRoot 'pubspec.yaml'))) { $runnerRoot = Join-Path $workspaceRoot 'docs/members/tv1/dev/auth_contacts_app' }
$hostFile = Join-Path $runnerRoot '.emulator-host'
if (!(Test-Path -LiteralPath $hostFile)) { throw 'Chạy start_firebase.ps1 ở terminal khác trước.' }
$firebaseHost = (Get-Content -LiteralPath $hostFile -Raw).Trim()
$backendRoot = Join-Path $moduleRoot 'backend'
$dataFolder = Join-Path $backendRoot '.local-data'
New-Item -ItemType Directory -Force -Path $dataFolder | Out-Null
$envFile = Join-Path $dataFolder 'emulator.env'
$secret = $null
if (Test-Path -LiteralPath $envFile) {
  $secretLine = Get-Content -LiteralPath $envFile | Where-Object { $_ -like 'OTP_HMAC_SECRET=*' } | Select-Object -First 1
  if ($secretLine) { $secret = $secretLine.Substring('OTP_HMAC_SECRET='.Length) }
}
if (!$secret) {
  $bytes = New-Object byte[] 32
  $random = [Security.Cryptography.RandomNumberGenerator]::Create()
  $random.GetBytes($bytes); $random.Dispose()
  $secret = [Convert]::ToBase64String($bytes)
}
@(
  'NODE_ENV=development', 'HOST=0.0.0.0', 'PORT=8787',
  "PUBLIC_BASE_URL=http://${firebaseHost}:8787", 'FIREBASE_PROJECT_ID=demo-auth-contacts',
  "FIREBASE_DATABASE_URL=http://${firebaseHost}:9000?ns=demo-auth-contacts-default-rtdb",
  "FIREBASE_AUTH_EMULATOR_HOST=${firebaseHost}:9099", "FIREBASE_DATABASE_EMULATOR_HOST=${firebaseHost}:9000",
  'FIREBASE_API_KEY=emulator-only', "OTP_HMAC_SECRET=$secret", 'MAIL_DELIVERY=smtp'
) | Set-Content -LiteralPath $envFile -Encoding utf8
$gmailVariables = @('TV1_ENV_FILE', 'MAIL_DELIVERY', 'MAIL_FROM', 'SMTP_HOST', 'SMTP_PORT', 'SMTP_SECURE', 'SMTP_USER', 'SMTP_PASSWORD')
$previous = @{}
Push-Location -LiteralPath $backendRoot
try {
  Write-Host 'TV1 - Cấu hình Gmail gửi OTP và liên kết tài khoản'
  Write-Host 'Tạo mật khẩu ứng dụng tại https://myaccount.google.com/apppasswords'
  $sender = (Read-Host 'Địa chỉ Gmail dùng để gửi thư').Trim()
  if ($sender -notmatch '^[^\s<>@]+@gmail\.com$') { throw 'Hãy nhập địa chỉ @gmail.com dùng để gửi thư.' }
  $credential = Read-Host 'Mật khẩu ứng dụng Google (nhập ẩn)' -AsSecureString
  $pointer = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($credential)
  try {
    $appPassword = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($pointer) -replace '\s', ''
  } finally {
    [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($pointer)
    $credential.Dispose()
  }
  if ($appPassword -notmatch '^[a-zA-Z0-9]{16}$') { throw 'Mật khẩu ứng dụng Google cần đủ 16 ký tự.' }
  foreach ($name in $gmailVariables) { $previous[$name] = [Environment]::GetEnvironmentVariable($name, 'Process') }
  $env:TV1_ENV_FILE = $envFile
  $env:MAIL_DELIVERY = 'smtp'
  $env:MAIL_FROM = "Classmate <$sender>"
  $env:SMTP_HOST = 'smtp.gmail.com'
  $env:SMTP_PORT = '465'
  $env:SMTP_SECURE = 'true'
  $env:SMTP_USER = $sender
  $env:SMTP_PASSWORD = $appPassword
  $appPassword = $null
  Write-Host "Backend TV1: http://${firebaseHost}:8787. Đang xác thực SMTP Gmail..."
  & node src/server.mjs
  if ($LASTEXITCODE -ne 0) { throw 'Backend email TV1 chưa khởi động được.' }
} finally {
  foreach ($name in $previous.Keys) {
    [Environment]::SetEnvironmentVariable($name, $previous[$name], 'Process')
  }
  Pop-Location
}

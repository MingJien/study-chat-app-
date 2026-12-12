# OTP email và liên kết khôi phục TV1

Backend này thuộc TV1 và chạy riêng với ứng dụng Flutter. Mật khẩu đăng nhập thông thường vẫn được Firebase Auth kiểm tra trực tiếp. Backend gửi mã OTP 6 số, liên kết đặt lại mật khẩu và liên kết xác minh email. Không cần sửa module chat/phòng/presence của TV2/TV3.

Backend gửi thư qua SMTP. Với bản chạy trên Windows, cấu hình một tài khoản Gmail gửi và vẫn có thể dùng Firebase Emulator để lưu tài khoản ứng dụng.

Bốn mẫu thư dùng tông xanh dương Classmate. Thư xác nhận đăng ký và thư đăng nhập làm nổi bật OTP và thời hạn 5 phút. Thư xác minh và khôi phục có nút mở trang tài khoản cùng liên kết để sao chép. Backend gửi kèm nội dung văn bản thuần để đọc được trên ứng dụng thư không hiển thị HTML.

## 1. Chạy ngay khi chưa có Firebase

Cần Node.js 22 trở lên, Flutter/Android SDK, Java và Android Emulator. Chạy từ gốc folder bài:

```powershell
./lib/features/auth_contacts/tool/sync_dev.ps1
cd dev/auth_contacts_app
flutter pub get
npm ci
cd ../../lib/features/auth_contacts/backend
npm ci
cd ../../../..
```

Mở ba terminal, giữ hai server chạy trong lúc thử:

```powershell
# Terminal 1, tại gốc folder bài
./lib/features/auth_contacts/tool/start_firebase.ps1
# Nếu có nhiều card mạng, thêm -HostAddress <IPv4 LAN máy tính>
```

```powershell
# Terminal 2, tại gốc folder bài
./lib/features/auth_contacts/tool/start_email_backend.ps1
```

Nhập Gmail gửi và mật khẩu ứng dụng vào PowerShell theo phần cấu hình bên dưới. Khi terminal báo **SMTP connection verified**, giữ cửa sổ mở để ứng dụng tiếp tục gửi thư.

```powershell
# Terminal 3, tại gốc folder bài
$emulatorHost = (Get-Content dev/auth_contacts_app/.emulator-host -Raw).Trim()
cd dev/auth_contacts_app
flutter run -d emulator-5554 --dart-define=USE_EMULATORS=true "--dart-define=EMULATOR_HOST=$emulatorHost"
```

Mở **Đăng ký**, nhập thông tin và bấm **Gửi mã xác nhận**. Mở thư **Mã xác nhận đăng ký Classmate**, nhập mã 6 số rồi bấm **Tạo tài khoản**. Backend tạo người dùng Firebase Auth đã xác minh email sau khi chấp nhận mã. Mã đăng ký chỉ dùng một lần và có hiệu lực 5 phút. Sau khi đăng ký, có thể đăng xuất và thử luồng **Đăng nhập bằng mã email** riêng.

Nhập mã 6 số trong thư vào app. Mã dùng một lần, hết hạn sau 5 phút; chờ 60 giây để gửi lại; sai 5 lần phải xin mã mới. Đăng nhập OTP sử dụng đúng UID cũ nên hồ sơ/danh bạ không bị nhân đôi. Đây là cách đăng nhập thay cho mật khẩu, không phải yêu cầu OTP sau mỗi lần đăng nhập bằng mật khẩu.

Ở màn đăng nhập, chọn **Quên mật khẩu**, yêu cầu gửi liên kết rồi mở thư Gmail nhận được. Trang có hai ô **Mật khẩu mới** và **Xác nhận mật khẩu mới**. Mật khẩu mới cần từ 6 ký tự, gồm chữ và số. Sau khi đặt lại, quay về app đăng nhập bằng mật khẩu mới. Liên kết chỉ dùng một lần.

Để xác minh email, vào **Cá nhân → An toàn tài khoản**, yêu cầu liên kết rồi mở thư Gmail nhận được. Xác minh xong, quay lại app và chọn **Tôi đã xác minh · Kiểm tra lại**. Đổi mật khẩu trong tài khoản cần mật khẩu hiện tại. OTP chứng minh quyền truy cập email cũng đánh dấu email đã xác minh.

Emulator chỉ chứa tài khoản thử trên máy này, có thể mất khi khởi động lại. Nếu IP LAN thay đổi, khởi động lại cả hai server rồi chạy lại app với host mới. Không dùng `0.0.0.0` làm địa chỉ công bố cho client. Nếu gặp lỗi analyzer đường dẫn tiếng Việt, chạy `tool/verify.ps1` theo README module hoặc clone vào đường dẫn không dấu.

## 2. Khi nhóm có Firebase thật

Người chốt cấu hình tạo **một project Firebase chung** cho cả nhóm:

1. Bật Authentication → phương thức Email/Password. Backend TV1 dùng Firebase Admin để tạo tài khoản sau khi xác nhận mã đăng ký. Để bắt buộc luồng này trên toàn project production, người quản lý Firebase tắt quyền tự đăng ký của client bằng cài đặt `client.permissions.disabledUserSignup`, rồi thử lại đăng ký qua TV1 và đăng nhập bằng mật khẩu. Áp dụng sau khi nhóm thống nhất vì đây là cài đặt cấp project. Xem [cấu hình quyền client của Google Identity Platform](https://docs.cloud.google.com/identity-platform/docs/reference/rest/v2/Config#Permissions).
2. Tạo Realtime Database. Ghi lại Project ID, URL database chính xác theo vùng và Web API Key trong cấu hình Firebase của project.
3. Đăng ký Android app với applicationId cuối của nhóm. Người quản lý file chung chạy FlutterFire CLI, khởi tạo Firebase một lần trong app chính và giữ cấu hình TV2/TV3 dùng cùng project.
4. Ghép Rules `profiles` và `userContacts` trong `../integration/database.rules.json` vào Rules chung đã review. Giữ quyền gốc `.read/.write=false`; `/authEmail` chỉ backend Admin được truy cập. Không deploy nguyên Rules TV1 đè lên chat/phòng của hai thành viên còn lại.
5. Backend dùng Firebase Admin: tải service account nếu chạy máy chủ tự quản, lưu file **ngoài Git repository** rồi đặt `GOOGLE_APPLICATION_CREDENTIALS` đến file đó. Hoặc dùng danh tính máy chủ được cấp quyền Firebase Auth/RTDB và quyền ký custom token. Không đưa file này vào Flutter/assets/dart-define.

Firebase Admin hỗ trợ tự tạo [liên kết hành động email](https://firebase.google.com/docs/auth/admin/email-action-links) để gửi bằng dịch vụ riêng. OTP được đổi thành [Firebase custom token](https://firebase.google.com/docs/auth/admin/create-custom-tokens) cho UID đã tồn tại. Tài khoản chưa đăng ký không tự được tạo qua OTP.

## 3. Cấu hình gửi thư thật vào Gmail

Gmail người nhận chỉ cần là địa chỉ đã đăng ký. **Tài khoản gửi thư** là cấu hình riêng của backend; không lấy mật khẩu Gmail của người dùng app.

### Gửi thử qua Gmail trên bản demo Windows

Tạo mật khẩu ứng dụng cho Gmail **gửi** trên trang [Mật khẩu ứng dụng Google](https://myaccount.google.com/apppasswords). Đặt tên `Classmate TV1` để dễ nhận biết. Giữ Firebase Emulator đang chạy rồi mở PowerShell tại gốc dự án.

    ./lib/features/auth_contacts/tool/start_email_backend.ps1

Nhập địa chỉ của tài khoản gửi và mật khẩu ứng dụng tại cửa sổ PowerShell. Mật khẩu được nhập ẩn và chỉ truyền vào tiến trình backend của lần chạy này. Backend kiểm tra kết nối và xác thực SMTP trước khi nhận yêu cầu. Đăng ký một địa chỉ nhận trong app rồi thử OTP, xác minh email hoặc quên mật khẩu. Khi dùng bản demo, mở liên kết trên thiết bị cùng mạng với máy chạy backend. Với người nhận ngoài mạng hoặc bản production, dùng URL HTTPS công khai như bên dưới.

Với tài khoản gửi Gmail dùng cho demo, bật xác minh 2 bước và tạo mật khẩu ứng dụng. Điền mật khẩu ứng dụng vào `SMTP_PASSWORD`, không dùng mật khẩu Gmail thường. Một số tài khoản trường/cơ quan hoặc bật bảo vệ nâng cao không có tùy chọn này; khi đó dùng dịch vụ SMTP khác và điền thông số của dịch vụ. Xem [hướng dẫn mật khẩu ứng dụng của Google](https://support.google.com/accounts/answer/185833?hl=vi).

Copy `production.env.example` thành `.env` trong backend và thay các giá trị mẫu:

| Biến | Điền gì |
| --- | --- |
| `PUBLIC_BASE_URL` | URL HTTPS công khai của backend, ví dụ `https://accounts.ten-mien-cua-nhom.vn`; máy người nhận mở được URL này |
| `FIREBASE_PROJECT_ID` | Project ID chung |
| `FIREBASE_DATABASE_URL` | URL RTDB thật, không phải URL Firebase Console |
| `FIREBASE_API_KEY` | Web API Key đúng cùng project |
| `GOOGLE_APPLICATION_CREDENTIALS` | Đường dẫn tuyệt đối tới service account ngoài repository, hoặc bỏ nếu dùng managed identity |
| `OTP_HMAC_SECRET` | Chuỗi ngẫu nhiên ít nhất 32 byte, giữ riêng trên server |
| `MAIL_DELIVERY` | `smtp` |
| `MAIL_FROM`, `SMTP_USER` | Tài khoản gửi được nhà cung cấp cho phép |
| `SMTP_HOST`, `SMTP_PORT`, `SMTP_SECURE` | Gmail demo: `smtp.gmail.com`, `465`, `true`; dịch vụ khác theo thông số nhà cung cấp |
| `SMTP_PASSWORD` | Mật khẩu ứng dụng/SMTP secret của tài khoản gửi |

Sinh secret rồi lưu trực tiếp vào file cục bộ; lệnh dưới không in secret ra terminal:

```powershell
# Chạy một lần tại backend SAU KHI copy production.env.example thành .env
node --input-type=module -e "import{randomBytes}from'node:crypto';import{readFileSync,writeFileSync}from'node:fs';const p='.env';writeFileSync(p,readFileSync(p,'utf8').replace(/^OTP_HMAC_SECRET=.*$/m,'OTP_HMAC_SECRET='+randomBytes(32).toString('hex')));"
```

Chạy backend trên máy chủ Node, đặt reverse proxy HTTPS đến cổng 8787 và không công khai cổng nội bộ. URL trong email phải trỏ về server chạy được liên tục; không dùng localhost/IP LAN của máy cá nhân cho người nhận bên ngoài mạng.

```powershell
# Terminal mới tại backend, không kế thừa biến của Emulator
Remove-Item Env:TV1_ENV_FILE -ErrorAction SilentlyContinue
Remove-Item Env:FIREBASE_AUTH_EMULATOR_HOST -ErrorAction SilentlyContinue
Remove-Item Env:FIREBASE_DATABASE_EMULATOR_HOST -ErrorAction SilentlyContinue
npm ci --omit=dev
npm start
```

Nếu dùng nền tảng cloud inject environment thì khai báo cùng các biến trong secret/environment của nền tảng. Với `NODE_ENV=production`, backend yêu cầu Firebase thật và URL HTTPS.

Cuối cùng app thật dùng Firebase config chung và `ACCOUNT_EMAIL_BASE_URL=https://...` (runner qua `--dart-define`); không bật `USE_EMULATORS`. Thử một email thật: đăng ký, nhận OTP, đăng nhập, mở link reset và đăng nhập lại. Kết quả gửi vào Inbox/Spam phải kiểm trên dịch vụ thật sau cấu hình.

## 4. Ghép Flutter vào project chung

Giữ `AuthContactsApi` gốc; khả năng bổ sung nằm trong `AuthContactsEnhancements`. Khi tạo repository, truyền `emailGateway: HttpAccountEmailGateway(baseUrl: Uri.parse(urlHttps), idTokenProvider: () async => FirebaseAuth.instance.currentUser?.getIdToken())`. Chỉ runner Emulator dùng `allowInsecureLocal: true`.

TV3 nối hai callback tùy chọn `LoginScreen.onOtpLogin` và `onForgotPassword` đến `EmailOtpScreen`/`ForgotPasswordScreen`. Đặt navigator của toàn bộ luồng đăng xuất (login/register/OTP/forgot) bên trong `signedOutBuilder` của `AuthContactsGate`; khi đăng nhập thành công gate xóa cả luồng đó. Vùng đăng nhập cũng dùng navigator theo `ValueKey(uid)` để tránh route tài khoản cũ. Runner trong `dev/` có ví dụ đầy đủ; không chép main/router/theme của runner đè lên app nhóm.

Ghép thêm `http`, `qr_flutter`, `mobile_scanner` và quyền camera theo README module. Tất cả dependency Flutter được ghi riêng để người phụ trách pubspec chung đối chiếu. SQLite TV1 dùng version 3 để lưu ghi chú, yêu thích và số lần đăng nhập bằng mật khẩu bị từ chối theo email trên thiết bị. QR chứa UID công khai, dùng trong màn quét của app hoặc dán link.

## 5. Kiểm thử lại

```powershell
# Tại backend, sau npm ci
npm test
# Giữ Firebase Emulator chạy; tại PowerShell đọc host từ runner:
$emulatorHost = (Get-Content ../../../../dev/auth_contacts_app/.emulator-host -Raw).Trim()
$env:FIREBASE_AUTH_EMULATOR_HOST = "${emulatorHost}:9099"
$env:FIREBASE_DATABASE_EMULATOR_HOST = "${emulatorHost}:9000"
npm run test:emulator
# Có Edge trên Windows:
$env:PLAYWRIGHT_CHANNEL = 'msedge'
npm run test:browser
# Máy không có Edge: npx playwright install chromium; bỏ PLAYWRIGHT_CHANNEL rồi chạy lại.
```

Browser test dùng cổng 8788 riêng, tự tạo tài khoản Emulator và tự đóng server/trình duyệt sau test. Kiểm đúng hai ô, xác nhận lệch, thành công, link đã dùng, mật khẩu mới đăng nhập đúng UID và bố cục 320/844/1024 px.

Từ gốc folder, giữ Firebase Emulator chạy rồi chạy `./lib/features/auth_contacts/tool/device_test.ps1`. Script khởi động riêng backend kiểm thử ở cổng 18787 và fixture mạng ở cổng 9098. Thư chỉ tồn tại trong bộ nhớ của tiến trình kiểm thử, và fixture tự đóng khi chạy xong. `verify.ps1` kiểm Flutter analyze và unit/widget. Xem `../TEST_REPORT.md` để đối chiếu kết quả đã chạy.

## 6. Lưu ý Git và vận hành

Copy nguyên module gồm `backend/.gitignore` và `package-lock.json` sang nhánh TV1; không copy `node_modules`, `.env`, `.local-data`, `.local-mail` hay service account. `.gitignore` cục bộ đi cùng backend giúp giữ các loại trừ ngay cả khi repo nhóm có `.gitignore` khác. Kiểm `git status`/`git diff --cached` trước commit; không ghi secret vào README hay chat.

OTP chỉ lưu HMAC kèm thời hạn và giới hạn thử, không trả mã cho Flutter. Quota lưu bằng transaction trong node riêng để nhiều backend instance dùng chung. Không tin IP do client tự gửi qua X-Forwarded-For; sau reverse proxy mặc định quota IP có thể gộp nhiều người, quota theo email vẫn tách riêng. Khi đưa hệ thống lên quy mô lớn, cấu hình proxy tin cậy và lịch dọn các record OTP/quota cũ tại `/authEmail` trên server. Không mở node này cho client để dọn dữ liệu.

Backend cuối khóa `firebase-admin 14.5.1`, `nodemailer 10.6.1`, yêu cầu Node 22+. Các bản này đã qua unit, SMTP, Emulator và browser test; audit tại ngày bàn giao không có cảnh báo dependency.

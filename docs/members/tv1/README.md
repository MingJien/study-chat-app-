# Ghi chú tích hợp TV1

Chủ trì: TV1 Auth và Contacts. Mỗi người chỉ cập nhật thư mục ghi chú của mình để giảm đụng cùng file.

## Bàn giao ngày 04/12/2026

Mã nguồn TV1 nằm trong `lib/features/auth_contacts/` và kiểm thử trong `test/auth_contacts/`. Nhánh `tv1` lấy `develop` tại commit `3bf19ea` làm nền. Commit bàn giao chỉ thay đổi ba đường dẫn thuộc TV1. Giữ các lớp `ContactsPlaceholder` và `AccountPlaceholder` để AppShell và router hiện tại tiếp tục nhận biết các màn hình chờ. TV3 nối các màn hình thật và ghép dependency theo bảng dưới trước khi kiểm thử toàn app.

Chức năng: đăng ký có mã xác nhận email, đăng nhập mật khẩu, đăng xuất; hồ sơ/avatar; tìm sinh viên; danh bạ một chiều; SQLite offline; OTP email 6 số; reset mật khẩu bằng link chỉ có mật khẩu mới/xác nhận; đổi mật khẩu có reauth; xác minh email; tìm danh bạ không dấu, lọc lớp/sắp xếp; yêu thích/ghi chú riêng offline; chia sẻ/quét QR. QR không mang token. Ghi chú/yêu thích chỉ lưu trên thiết bị, theo từng UID; không đồng bộ sang máy khác.

Đợt kiểm thử gần nhất có 166 kiểm thử Flutter, 25 kiểm thử backend/SMTP, 4 kiểm thử Firebase Emulator, 1 kiểm thử trình duyệt và 3 luồng Android, tổng cộng **199 kiểm thử đạt**. Xem [báo cáo](../../../lib/features/auth_contacts/TEST_REPORT.md). Nghiệm thu liên module thực hiện sau khi ghép vào AppShell chung.

## Yêu cầu TV3 ghép file chung

| File/vùng do TV3 quản lý | Thay đổi cụ thể cần ghép |
| --- | --- |
| `pubspec.yaml` + lock | Xem `pubspec.fragment.yaml` để biết cấu hình runner TV1. Giữ các phiên bản Firebase, SQLite, HTTP và FFI hiện có trên `develop`. Ghép các dependency còn thiếu như `path`, `qr_flutter`, `mobile_scanner`, `image_picker` và `share_plus`, rồi chạy pub get chung. |
| Assets trong pubspec | `lib/features/auth_contacts/assets/avatars/` và `lib/features/auth_contacts/assets/classroom_logo.png` |
| Android manifest chung | INTERNET và CAMERA; camera feature `android.hardware.camera` với `required=false`. Cấu hình debug cleartext chỉ cho Emulator; production dùng HTTPS |
| Firebase chung | Initialize một lần; bật Email/Password; truyền cùng Auth/RTDB instance vào repository. Chưa có cấu hình thật để deploy |
| `app.dart`/auth guard | Tạo một repository TV1 dùng chung Auth/RTDB đã khởi tạo. Dùng các form TV1 cho luồng xác thực hiện đang đi qua `SessionForm`. Điều hướng đăng nhập, đăng ký, OTP và quên mật khẩu nằm dưới `signedOutBuilder` của `AuthContactsGate`. Đặt điều hướng sau đăng nhập theo `ValueKey(user.uid)`. |
| `app_shell.dart` | Thay `ContactsPlaceholder()` bằng `ContactsScreen(api: api, onOpenProfile: ..., onSearch: ...)`; thay `AccountPlaceholder()` bằng `ProfileScreen(api: api, uid: user.uid)`; truyền api/user từ gate. Không thêm AppBar bên ngoài màn hình TV1 vốn đã có AppBar |
| Router | LoginScreen, RegisterScreen, EmailOtpScreen, ForgotPasswordScreen; profile(uid), edit(profile), ContactsScreen, SearchStudentsScreen; AccountSecurityScreen và ChangePasswordScreen, ProfileQrScreen và ScanProfileScreen có điều hướng nội bộ |
| TV1 → TV2 | `ProfileScreen.onMessage: (peerUid) async { ... }` gọi API TV2 `openDirectConversation(peerUid)` ở tầng tích hợp; TV1 không tạo conversationId |
| Rules chung | `develop` đã có `profiles` và `profilePhotos`. Đối chiếu các trường hồ sơ cũ, giới hạn ảnh và quyền sửa trước khi ghép. Thêm chỉ mục `displayName`, `email` theo Rules TV1 và node `userContacts`. Giữ `authEmail` dành riêng cho backend. Bảo toàn Rules phòng học, tin nhắn và presence. |

Màn đăng ký sử dụng cùng backend SMTP để xác nhận mã trước khi tạo người dùng Firebase Admin. Khi đổi phiên bản, khởi động lại backend theo hướng dẫn của TV1. Các route login mới nối bằng `LoginScreen.onOtpLogin` và `onForgotPassword`. Xem ví dụ navigator/repository trong runner riêng dưới đây. `AuthContactsApi` gốc giữ nguyên; `AuthContactsEnhancements` là interface bổ sung, `AuthIdentity.emailVerified` mặc định false. Model nằm trong module đến khi nhóm thống nhất core; không tạo bản model thứ hai. SQLite TV1 giữ tên `auth_contacts_v1.db`, version 3 thêm bảng `password_login_attempts` và giữ dữ liệu danh bạ, yêu thích, ghi chú. Repository TV1 khóa thử lại bằng mật khẩu theo email trên thiết bị trong 5 phút sau lần sai thứ tư.

## Chạy/test riêng ngay trong clone

Để chạy bằng VS Code sau khi đã mở hai server và Android Emulator:

```powershell
# Tại gốc clone
./lib/features/auth_contacts/tool/open_vscode.ps1
```

Script mở bản chạy ở đường dẫn không dấu, có cấu hình **TV1 - Android (Firebase Emulator)**. Xác nhận Workspace Trust nếu VS Code yêu cầu, rồi nhấn F5. IP cục bộ nằm trong file sinh `.local-run.json` bị Git bỏ qua. Chỉnh mã nguồn tại module gốc để lần đồng bộ sau lấy đúng nội dung.

F5 tự mở Android Emulator cổng 5554 khi cần và chờ Android khởi động xong rồi mới build. Giữ cửa sổ máy ảo mở trong phiên debug.

Runner chỉ dành cho TV1 ở `docs/members/tv1/dev/auth_contacts_app`, không tạo ba app Flutter tại gốc. Các script module tự tìm runner này. Tại gốc clone:

```powershell
./lib/features/auth_contacts/tool/sync_dev.ps1
cd docs/members/tv1/dev/auth_contacts_app
flutter pub get
npm ci
cd ../../../../../lib/features/auth_contacts/backend
npm ci
```

Từ terminal mới ở gốc clone, `./lib/features/auth_contacts/tool/verify.ps1` kiểm analyze/unit/widget bằng bản sao đường dẫn ASCII. Chạy app cần ba terminal:

```powershell
# Terminal 1 tại gốc clone
./lib/features/auth_contacts/tool/start_firebase.ps1
# Terminal 2 tại gốc clone
./lib/features/auth_contacts/tool/start_email_backend.ps1
# Terminal 3 tại gốc clone
$emulatorHost = (Get-Content docs/members/tv1/dev/auth_contacts_app/.emulator-host -Raw).Trim()
cd docs/members/tv1/dev/auth_contacts_app
flutter run -d emulator-5554 --dart-define=USE_EMULATORS=true "--dart-define=EMULATOR_HOST=$emulatorHost"
```

Script ở terminal 2 hỏi địa chỉ Gmail gửi và mật khẩu ứng dụng Google. Khi SMTP đã kết nối, đăng ký địa chỉ nhận trong app rồi mở inbox để lấy OTP hoặc liên kết. Xem `lib/features/auth_contacts/backend/README.md` để biết cách cấu hình demo và Firebase/SMTP production. Khi thực hiện trong clone, dùng runner trong `docs/members/tv1`. Giữ thông tin xác thực SMTP và service account bên ngoài Flutter và Git.

Khi Firebase Emulator đang chạy, từ gốc clone chạy `./lib/features/auth_contacts/tool/device_test.ps1` để kiểm thử các luồng native. Script dùng backend kiểm thử riêng ở cổng 18787. Test Rules riêng chạy `npm run test:rules` trong runner khi chưa có server Emulator khác chiếm cổng. Backend test xem README backend. Biến host lấy từ `.emulator-host` của runner trong docs.

## Git

Lấy nhánh TV1 từ GitHub. Người chốt dùng quy trình trong [GIT_WORKFLOW.md](../../GIT_WORKFLOW.md) để review thay đổi và ghép vào `develop` cùng phần nối dependency, Firebase Rules và AppShell.

```powershell
git fetch origin
git switch tv1
git pull --ff-only origin tv1
git diff --stat origin/develop...HEAD
```

Backend và runner có `.gitignore` riêng cho dependency, bản build và cấu hình cục bộ. Giữ mật khẩu SMTP và khóa dịch vụ trong môi trường riêng của người quản lý backend. Chạy các kiểm thử liên module sau khi nối màn đăng ký, danh bạ, hồ sơ và chuyển hướng sang chat.

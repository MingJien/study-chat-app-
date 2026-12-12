# Thành viên 1 Authentication và Contacts

Module Flutter Android cho phần II của bản phân công ngày 14/11/2026. Mã thực tế dùng Firebase Authentication, Firebase Realtime Database và SQLite `sqflite`. Không có dữ liệu mẫu hoặc tài khoản cố định trong module. Các fake chỉ nằm trong test.

Trong repo nhóm, mã nguồn TV1 nằm ở `lib/features/auth_contacts`, kiểm thử ở `test/auth_contacts` và runner riêng ở `docs/members/tv1/dev/auth_contacts_app`. Các script tự nhận vị trí runner. Khi chạy từ repo nhóm, dùng `docs/members/tv1/dev/auth_contacts_app` cho các lệnh bên dưới có đường dẫn `dev/auth_contacts_app`. Xem [hướng dẫn bàn giao](../../../docs/members/tv1/README.md) trước khi ghép vào AppShell chung.

## Phạm vi bàn giao

| Yêu cầu | Triển khai |
| --- | --- |
| TV1-01 | Đăng ký có OTP email, kiểm tra email/mật khẩu/xác nhận, UID từ Firebase, cập nhật displayName, khôi phục hồ sơ thiếu |
| TV1-02 | Đăng nhập, đăng xuất, `authStateChanges`, ngừng listener và chặn kết quả cũ khi đổi UID |
| TV1-03 | Hồ sơ của mình/người khác, sửa tên/lớp/bio/avatar, email chỉ đọc, bốn avatar assets |
| TV1-04 | Danh bạ một chiều, tìm sinh viên, thêm/xóa, không tự thêm và không trùng, callback nhắn tin |
| TV1-05 | SQLite hiển thị trước Firebase, cache theo `owner_uid`, offline chỉ đọc, chặn thêm/xóa offline |
| TV1-06 | LoginScreen, RegisterScreen, ProfileScreen, EditProfileScreen, ContactsScreen, SearchStudentsScreen; ContactDetailScreen dùng lại ProfileScreen |
| TV1-07 | API công khai trong `domain/contracts.dart`, export qua `auth_contacts.dart` |

Nâng cấp được yêu cầu thêm ngày 21/11/2026 gồm OTP email 6 số song song mật khẩu, quên mật khẩu qua liên kết, đổi mật khẩu có xác thực lại, xác minh email, tìm danh bạ không dấu, lọc lớp, sắp xếp, yêu thích, ghi chú riêng, chia sẻ và quét QR hồ sơ. Backend dùng SMTP để gửi OTP và liên kết tới email đăng ký. Xem [hướng dẫn chạy và cấu hình email](backend/README.md).

Module không triển khai chat, presence, phòng học, AppShell chính, router chính hoặc bộ theme riêng. Các màn hình sử dụng `Theme.of(context)` từ TV3; khoảng cách/góc bo nhất quán, vùng nội dung giới hạn 480 hoặc 680 px, cuộn khi bàn phím mở.

## Chạy thử riêng khi chưa có project chung

Giao diện đã được tinh chỉnh: khung đăng nhập/đăng ký căn giữa, nền chuyển sắc lấy từ theme, ô nhập/nút bo góc đồng bộ, lề thích ứng màn hình nhỏ, thẻ hồ sơ và danh bạ rõ cấp bậc. Giữ nguyên màu chủ đạo từ theme TV3, API và dữ liệu nghiệp vụ. Lượt kiểm tra giao diện mới: analyze sạch, 155 test đạt; ảnh/log ở `evidence/ui_refinement/`.

### Chạy bằng Visual Studio Code

Sau khi Firebase/Email Emulator và Android Emulator đã chạy theo hướng dẫn bên dưới, tại gốc folder hoặc clone nhóm:

```powershell
./lib/features/auth_contacts/tool/open_vscode.ps1
```

Script đồng bộ TV1, tạo bản chạy ở đường dẫn ASCII để tránh lỗi Flutter LSP với folder tiếng Việt, chạy pub get và mở VS Code. Nếu VS Code hỏi Trust, chính bạn xác nhận tin cậy project của mình. Chọn cấu hình **TV1 - Android (Firebase Emulator)** rồi nhấn **F5**; sửa giao diện khi debug có thể dùng Hot Reload. Cần extension Dart/Flutter; không chạy bằng Visual Studio IDE dành cho C#.

Cấu hình F5 mở máy ảo Android trên cổng 5554 nếu máy ảo đang tắt và chờ Android khởi động xong trước khi build. Giữ cửa sổ Android Emulator mở trong phiên debug. Nếu có nhiều máy ảo, có thể đặt `TV1_ANDROID_AVD` trong môi trường khởi chạy VS Code để chọn máy ảo TV1.

`launch.json` đi cùng runner. IP LAN được sinh trong `.local-run.json` bị Git bỏ qua, không hardcode vào cấu hình dùng chung. Source gốc để commit nằm trong `lib/features/auth_contacts`; folder VS Code mở là bản chạy được sinh ra, không commit thay cho module gốc. Cần đưa các sửa trực tiếp trong bản chạy về module gốc trước khi đồng bộ/chạy lại script.

Mở PowerShell tại gốc folder bài. Cần Flutter, Android SDK, Java phù hợp Gradle, Node.js và Android Emulator hoặc điện thoại Android.

```powershell
./lib/features/auth_contacts/tool/sync_dev.ps1
cd dev/auth_contacts_app
flutter pub get
npm ci
npm run test:rules
```

Lệnh `test:rules` tự bật/tắt Auth và Database Emulator, không cần tài khoản Firebase thật. Để chạy app, giữ emulator Firebase chạy ở terminal thứ nhất:

```powershell
# Chạy từ gốc folder bài, script tự chọn IPv4 LAN đang có gateway.
./lib/features/auth_contacts/tool/start_firebase.ps1
# Hoặc truyền rõ: .../start_firebase.ps1 -HostAddress 192.168.1.10
```

Để thử OTP/liên kết, cài backend một lần từ gốc folder rồi giữ terminal thứ hai chạy backend:

```powershell
cd lib/features/auth_contacts/backend
npm ci
cd ../../../..
./lib/features/auth_contacts/tool/start_email_backend.ps1
```

Ở terminal thứ ba:

```powershell
$emulatorHost = (Get-Content dev/auth_contacts_app/.emulator-host -Raw).Trim()
cd dev/auth_contacts_app
flutter run -d emulator-5554 --dart-define=USE_EMULATORS=true "--dart-define=EMULATOR_HOST=$emulatorHost"
```

Script ghi địa chỉ LAN vào `.emulator-host` và `firebase.local.json` dưới runner; hai file đều bị Git bỏ qua. Server cần công bố địa chỉ truy cập được từ Android để reconnect hoạt động; không công bố `0.0.0.0` làm địa chỉ client. Với điện thoại thật, dùng cùng IP LAN qua `--dart-define=EMULATOR_HOST=192.168.x.x`; hai thiết bị phải cùng mạng. Tài khoản tạo trong emulator chỉ là tài khoản test, không xuất hiện ở Firebase thật. Khởi động lại emulator sẽ xóa dữ liệu trừ khi chủ động cấu hình export/import.

Ứng dụng dev có hai tab Bạn học/Cá nhân để thử TV1. Nút Nhắn tin hiển thị UID đã chuyển, chờ TV2 ghép callback. Không coi runner này là AppShell cuối của nhóm. Web scaffold chỉ do Flutter tạo; sqflite của bản này phục vụ Android, không hỗ trợ chạy danh bạ trên web.

Nếu Flutter 3.47.7 báo lỗi LSP `FormatException` ở folder chứa dấu tiếng Việt, chạy script kiểm tra qua bản sao tạm có đường dẫn ASCII:

```powershell
./lib/features/auth_contacts/tool/verify.ps1
```

Hoặc clone repository vào đường dẫn không dấu như `C:/projects/classroom-chat`. Không cần đổi tên file phân công.

## Ghép vào project chung để tránh xung đột

1. Lấy repository của nhóm và tạo nhánh `feature/auth-contacts` từ `main` mới nhất.
2. Đưa đúng `lib/features/auth_contacts/` và `test/auth_contacts/` vào repository. Không chép đè toàn bộ folder dự án và không mang `dev/auth_contacts_app` sang AppShell chính.
3. Chuyển danh sách dependency bên dưới và khai báo assets cho người phụ trách file chung. Không thay nguyên `pubspec.yaml` của nhóm bằng file của runner.
4. Thống nhất kiểu `StudentProfile`, `AuthIdentity`, quy tắc lỗi và callback trước khi đổi `core/models` hoặc hợp đồng chung. Các model hiện nằm bên trong TV1 vì folder đầu vào chưa có core của nhóm; không tạo bản thứ hai nếu nhóm đã có cùng model. Có thể viết adapter TV1 hoặc đổi import sau khi nhóm chốt.
5. TV3 khởi tạo Firebase duy nhất một lần bằng cấu hình chung, tạo repository TV1 và truyền cùng một instance xuống các màn hình. TV1 không gọi `Firebase.initializeApp` trong module.
6. TV3 dùng `AuthContactsGate` tại gốc vùng màn hình bảo vệ. Đặt toàn bộ navigator chứa profile/edit/search/chat dưới vùng theo UID và dùng `ValueKey(user.uid)` để xóa route cũ khi đổi tài khoản. Không chỉ đổi trang phía dưới trong khi để trang hồ sơ của A nổi trên root navigator.
7. TV2/TV3 theo dõi `watchAuthState()` để hủy listener riêng và luôn truy vấn cache của mình theo UID hiện tại. TV1 chỉ có thể hủy listener thuộc TV1.
8. Nhóm review và ghép riêng hai node Rules `profiles` và `userContacts`; giữ nguyên Rules chat/phòng/presence. File `integration/database.rules.json` là cấu hình test chỉ TV1, **không deploy nguyên file này đè Rules chung**.
9. Chạy analyze, unit/widget test, test Emulator, rồi kiểm thử liên module T01–T04/T21–T24 và luồng TV1 → TV2/TV3 trước khi merge PR. Các test T05–T20 còn lại cần code của TV2/TV3, không thuộc bản TV1 này.

Các file dùng chung không được tạo/sửa tại gốc: `lib/main.dart`, `lib/app/`, `lib/core/`, `lib/firebase_options.dart`, `pubspec.yaml`, Rules Firebase chung. Toàn bộ cấu hình app thử nghiệm nằm dưới `dev/`.

Dependency đã khóa trong runner để tái lập, Flutter được kiểm tra là 3.47.7/Dart 3.13.5:

```yaml
dependencies:
  firebase_core: 5.1.0
  firebase_auth: 7.0.1
  firebase_database: 13.0.1
  sqflite: 2.4.4+2
  path: 1.9.1
  http: 1.6.0
  qr_flutter: 4.1.0
  mobile_scanner: 7.5.0
flutter:
  assets:
    - lib/features/auth_contacts/assets/avatars/
    - lib/features/auth_contacts/assets/classroom_logo.png
```

Test SQLite trên máy tính cần `sqflite_common_ffi: 2.4.5` trong dev_dependencies; unit/widget test cần `flutter_test`. Chỉ người tích hợp mới thêm dependency vào file chung sau khi đối chiếu phiên bản hai module còn lại. Không chạy nâng cấp toàn bộ dependency khi ghép.

## Ví dụ tích hợp TV3 và TV2

```dart
final authContacts = AuthContactsRepository(
  FirebaseIdentityGateway(FirebaseAuth.instance),
  FirebaseStudentStore(FirebaseDatabase.instance),
  SqliteContactsCache(),
  emailGateway: HttpAccountEmailGateway(
    baseUrl: Uri.parse(accountEmailBaseUrl), // HTTPS của backend TV1.
    idTokenProvider: () async => FirebaseAuth.instance.currentUser?.getIdToken(),
  ),
);

// Sau khi Firebase chung đã initialize; theme/router lấy từ TV3.
AuthContactsGate(
  api: authContacts,
  signedOutBuilder: (_) => LoginScreen(
    api: authContacts,
    onRegister: openRegisterRoute,
  ),
  signedInBuilder: (_, user) => AppShell(key: ValueKey(user.uid)),
);

ProfileScreen(
  api: authContacts,
  uid: peerUid,
  onMessage: (peerUid) async {
    // Truyền peerUid đến router chung hoặc gọi TV2 ở lớp tích hợp.
    // Chỉ TV2 tạo/tìm conversationId, TV1 không sinh ID này.
    openChatRoute(peerUid);
  },
);
```

Các tên `AppShell`, `openChatRoute`, `openRegisterRoute` ở ví dụ do TV3 cung cấp, không phải lớp được TV1 tạo. Callback `onMessage` trả `Future<void>` để xử lý loading/lỗi điều hướng; callback profile/search dùng `String uid`. `onEdit` có thể được TV3 truyền để dùng router chung, hoặc để trống và dùng màn hình sửa có sẵn.

## Hợp đồng dữ liệu và lỗi

| API | Kiểu trả về và quy tắc |
| --- | --- |
| currentUser | `AuthIdentity?` gồm UID/email/displayName; null khi chưa đăng nhập |
| watchAuthState() | `Stream<AuthIdentity?>`, nguồn `FirebaseAuth.authStateChanges()` |
| getUserProfile(uid) | `Future<StudentProfile?>`, null khi hồ sơ chưa tồn tại |
| watchUserProfile(uid) | `Stream<StudentProfile?>`, đóng khi đổi phiên |
| searchStudents(keyword) | `Future<List<StudentProfile>>`, loại chính mình, từ 2 ký tự, cần online |
| getContacts(uid) | `Future<ContactsSnapshot>`, chỉ UID hiện tại; offline đọc SQLite |
| watchContacts(uid) | Cache trước rồi dữ liệu Firebase; tên/avatar người liên hệ tự cập nhật |
| addContact(contactUid) | `Future<void>`, idempotent, một chiều, cấm self/offline |
| removeContact(contactUid) | `Future<void>`, chỉ xóa quan hệ danh bạ, không đụng tin nhắn |

API bổ sung: `register`, `signIn`, `signOut`, `ensureOwnProfile`, `updateOwnProfile`, `watchConnection`, `isOnline`, `dispose`. Lỗi nghiệp vụ dùng `AuthContactsException(code, message)` với thông báo tiếng Việt. Các mã chính: `unauthenticated`, `permission-denied`, `invalid-input`, `invalid-profile`, `offline`, `self-contact`, `not-found`, `session-changed`, `profile-sync-pending`; lỗi Auth giữ mã Firebase tương ứng. Stream lỗi mạng/Rules được UI hiển thị và cho thử lại.

Tìm sinh viên trên Firebase dùng truy vấn **tiền tố** họ tên hoặc email, có dấu tiếng Việt, giới hạn tối đa 30 kết quả mỗi truy vấn, gộp theo UID. Có thử biến thể nguyên văn/chữ thường/viết hoa đầu từ; không bảo đảm tìm giữa tên, bỏ dấu hay mọi cách viết hoa tùy ý. Tìm trong danh bạ đã lưu hỗ trợ chuỗi con tên/lớp không phân biệt hoa thường, bỏ dấu tiếng Việt/Đ và dấu Unicode tổ hợp; có lọc lớp, yêu thích và sắp xếp. Không thêm trường search/index vào schema chung.

`/profiles/{uid}` lưu đúng sáu trường `uid`, `displayName`, `email`, `avatarId`, `className`, `bio`. `/userContacts/{ownerUid}/{contactUid}` lưu `{updatedAt: ServerValue.timestamp}`; timestamp chỉ là lần thêm liên hệ. Cập nhật cache lấy từ hồ sơ đã tải về khi kết nối Firebase hoạt động. Ảnh mẫu hợp lệ là `avatar_01` đến `avatar_04`, nằm trong module và dùng được offline. Trong màn chỉnh sửa hồ sơ, bấm biểu tượng ảnh ở góc dưới bên phải avatar để mở thư viện, xem trước rồi lưu. Chọn lại ảnh mẫu để bỏ ảnh cá nhân. Ảnh được cắt vuông và thu nhỏ còn 160 × 160, lưu riêng tại /profilePhotos/{uid}. Khi ghép nhóm, thêm node profilePhotos từ Rules TV1 và dependency image_picker 1.2.4 (Flutter 3.41+, Dart 3.11+). Runner TV1 dùng màu chủ đạo xanh dương #1453A5.

SQLite riêng: giữ tên `auth_contacts_v1.db`. Migration lên version 3 giữ dữ liệu danh bạ và bảng `contact_preferences` của version 2, thêm bảng `password_login_attempts`. Bảng danh bạ dùng khóa `(owner_uid, contact_uid)`. Yêu thích và ghi chú dùng được offline theo từng tài khoản. Bảng số lần đăng nhập sai lưu email chuẩn hóa, số lần sai và thời điểm hết khóa trong SQLite của TV1. Không lưu mật khẩu hoặc token Auth. Xóa liên hệ cũng xóa ghi chú và yêu thích của liên hệ đó.

Mật khẩu có ít nhất 6 ký tự, gồm ít nhất một chữ và một chữ số. Đăng ký và đăng nhập hiển thị số ký tự thiếu ngay khi gõ. Firebase kiểm tra thông tin đăng nhập. Sau lần bị từ chối thứ tư liên tiếp, app khóa thử lại bằng mật khẩu theo email trên thiết bị trong 5 phút. Lỗi định dạng và mất kết nối không tính vào số lần sai. Khi hết khóa hoặc đăng nhập mật khẩu thành công, bộ đếm bắt đầu lại. Tài khoản cũ dùng mật khẩu không đạt quy tắc có thể sử dụng liên kết quên mật khẩu.

`AuthContactsApi` gốc giữ nguyên. Các phương thức mới nằm trong interface bổ sung `AuthContactsEnhancements`, `AuthIdentity.emailVerified` có giá trị mặc định false. TV2 vẫn nhận `peerUid` từ callback nhắn tin. Backend TV1 sở hữu node `/authEmail` cho OTP/quota; client không được đọc/ghi node này. Giữ `.read/.write` ở gốc Rules là false và chỉ cấp quyền từng node được giao; không bật quyền toàn database. Người tích hợp thêm quyền camera `android.permission.CAMERA` và camera feature `required=false` vào Android manifest; khi không có camera hoặc quyền camera, chọn ảnh QR từ thư viện hoặc dán liên kết.

Firebase profile là nguồn chuẩn của tên. Khi profile đã lưu mà cập nhật Auth name thất bại, API báo `profile-sync-pending`; lần `ensureOwnProfile` hoặc đăng nhập kế tiếp đồng bộ lại tên. Tạo hồ sơ thiếu dùng transaction create-if-absent nên không ghi đè hồ sơ đã tồn tại. Gate chờ đăng ký hoàn tất trước khi vào AppShell. Khi không thể đồng bộ, vẫn giữ phiên, có thử lại và xem danh bạ SQLite; không tự đăng xuất khi mất mạng.

Trong Hồ sơ sinh viên, mở QR hồ sơ rồi chọn Chia sẻ ảnh QR để mở bảng chia sẻ Android. Người nhận mở Trang chủ → Quét QR cạnh nút Cài đặt, quét camera hoặc chọn ảnh QR đã nhận. Có thể dán liên kết QR trực tiếp trong màn này. Hai tài khoản cần dùng cùng dữ liệu Firebase để mở hồ sơ.

## Firebase thật của nhóm

Tạo một Firebase project dùng chung, bật Authentication → Email/Password, tạo Realtime Database và đăng ký Android applicationId của nhóm. Người tích hợp chạy FlutterFire CLI để sinh cấu hình chung và ghép Rules đã review. Không đưa service account, mật khẩu hay khóa ký APK lên Git.

Để thử riêng runner bằng Firebase thật, truyền `FIREBASE_API_KEY`, `FIREBASE_APP_ID`, `FIREBASE_PROJECT_ID`, `FIREBASE_DATABASE_URL`, `FIREBASE_SENDER_ID` qua `--dart-define` hoặc một file JSON cục bộ và `--dart-define-from-file`. Không bật `USE_EMULATORS`. Runner không tự thay cấu hình Firebase của nhóm.

Tài liệu kỹ thuật đối chiếu: [Firebase Auth email/password](https://firebase.google.com/docs/auth/flutter/password-auth), [Realtime Database Flutter](https://firebase.google.com/docs/database/flutter/read-and-write), [Firebase Database Rules](https://firebase.google.com/docs/database/security), [sqflite](https://pub.dev/packages/sqflite).

## Kiểm thử và bằng chứng

Xem `TEST_REPORT.md` và `evidence/`. Ảnh widget test dùng fake được ghi rõ; luồng thiết bị dùng Firebase Emulator và sqflite thật. Không coi test Emulator là xác nhận Firebase production hoặc tích hợp với TV2/TV3. Không có source hai module đó trong folder đầu vào.

```powershell
# Tại gốc folder bài
./lib/features/auth_contacts/tool/sync_dev.ps1
cd dev/auth_contacts_app
flutter analyze
flutter test
flutter test --dart-define=CAPTURE_UI=true
npm run test:rules
# Giữ Firebase Emulator chạy ở terminal khác, chạy từ gốc folder bài:
./lib/features/auth_contacts/tool/device_test.ps1 -Device emulator-5554
```

Sau khi sửa module phải chạy lại `sync_dev.ps1` trước các lệnh trực tiếp. Script chỉ sao chép module/test TV1 vào bản dev; không chạm file của TV2/TV3.

Test Android dùng plugin Firebase/SQLite thật. Tài khoản B được tạo qua client REST của Emulator. Script `device_test.ps1` chỉ chọn thiết bị tên `emulator-...`, tự ngắt mạng giả lập khoảng 12 giây rồi khôi phục. Cần Android Emulator và Firebase Emulator qua `start_firebase.ps1`. Script mở riêng backend kiểm thử với thư lưu trong bộ nhớ ở cổng 18787. Fixture cổng 9098 dùng token ngẫu nhiên theo từng lượt. Bộ chạy dùng URL Database Emulator tường minh để mọi thao tác dùng cùng instance native.

## Quy trình Git bàn giao

Nhánh `tv1` chứa mã nguồn, kiểm thử, bằng chứng và runner độc lập. Người tích hợp lấy nhánh này và dùng [quy trình Git của nhóm](../../../docs/GIT_WORKFLOW.md) để review và ghép vào `develop`.

```powershell
git fetch origin
git switch tv1
git pull --ff-only origin tv1
git diff --stat origin/develop...HEAD
```

Giữ thông tin xác thực Firebase và SMTP trong cấu hình riêng của backend. Chạy runner để kiểm tra TV1 độc lập rồi kiểm thử lại với AppShell và dữ liệu Firebase chung sau khi ghép.

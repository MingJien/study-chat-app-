# Báo cáo kiểm thử thành viên 1

## Chuyển sang SMTP ngày 01/12/2026

Đã bỏ thông báo và chế độ hộp thư thử của bản chạy thường. Bản Windows khởi động backend sau khi xác thực SMTP. Bộ test Android dùng backend riêng để kiểm tra OTP, xác minh và đặt lại mật khẩu mà không cần thông tin Gmail thật.

Đạt 204 lượt kiểm thử gồm 164 Flutter, 11 Firebase Rules, 22 backend unit/HTTP/SMTP, 3 Firebase Emulator, 1 Edge và 3 Android. Flutter analyze sạch. Kết nối TLS từ máy chạy tới Gmail SMTP thành công. Kết quả gửi vào hộp thư thật được kiểm tra sau khi tài khoản Gmail gửi xác thực.


## Avatar, giao diện xanh dương và gửi thư ngày 01/12/2026

Đạt 205 lượt kiểm thử trong đợt rà soát, gồm 165 Flutter, 11 Firebase Rules, 22 backend unit/HTTP/SMTP, 3 backend Firebase Emulator, 1 trình duyệt Edge và 3 Android Emulator. Flutter analyze sạch. Ảnh thư viện được xem trước trước khi lưu; Android kiểm tra lưu, giữ ảnh khi sửa thông tin và khôi phục ảnh mẫu qua Firebase. Danh bạ tiếp tục cập nhật và phục hồi sau khi thử mất mạng. OTP, xác minh và đặt lại mật khẩu đã qua hộp thư preview, SMTP cục bộ và Firebase Emulator. Gmail cần tài khoản gửi và mật khẩu ứng dụng để xác nhận thư đến hộp thư thật.


## Rà soát lại ngày 01/12/2026

Cả 202 lượt kiểm thử đã đạt, gồm 163 test Flutter, 10 test Firebase Rules, 22 test backend unit/HTTP/SMTP, 3 test backend tích hợp Firebase Emulator, 1 test Edge đặt lại mật khẩu và 3 test tích hợp Android. Flutter analyze sạch. Log Flutter và Android nằm trong `evidence/full_audit/`.

Ba test Flutter mới kiểm tra nút Quay lại Android ở luồng trước và sau đăng nhập, cùng việc tải đúng hồ sơ khi màn hình nhận UID mới. Hai lỗi đã được tái hiện trước khi sửa. Kiểm thử email sử dụng Firebase Emulator và hộp thư thử. Android kiểm bộ giải mã QR trên ảnh tạo trong test.


## Quy tắc mật khẩu và khóa đăng nhập

`flutter analyze` sạch và 160 unit/widget test đạt. Các test kiểm tra báo số ký tự thiếu ngay khi nhập, yêu cầu cả chữ và số, khóa sau lần sai thứ tư, hết khóa đúng sau 5 phút và lưu trạng thái khóa qua lần mở lại SQLite. Android Emulator kiểm thử với Firebase Auth và SQLite thật, bao gồm từ chối mật khẩu đúng trong lúc đang bị khóa. Backend đạt 22 test unit/HTTP/SMTP, 3 test Firebase Emulator và test trình duyệt đặt lại mật khẩu. Log Flutter và Android ở `evidence/password_policy/`.

## Tinh chỉnh giao diện và chạy VS Code

Giao diện TV1 được cải thiện trong cùng ngày 21/11/2026: auth card căn giữa và cuộn khi mở bàn phím, nền chuyển sắc theo theme cha, ô nhập có trạng thái focus/error rõ ràng, nút bấm đồng bộ, lề nhỏ hơn trên màn hẹp, header hồ sơ có avatar viền và thẻ bạn học phân biệt yêu thích. Không đổi API, backend, schema hoặc chức năng TV2/TV3.

Đã chạy lại `flutter analyze` sạch và **155/155 unit/widget test đạt**, bao gồm bố cục 96 trường hợp, bàn phím, OTP, mật khẩu và thao tác danh bạ. Ảnh giao diện mới và log nằm ở `evidence/ui_refinement/`. Kết quả backend/Rules/native nghiệp vụ ở lượt nghiệm thu bên dưới vẫn là bằng chứng của các phần không sửa trong đợt giao diện này, không tính lại thành test mới.

Thêm cấu hình debug F5 riêng trong runner và `tool/open_vscode.ps1`, không sửa launch/settings gốc của nhóm. Script chuẩn bị bản chạy đường dẫn ASCII; `EMULATOR_HOST` lưu trong file cục bộ bị Git bỏ qua. VS Code cần người dùng tự xác nhận Workspace Trust trước lần debug đầu tiên.

Đã chạy thực tế bằng Dart/Flutter debugger trong VS Code sau khi người dùng xác nhận Trust: build APK thành công, kết nối VM Service thành công và hiển thị giao diện mới trên Android Emulator. Bằng chứng: `evidence/ui_refinement/vscode_run.log` và `vscode_android.png`. Đã khắc phục biến Git kế thừa bị thiếu trong môi trường khởi chạy Flutter, chỉ áp dụng cho bản chạy sinh ra, không sửa Git config hoặc bảo mật của máy.

## Nghiệm thu bản nâng cấp ngày 21/11/2026

Phạm vi mới theo yêu cầu: OTP email 6 số song song mật khẩu; reset bằng liên kết có hai ô mật khẩu mới/xác nhận; đổi mật khẩu có xác thực lại; xác minh email; tìm danh bạ không dấu, lọc lớp/sắp xếp; yêu thích/ghi chú riêng; chia sẻ/quét QR.

| Kiểm tra bản hiện tại | Kết quả | Bằng chứng mới |
| --- | --- | --- |
| Flutter analyze | Không có lỗi/cảnh báo/info | `evidence/upgrades/analyze.log` |
| Flutter unit/widget | 155/155 đạt | `evidence/upgrades/flutter_test.log` |
| Chạy lại từ clone nhóm bằng runner riêng | Analyze sạch, 155/155 đạt | `evidence/upgrades/clone_verify.log` |
| Backend unit/HTTP/SMTP | 22/22 đạt | `evidence/upgrades/backend_test.log` |
| Backend với Firebase Emulator | 3/3 đạt | `evidence/upgrades/backend_emulator.log` |
| Trang reset trên Edge headless | 1/1 đạt | `evidence/upgrades/browser_test.log`, `reset-*.png` |
| Firebase Rules | 10/10 đạt | `evidence/upgrades/firebase_rules.log` |
| Native Android, luồng gốc + nâng cấp | 2/2 đạt | `evidence/upgrades/android_integration.log` |
| APK dev thông thường từ main.dart | Build debug thành công | `evidence/upgrades/android_build.log` |
| Dependency backend | Audit 0 cảnh báo | `evidence/upgrades/npm_audit.json` |

Tổng 193 test tự động; mỗi luồng tích hợp tính là một test, không cộng các bước bên trong. Flutter gồm 43 test repository/HTTP/SQLite và 112 widget test. Có 96 trường hợp bố cục: bảy màn hình gốc + chín màn hình/trạng thái nâng cấp, tại 320×568, 844×390, 1024×768, mỗi kích thước có sáng/tối và chữ 150%. Không phát hiện overflow. Test hành vi gồm OTP sai/thiếu, gửi lại có thời gian chờ, reset link, xác nhận mật khẩu lệch, xác minh email, tìm không dấu + lọc lớp + yêu thích, lưu ghi chú và chặn QR không hợp lệ/trùng.

SQLite được kiểm bằng database thật: migration version 1 → 2 giữ danh bạ; transaction cập nhật từng phần favorite/note không ghi đè nhau; tách chủ tài khoản và lưu sau đóng/mở. Không dùng DB hoặc migration của TV2.

Backend kiểm HMAC, mã 6 số/5 phút, sai tối đa 5 lần, chờ gửi lại, quota nhiều request đồng thời, single-use chống hai request dùng mã cùng lúc, SMTP lỗi không cho dùng challenge, email chưa đăng ký không lộ tài khoản qua nội dung phản hồi, bearer token và người nhận xác minh lấy từ Firebase Auth. Test SMTP tạo server SMTP cục bộ thật, không gửi Gmail.

Firebase Emulator xác nhận custom token giữ UID/hồ sơ; user client không đọc được `/authEmail`; reset chỉ dùng một lần, mật khẩu cũ thất bại và mật khẩu mới đăng nhập đúng UID; link xác minh gửi cho đúng tài khoản đang đăng nhập. Browser test chạy script trang thật với CSP, kiểm mismatch/success/link dùng lại và ba chiều rộng; ảnh không chứa mật khẩu/OTP thật.

Android chạy plugin Firebase Auth, RTDB, sqflite và bộ giải mã QR native thật. Luồng mới xác minh email; đổi mật khẩu sai/đúng; khôi phục bằng link; OTP sai/đúng/dùng lại; favorite/note SQLite; tắt Wi-Fi/data khoảng 12 giây, sửa ghi chú offline, kết nối lại; chuyển A → B → A không đọc chéo ghi chú; tạo QR bằng qr_flutter và đọc lại bằng ML Kit qua mobile_scanner. Đọc QR ảnh được kiểm trên Android, không đại diện kiểm camera vật lý trong mọi điều kiện ánh sáng. Các form được kiểm thêm bằng widget test.

Ảnh mới trong `evidence/upgrades/` là ảnh widget test với fake chỉ ở thư mục test. Ảnh `reset-*.png` là trang backend thật với tài khoản Emulator. Bộ khung camera trong ảnh widget chỉ minh họa bố cục; không giả nhận diện QR đã quét camera thật.

Môi trường hiện tại: Windows, Flutter 3.47.7/Dart 3.13.5, Java 25, Android API 37, Node 24.14.0 (backend yêu cầu 22+), Firebase Admin 14.5.1, Nodemailer 10.6.1 và Playwright 1.62.1. Build Gradle có cảnh báo tương thích Kotlin tương lai của các plugin Firebase; build hiện tại thành công. Source/test bàn giao ở module gốc; chạy Flutter qua bản sao đường dẫn ASCII để tránh lỗi LSP do đường dẫn tiếng Việt.

**Giới hạn nghiệm thu:** chưa có Firebase/SMTP production, chưa gửi Gmail thật và chưa có nghiệp vụ TV2/TV3 để kiểm liên module. Hiện có clone khung nhóm tại `Cấu trúc up git`, nhánh `chore/team-project-structure`, commit khung local `3e8acb7`. TV1 được đưa vào đúng module/test/docs riêng; phần TV1 chưa stage/commit/push, không sửa file chung hoặc module TV2/TV3. Đối chiếu SHA-256 của 71 file ngoài phạm vi TV1 trước/sau bàn giao không phát hiện thay đổi. AppShell chung còn cần TV3 ghép dependency/Firebase/route theo `docs/members/tv1/README.md`; không coi clone khung đã tích hợp xong chỉ vì TV1 đã đạt test riêng. Cấu hình thật theo `backend/README.md`. Hợp đồng `AuthContactsApi`, sáu trường profile và callback chat `peerUid` giữ nguyên; các API nâng cấp là interface bổ sung.

## Bằng chứng bản gốc ngày 18/11/2026

Phần dưới lưu kết quả của bản gốc trước nâng cấp. Dùng bảng ngày 21/11 ở trên để đánh giá mã nguồn hiện tại.

Ngày kiểm tra: 18/11/2026. Phạm vi: Authentication và Contacts theo phần II của file phân công. Folder đầu vào chỉ có DOCX, chưa có source hoặc Firebase chung của nhóm.

## Kết quả cuối

| Kiểm tra | Kết quả | Bằng chứng |
| --- | --- | --- |
| Flutter analyze | Không có lỗi/cảnh báo | `evidence/analyze.log` |
| Unit và widget test | 75/75 đạt | `evidence/flutter_test.log` |
| Firebase Rules trên Emulator | 10/10 đạt | `evidence/firebase_rules.log` |
| Luồng native Android | 1/1 đạt, gồm nhiều bước xác minh | `evidence/android_integration.log` |
| APK app dev thông thường | Build debug thành công | `evidence/android_build.log` |
| PowerShell hỗ trợ chạy/test | Parser không báo lỗi; sync đã chạy thành công | `tool/` |

Tổng cộng 86 test tự động đạt. Số này gồm 75 test Flutter, 10 test Rules và một kịch bản tích hợp Android, không tính các bước bên trong kịch bản thành nhiều test riêng.

Môi trường: Windows, Flutter 3.47.7, Dart 3.13.5, Java 25, Android Emulator Medium Phone API 37.0, Firebase Auth Emulator và Realtime Database Emulator. SQLite trên Android dùng sqflite thật; test SQLite trên máy tính dùng FFI với file database thật.

## Phần đã xác minh

**22 unit test repository:** UID lấy từ Auth; mật khẩu truyền nguyên vẹn; dữ liệu không hợp lệ bị chặn; lỗi email trùng/sai thông tin đăng nhập; bổ sung hồ sơ khi đăng ký dở dang; không tạo hồ sơ trùng; chờ đăng ký hoàn tất trước khi gate chuẩn bị hồ sơ; sửa tên/avatar đồng bộ Auth và Database; đồng bộ lại tên sau lỗi một phần; từ chối avatar/bio sai; danh bạ một chiều và không trùng; cấm self/missing UID; chỉ xóa quan hệ liên hệ; cấm thêm/xóa offline; cache theo chủ sở hữu; đổi tài khoản không đọc cache cũ; kết quả tìm kiếm cũ bị loại sau đổi phiên; listener hồ sơ cũ đóng khi đăng xuất; cache hiển thị trước dữ liệu online; lỗi stream giữ cache; theo dõi kết nối không mất sự kiện lúc bắt đầu; từ chối truy cập khi chưa đăng nhập.

**3 test SQLite:** khóa ghép chống trùng; thay danh bạ A không xóa dữ liệu B; dữ liệu còn sau đóng/mở DB và bảng chỉ có sáu cột được giao, không có mật khẩu/token.

**50 widget test:** 42 trường hợp bố cục của bảy màn hình tại 320×568, 844×390 và 1024×768, mỗi kích thước có light/dark và text scale 1.5; bảy test thao tác/trạng thái; một test xuất bảy ảnh minh chứng. Không có overflow được phát hiện. Kiểm tra bàn phím giả lập cao 300 px, cuộn tới nút đăng ký, xác nhận mật khẩu sai, callback chat truyền đúng peerUid, không nhắn tin chính mình, bỏ kết quả tìm kiếm cũ, giữ danh bạ offline và hiển thị lỗi có thử lại.

**10 test Rules:** quyền đọc/sửa hồ sơ của chủ; sinh viên khác xem hồ sơ công khai; cấm anonymous; cấm sửa/xóa hồ sơ trái quyền; cấm giả UID/email/avatar/trường thừa; giới hạn tên/lớp/bio và tên trắng; danh bạ một chiều với timestamp server; cấm self/UID không tồn tại/timestamp tự đặt/ghi cho owner khác; cấm đọc danh bạ người khác; truy vấn tiền tố có chỉ mục; xóa liên hệ không xóa profile và Rules TV1 không cấp quyền ghi chat/phòng/presence.

**Android với plugin thật:** đăng ký A; email trùng bị từ chối; cập nhật tên/avatar/lớp/bio; tạo B bằng client REST Emulator; tìm B; thêm hai lần chỉ có một liên hệ; native SDK bị Rules từ chối đọc danh bạ/sửa hồ sơ của B; cấm self; listener danh bạ nhận dữ liệu online; ngắt mạng Android bằng fixture, đọc cache SQLite và giữ phiên A; cấm xóa offline; khôi phục mạng, nhận online trở lại; xóa/thêm danh bạ online; đăng xuất A; sai mật khẩu bị từ chối; đăng nhập B, danh bạ B rỗng và không thể lấy danh bạ A; đăng nhập A lại, liên hệ và hồ sơ còn đúng; dựng ContactsScreen trên Android không có lỗi Flutter.

Kịch bản Android gọi repository bằng Firebase SDK/sqflite thật và kiểm tra màn hình danh bạ; các form nhập liệu được kiểm bằng widget test. Tài khoản và mật khẩu test sinh lúc chạy, không hardcode vào module.

## Ảnh giao diện

Bảy ảnh `login.png`, `register.png`, `contacts.png`, `search.png`, `profile.png`, `contact_detail.png`, `edit_profile.png` nằm trong `evidence/`. Đây là ảnh widget test với dữ liệu fake trong `test/auth_contacts/support/`, không phải dữ liệu cố định của ứng dụng thật. Bộ ảnh dùng để đối chiếu bố cục, màu sắc, khoảng cách và trạng thái màn hình.

`evidence/android_login.png` là ảnh chụp APK dev thông thường thực sự chạy trên Android Emulator sau kiểm thử, ở màn hình đăng nhập.

## Điều kiện tái lập

Làm theo README. Với kiểm thử Android, khởi động Firebase qua `start_firebase.ps1` rồi chạy `device_test.ps1`. Script tạo cấu hình host LAN cục bộ bị Git bỏ qua, giúp Android sử dụng đúng địa chỉ cả khi reconnect. Fixture mạng chỉ điều khiển Android Emulator được chọn, khôi phục Wi-Fi/data sau chu kỳ thử và khi kết thúc script.

Các lệnh Flutter được chạy trong bản sao có đường dẫn ASCII vì Flutter analyzer của môi trường này gặp lỗi LSP với tên folder tiếng Việt. Source bàn giao vẫn nằm đúng module ban đầu. Script verify/device_test cũng tạo bản sao tạm để người nhận chạy lại theo cùng cách.

Build hiện thành công; Gradle có cảnh báo từ dependency Firebase về việc chuyển sang Kotlin tích hợp trong các phiên bản tương lai. Dependency đã được khóa trong runner để tái lập; khi ghép nhóm phải thống nhất phiên bản trước khi thay pubspec chung.

## Việc cần làm tại lần ghép chung

| Hạng mục | Trạng thái bàn giao |
| --- | --- |
| T01–T04 | Phần TV1 đã kiểm bằng test nêu trên; chạy lại với Firebase test chung khi nhóm có cấu hình |
| T02 cập nhật ở màn hình TV2/TV3 | API watch profile đã có; cần kiểm khi hai module đó được ghép |
| T05–T20 chat/phòng/presence/theme | Thuộc TV2/TV3; chưa kiểm vì không có source các module đó |
| T21 đổi tài khoản cùng thiết bị | TV1 đã đạt trên Android; TV2/TV3 vẫn phải kiểm cache/listener của mình |
| T22 đóng/mở toàn app | Phiên dùng persistence mặc định của Firebase; cần nghiệm thu cold start cùng AppShell và theme TV3 |
| T23 lỗi Firebase | Đã kiểm lỗi repository/Rules và UI có lỗi/thử lại; chạy lại với backend chung |
| T24 xoay/bàn phím | Đã kiểm bố cục nhiều kích thước và bàn phím bằng widget test; cần demo toàn app trên thiết bị nhóm |
| Firebase production của nhóm | Chưa được cung cấp; không tạo hoặc deploy thay cấu hình chung |
| Issue, branch chung, PR, push, review, merge | Chưa thực hiện do chưa có repository/remote của nhóm |

Khi đưa lên Git, chỉ ghép module và tests TV1 trước; dependency/assets/contract/Rules ghép theo checklist README. Bộ app `dev/auth_contacts_app` phục vụ kiểm chứng riêng, không thay main/router/theme của TV3. Chưa có kết luận rằng toàn bộ ứng dụng ba thành viên đã tích hợp xong.

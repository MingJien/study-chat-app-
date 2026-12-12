# Study Chat App

Ứng dụng thảo luận học tập bằng Flutter và Firebase. Nhánh `tv2` triển khai chat riêng, chat phòng, trạng thái hoạt động và lịch sử SQLite trên bộ khung chung ở `develop`.

## Chạy TV2 trong VS Code

Mở thư mục này, chọn **Run and Debug → TV2 · Mở Study Chat trong trình duyệt** và nhấn **F5**. Bản web đã biên dịch dùng Firebase Emulator trên máy. Có thể chạy cùng cấu hình bằng `python tools/preview.py` rồi mở <http://127.0.0.1:8765>.

Trên `fix-tv2`, tải artifact `study-chat-fix-tv2-web` trong GitHub Actions. Giải nén file tải về và đặt `study-chat-web.zip` bên trong vào `preview/` trước khi nhấn F5.

### Bản Android Cloud có thông báo đẩy

1. Đặt `android/app/google-services.json` và `config/firebase.android.json` của cùng ứng dụng Android `vn.classroom.study_chat_app`. Đặt `FIREBASE_EMULATOR` thành `false` và dùng cấu hình ký của APK đã phát hành nếu muốn cập nhật tại chỗ.
2. Trong `functions/.env.<project-id>`, đặt `STUDY_CHAT_DATABASE_INSTANCE` bằng tên instance RTDB, `STUDY_CHAT_DATABASE_URL` bằng URL đầy đủ của instance và `STUDY_CHAT_FUNCTIONS_REGION` bằng vùng Cloud Functions hỗ trợ trigger của instance. Triển khai Rules và Functions trên cùng dự án Firebase có bật Cloud Messaging và Cloud Scheduler.
3. Từ thư mục dự án, chạy `npx firebase-tools deploy --only database,functions --project <project-id>` rồi chạy `powershell -File tools/build_release_apk.ps1`. APK cài trên điện thoại cần cấp quyền thông báo. Để thử, đưa app của người nhận xuống nền rồi gửi tin hoặc đặt lịch chung bằng tài khoản khác.

APK demo trong Actions dùng Firebase Emulator. Bản web và APK demo vẫn có hoạt động hội thoại và nhắc hẹn khi app đang mở. Mã nguồn Functions/Rules ở nhánh tích hợp không tự triển khai lên Firebase thật; bản APK v1.0.5 đã phát hành cũng chưa chứa thay đổi này. Trước khi triển khai Cloud, cần đánh giá giới hạn thiết bị/lịch nhắc để tránh quá tải, thu hồi token khi đăng xuất ngoại tuyến và cách chuyển đổi các mục hàng đợi nhắc hẹn nếu trước đó đã triển khai khóa hàng đợi dạng cũ. Kiểm tra `npm audit --prefix functions` cũng còn 8 cảnh báo mức vừa trong phụ thuộc Firebase Admin và các gói gián tiếp; cần xử lý/đánh giá riêng trước khi vận hành backend thật. Thanh hoạt động hội thoại hiện theo dõi toàn bộ ghi chú, bình chọn và lịch nhắc của cuộc trò chuyện; cần đo tải và bổ sung truy vấn/nhật ký giới hạn trước khi dùng ở phòng có lịch sử lớn, không cắt bớt lịch lặp theo thời điểm tạo vì sẽ mất nhắc hẹn còn hiệu lực. Dòng hoạt động trong chat là thông tin do ứng dụng gửi, không phải nhật ký kiểm toán đáng tin cậy; quyền thành viên/vai trò luôn lấy từ trạng thái phòng chính thức.

F5 tạo sẵn các tài khoản demo `an@demo.example.test`, `binh@demo.example.test` và `chi@demo.example.test` trên Firebase Emulator, cùng mật khẩu `StudyChat-local-demo1`. Mở thêm cửa sổ InPrivate và đăng nhập tài khoản thứ hai để thử chat hai chiều. Chế độ demo dùng email và mật khẩu. Đăng ký, mã email và khôi phục mật khẩu cần cấu hình dịch vụ email. Xem [hướng dẫn TV2](docs/members/tv2/README.md).

Trong chat, chọn **Thêm vào tin nhắn → Đặt câu hỏi học tập**. Người khác trả lời bằng thao tác **Trả lời** trên câu hỏi. Người đặt câu hỏi mở menu của lời giải và chọn **Chốt làm đáp án cho câu hỏi**. Cả hai có thể mở **Công cụ hội thoại → Thẻ tự ôn**, lật thẻ và tự đánh giá ngay trong cuộc trò chuyện.

## Chia phần việc

| Thành viên | Nhánh GitHub | Source riêng | Test riêng |
| --- | --- | --- | --- |
| TV1 – Auth, hồ sơ, danh bạ | `tv1` | `lib/features/auth_contacts/` | `test/auth_contacts/` |
| TV2 – Chat, presence, cache tin nhắn | `tv2` | `lib/features/realtime_chat/` | `test/realtime_chat/` |
| TV3 – Phòng học, thông báo ghim | `tv3` | `lib/features/study_community/` | `test/study_community/` |

TV3 đồng thời tích hợp `main.dart`, `app/`, theme và router. Dependency, model/contract chung, cấu hình Android/Firebase cần cả nhóm thống nhất. Quy ước này giảm xung đột; thư mục và nhánh không tự ngăn người khác sửa cùng file.

## Cấu trúc

```text
study-chat-app-/
├── android/                         # Khung Android chung
├── lib/
│   ├── main.dart                    # Điểm chạy duy nhất, TV3 tích hợp
│   ├── app/                         # app.dart, app_router.dart, app_theme.dart, app_shell.dart
│   ├── core/
│   │   ├── models/                  # Model chung đã thống nhất
│   │   ├── contracts/               # Interface chung đã thống nhất
│   │   ├── navigation/              # Kiểu tham số route
│   │   └── widgets/                 # Widget dùng chung
│   └── features/
│       ├── auth_contacts/           # TV1
│       ├── realtime_chat/           # TV2
│       └── study_community/         # TV3
├── test/
│   ├── app/                         # Kiểm tra tích hợp, TV3
│   ├── auth_contacts/
│   ├── realtime_chat/
│   └── study_community/
├── docs/
│   ├── GIT_WORKFLOW.md
│   ├── FILE_OWNERSHIP.md
│   ├── requirements.md
│   ├── data_schema.md
│   ├── module_contracts.md
│   ├── firebase_rules.md
│   ├── test_cases.md
│   └── members/{tv1,tv2,tv3}/        # Yêu cầu tích hợp riêng
├── .github/                         # Mẫu PR và kiểm tra Flutter
├── pubspec.yaml                     # Dependency chung
└── pubspec.lock                     # Commit để nhóm dùng cùng phiên bản
```

Mỗi feature có `data/`, `domain/`, `presentation/`, `assets/`, `integration/` và file export. Thư mục chưa có code giữ bằng `.gitkeep` để Git đưa lên đầy đủ.

## Phát triển mã Flutter của nhóm

Mốc công cụ: Flutter **3.47.7**, Dart **3.13.5**, Android SDK tương thích Flutter. Nên clone vào đường dẫn không dấu, ví dụ `C:/projects/study-chat-app`.

```powershell
flutter pub get
flutter analyze
flutter test
flutter run
```

Các lệnh Flutter ở trên dành cho máy phát triển của nhóm. Quy trình F5 ở đầu trang dùng bản web đóng gói. GitHub Actions xây dựng và kiểm tra bản web từ mã Dart.

## Bắt đầu làm nhóm

1. Kiểm tra `main` và `develop` đã có khung trước khi ba người bắt đầu. Nếu đã có, bỏ qua bước khởi tạo trong [quy trình Git](docs/GIT_WORKFLOW.md).
2. Mỗi người dùng nhánh `tv1`, `tv2` hoặc `tv3` đã có, cập nhật từ `develop` rồi làm trong module của mình.
3. Chỉ stage đường dẫn mình phụ trách. Tạo PR vào `develop`, người khác review; đưa bản chạy được từ `develop` sang `main`.
4. Đề nghị thêm package/assets/route trong `docs/members/tvN/`; TV3 ghép file chung trong PR riêng.

Tên `feature/auth-contacts`, `feature/realtime-chat`, `feature/study-community` trong tài liệu tương ứng `tv1`, `tv2`, `tv3` trên repo. Dùng một bộ tên, không cần thêm ba nhánh song song.

Đọc [quyền sửa file](docs/FILE_OWNERSHIP.md), [hợp đồng module](docs/module_contracts.md), [schema dữ liệu](docs/data_schema.md) trước khi code. Source TV1 hiện có ở workspace bên ngoài bản clone chưa được chép vào khung này. Khi ghép, đưa source/test vào đúng module, thay placeholder và đối chiếu dependency/API; không chép cả app dev hay đè `pubspec.yaml`.

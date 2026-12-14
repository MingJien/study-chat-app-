# Nhóm 06 — ĐỀ TÀI 6: ỨNG DỤNG NHẮN TIN TRỰC TUYẾN & PHÒNG THẢO LUẬN HỌC TẬP (CLASSROOM REALTIME CHAT & DISCUSSION)

Ứng dụng di động đa nền tảng (**Study Chat App**) hỗ trợ sinh viên trao đổi học tập, thảo luận theo phòng học và tra cứu lịch sử tin nhắn, danh bạ ngay cả khi ngoại tuyến. Dự án được xây dựng bằng **Flutter/Dart** kết hợp **Firebase Authentication**, **Firebase Realtime Database** (SDK Stream & REST API `.json`) và **SQLite (`sqflite`)**.

## Thông tin đồ án

- **Trường:** Đại học Đồng Tháp — Khoa Công nghệ và Kỹ thuật
- **Học phần:** Lập trình Ứng dụng cho Thiết bị Di động (`CNTT23A-CS` · Học kỳ 1, Năm học 2026 – 2027)
- **Giảng viên hướng dẫn:** ThS. Đoàn Nhựt Trường

| STT | Họ và tên | MSSV | Phân hệ phụ trách | Nhiệm vụ chính |
| --- | --- | --- | --- | --- |
| 1 | Phạm Văn Tú | `0023410186` | `auth_contacts` | Firebase Auth, đăng ký/xác minh qua OTP email, hồ sơ & danh bạ bạn học, mã QR, SQLite cache danh bạ (`auth_contacts_v1.db`). |
| 2 | Phạm Minh Chiến | `0023412629` | `realtime_chat` | Chat 1–1 & chat nhóm thời gian thực (`StreamBuilder`), Firebase RTDB REST API (`.json`), cuộn tin mới, trạng thái Online/Offline & cache 30 tin gần nhất (`study_chat_tv2.db`). |
| 3 | Huỳnh Minh Hiếu | `0023410888` | `study_community` & `app` | Phòng học tập, thành viên & lời mời, thông báo ghim phòng, Trang chủ, điều hướng (`AppRouter`), giao diện Sáng/Tối (`ThemeController`) & tích hợp hệ thống. |

## Chức năng chính của ứng dụng

1. **Xác thực & Hồ sơ sinh viên:** Đăng ký/đăng nhập Email & mật khẩu, OTP email qua backend Node.js, đặt lại mật khẩu, tách dữ liệu riêng tư (`/profiles/{uid}`) và công khai (`/publicProfiles/{uid}`), chia sẻ & quét mã QR kết bạn.
2. **Danh bạ bạn học ngoại tuyến:** Tìm kiếm sinh viên, kết bạn hai chiều, lưu danh bạ theo từng tài khoản (`owner_uid`) trong SQLite kèm trạng thái yêu thích và ghi chú riêng.
3. **Nhắn tin 1–1 & nhóm thời gian thực:** Gửi/nhận tin nhắn qua `StreamBuilder`, ghi tin an toàn qua `ChatRest` (`.json`), gửi ảnh/tệp đính kèm, thả cảm xúc, trả lời, ghim/sao chép/thu hồi/xóa ở phía tôi, đặt **câu hỏi học tập** và ôn tập bằng **thẻ tự ôn**. Khi mất mạng tự động chuyển sang đọc cache tối đa **30 tin gần nhất** trong SQLite.
4. **Trạng thái Online / Offline (`presence`):** Theo dõi `.info/connected`, quản lý phiên tại `presence/{uid}/sessions/{key}` và tự động cập nhật `lastSeen` qua `onDisconnect()`.
5. **Phòng thảo luận học tập:** Tạo phòng học, bật/tắt **Hiện trong Khám phá** (`roomDiscovery`), tham gia bằng mã phòng hoặc lời mời, phân quyền chủ phòng/phó phòng, quản lý bảng tin nhóm (thông báo ghim `roomNotices`, ghi chú, bình chọn, nhắc hẹn).
6. **Giao diện & Cập nhật:** Material 3 hỗ trợ **Sáng / Tối / Theo hệ thống**, co dãn responsive (`LayoutBuilder`, `MediaQuery`, `FittedBox`) và kiểm tra bản cập nhật APK qua GitHub Releases (`AppUpdater`).

## Công nghệ sử dụng

- **Frontend / Mobile:** Flutter `3.47.7`, Dart `3.13.5`, `rxdart`, `http`, `sqflite`, `path_provider`, `shared_preferences`, `qr_flutter`, `mobile_scanner`, `file_picker`, `image_picker`
- **Backend & Cloud:** Firebase Authentication, Firebase Realtime Database + Security Rules (`firebase/database.rules.json`), Cloud Functions (`functions/`), Node.js Email/OTP service (`lib/features/auth_contacts/backend/`)
- **Kiểm thử & CI/CD:** Unit/Widget tests (`flutter test`), Firebase Auth & RTDB Emulator tests (`test/emulator/`), GitHub Actions (`.github/workflows/flutter.yml`, `fix-syterm.yml`, `android-release.yml`)

## Cấu trúc thư mục chính

```text
study-chat-app/
├── Nop_Bai_Mobile/                  # Báo cáo PDF, slide thuyết trình PDF & video demo
├── firebase/database.rules.json     # Bộ quy tắc bảo mật & chỉ mục Firebase RTDB
├── functions/                       # Cloud Functions xử lý nhắc hẹn & thông báo đẩy FCM
├── lib/
│   ├── main.dart                    # Điểm khởi chạy ứng dụng
│   ├── app/                         # AppShell, AppRouter, AppTheme, cấu hình phiên
│   ├── core/                        # Model/Contract chung, AppUpdater, Widget dùng chung
│   └── features/
│       ├── auth_contacts/           # Xác thực, hồ sơ, danh bạ & backend email/OTP
│       ├── realtime_chat/           # Chat 1–1/nhóm, ChatRest (.json), ChatCache, presence
│       └── study_community/         # Phòng học, thành viên, khám phá & cài đặt giao diện
├── test/                            # Kiểm thử Dart/Flutter & Firebase Emulator
└── docs/                            # Tài liệu đặc tả, schema, phân công & quy trình nhóm
```

## Tài liệu nộp bài & Bản cài đặt Android (APK)

- **Thư mục nộp bài ([`Nop_Bai_Mobile/`](Nop_Bai_Mobile/)):**
  - Báo cáo đồ án: [`Bao_Cao_Nhom_06_CLASSROOM REALTIME CHAT & DISCUSSION.pdf`](Nop_Bai_Mobile/Bao_Cao_Nhom_06_CLASSROOM%20REALTIME%20CHAT%20&%20DISCUSSION.pdf)
  - Slide thuyết trình: [`Thuyet_trinh_Nhom_06_CLASSROOM REALTIME CHAT & DISCUSSION.pdf`](Nop_Bai_Mobile/Thuyet_trinh_Nhom_06_CLASSROOM%20REALTIME%20CHAT%20&%20DISCUSSION.pdf)
  - Video demo ứng dụng: [`Demo_Study_Class.mp4`](Nop_Bai_Mobile/Demo_Study_Class.mp4)
- **Bản phát hành APK mới nhất (`v1.0.12`):** [Tải từ GitHub Releases](https://github.com/MingJien/study-chat-app-/releases/tag/v1.0.12)

## Tài khoản thử nghiệm ứng dụng

Có thể đăng nhập trực tiếp trên bản APK `v1.0.12` bằng 2 tài khoản dưới đây để kiểm thử chat 1–1 hai chiều, phòng thảo luận, bình chọn và trạng thái Online/Offline:

| STT | Email | Mật khẩu |
| --- | --- | --- |
| 1 | `huynhhieu@gmail.com` | `123456hieu` |
| 2 | `googloe123hieu@gmail.com` | `12345hieu` |

## Chạy và kiểm thử nhanh

```powershell
# Cài đặt thư viện & chạy kiểm tra mã nguồn
flutter pub get
dart format --output=none --set-exit-if-changed lib test
flutter analyze
flutter test

# Chạy trên điện thoại Android với cấu hình Firebase thật (tạo config/firebase.android.json từ file mẫu)
flutter run -d <device-id> --dart-define-from-file=config/firebase.android.json
```

Xem thêm chi tiết hợp đồng module tại [docs/module_contracts.md](docs/module_contracts.md), schema dữ liệu tại [docs/data_schema.md](docs/data_schema.md) và quy tắc bảo mật tại [docs/firebase_rules.md](docs/firebase_rules.md).

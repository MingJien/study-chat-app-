# Ghi chú tích hợp TV3

Chủ trì: TV3 Study Community và App UI. Mỗi người chỉ cập nhật thư mục ghi chú của mình để giảm đụng cùng file.

## Quy trình chuẩn TV3

- Sổ tay quy trình làm việc: [WORKFLOW.md](WORKFLOW.md) (kết hợp Superpowers với `docs/GIT_WORKFLOW.md`, `docs/FILE_OWNERSHIP.md` và CI).
- Thiết kế từng đợt: [specs/](specs/)
- Kế hoạch triển khai: [plans/](plans/)

## Tiến độ tổng hợp TV3

| Hạng mục | Nội dung | Trạng thái trên `tv3` | Phần còn lại / Phụ thuộc |
| --- | --- | --- | --- |
| **TV3-01** | `HomeScreen` | `[x]` Xong module + test | Nối vào `AppShell` (TV3-08), nhận profile TV1 & hội thoại TV2 thật |
| **TV3-02** | `CreateRoomScreen` | `[x]` Xong module + async remote gateway + test | Gắn adapter `FirebaseDatabase` ở nhánh tích hợp |
| **TV3-03** | `RoomsScreen` | `[x]` Xong module + stream sync + test | Gắn adapter `FirebaseDatabase` & Auth thật |
| **TV3-04** | `RoomDetailScreen` (tham gia/rời) | `[x]` Xong module + multi-path sync + test | Ghép `ChatScreen` TV2 & chạy Emulator |
| **TV3-05** | `RoomMembersScreen` | `[x]` Xong module + stream sync + test | Nối `ProfileScreen` TV1, DM TV2 & khai báo `assets/avatars/` ở PR tích hợp |
| **TV3-06** | Thông báo ghim (`roomNotices`) | `[x]` Xong module + member-scoped notice sync + test | Gắn `PinnedNoticeBanner` vào `ChatScreen` TV2 |
| **TV3-07** | Theme sáng/tối & `SettingsScreen` | `[x]` Xong module + lưu `shared_preferences` (nhánh `integration/tv3-app-shell`) | Kiểm chứng trên thiết bị Android thật khi có emulator |
| **TV3-08** | Điều hướng chung (`AppShell`, `AppRouter`, auth guard) | `[x]` Xong trên nhánh `integration/tv3-app-shell` | Nối Login/Register/Profile thật (TV1) và `ChatScreen`/Conversations thật (TV2) |
| **TV3-10** | Interface chuẩn, `RoomRemoteGateway` & Firebase Rules fragment | `[x]` Xong `StudyCommunityContract`, `RoomRemoteGateway` & `study_community.rules.json` | Gắn `FirebaseDatabaseRoomGateway` ở nhánh tích hợp & test với Emulator |
| **Nghiệm thu** | Tích hợp 3 module, T01–T24, APK | `[ ]` Chưa làm | Ghép TV1/TV2, chạy thử Android thật, T01–T24, quay minh chứng, APK & hỏi giảng viên REST API |

## Yêu cầu đang chờ

- **Assets avatar dựng sẵn (chờ PR tích hợp dùng chung):** Sau khi TV1 và TV3 thống nhất bộ file ảnh PNG avatar dùng chung, đề nghị khai báo `lib/features/study_community/assets/avatars/` (hoặc thư mục assets chung đã thống nhất) trong `pubspec.yaml` ở PR tích hợp riêng. Hiện tại `MemberAvatar` dùng `avatarId` với fallback an toàn theo màu/ký tự đại diện nên không sửa `pubspec.yaml` trên nhánh `tv3`.
- **Lưu lựa chọn Dark/Light Mode bền vững (`shared_preferences`):** Đã thêm `shared_preferences: ^2.5.6` vào `pubspec.yaml` và triển khai `SharedPreferencesThemeModeStore` trên nhánh tích hợp `integration/tv3-app-shell` (chờ merge PR tích hợp).

## Bàn giao

Ghi PR/Issue, chức năng hoàn thành, lệnh kiểm tra và kết quả thật, ảnh/video minh chứng, phần còn thiếu. Không ghi “đã kiểm tra” khi mới có khung.

### 24/11/2026 — Thiết lập quy trình chuẩn TV3 trên nhánh `tv3`
- **Phạm vi:** Đồng bộ nhánh `tv3` từ `origin/develop` (`3e8acb7`), cấu hình `.worktrees/` trong `.git/info/exclude` cục bộ và thiết lập tài liệu quy trình trong `docs/members/tv3/`. Chưa chuyển code tính năng từ `classroom_chat_tv3_preview`.
- **Kiểm chứng baseline đã chạy:**
  - `flutter pub get --enforce-lockfile`: thành công (exit code 0).
  - `dart format --output=none --set-exit-if-changed lib test`: `Formatted 13 files (0 changed)` (exit code 0).
  - `flutter analyze --no-pub`: `No issues found!` (exit code 0).
  - `flutter test --no-pub`: `test/app/app_smoke_test.dart` pass (`1 test passed`, 0 failures).
- **Chưa thực hiện:** Chuyển mã nguồn TV3-02/03/04 sang `lib/features/study_community/`, kiểm thử trên emulator/Firebase, `git push` lên remote.

### 24/11/2026 — Chuyển TV3-02/03/04 từ preview vào module `study_community`
- **Phạm vi:** Đưa mã nguồn tạo phòng (TV3-02), khám phá/tìm kiếm phòng (TV3-03), tham gia/rời phòng + callback mở thảo luận (TV3-04) và 21 test từ `classroom_chat_tv3_preview` sang `lib/features/study_community/{domain,data,presentation}/` và `test/study_community/`, giữ nguyên `community_placeholder.dart` cho `AppShell`.
- **Kiểm chứng đã chạy:**
  - `dart format --output=none --set-exit-if-changed lib/features/study_community test/study_community`: `Formatted 12 files (0 changed)` (exit code 0).
  - `flutter analyze --no-pub`: `No issues found!` (exit code 0).
  - `flutter test --no-pub`: `22 tests passed` (`1` test trong `test/app/app_smoke_test.dart` + `21` test trong `test/study_community/`, exit code 0).
- **Giới hạn hiện tại (chưa tích hợp):** Dữ liệu vẫn dùng bản mẫu trong bộ nhớ (`RoomRepository`, `createPreviewRoomRepository()`); chưa nối Firebase Realtime Database, Firebase Auth, Security Rules hay module TV1/TV2; `AppShell` vẫn giữ placeholder tới PR tích hợp riêng. Chưa kiểm thử lại trực tiếp trên emulator trong đợt chuyển đổi này.

### 24/11/2026 — TV3-05 `RoomMembersScreen`
- **Phạm vi:** Thêm `avatarId` vào `UserProfile`, typedef `OpenUserProfile` / `OpenDirectMessage`, `membersOf` / `watchRoomMembers` / `displayNameOf` / `avatarIdOf` trong `RoomRepository`, `MemberAvatar`, `RoomMembersScreen`, nối nút **Xem thành viên** trên `RoomDetailScreen` và truyền callback xuyên suốt từ `RoomsScreen` / `CreateRoomScreen`.
- **Kiểm chứng đã chạy:**
  - `dart format --output=none --set-exit-if-changed lib/features/study_community test/study_community`: `Formatted 15 files (0 changed)` (exit code 0).
  - `flutter analyze --no-pub`: `No issues found!` (exit code 0).
  - `flutter test --no-pub`: `30 tests passed` (`1` test trong `test/app/app_smoke_test.dart` + `29` tests trong `test/study_community/`, gồm 8 test mới ở `room_members_test.dart`, exit code 0).
- **Giới hạn hiện tại:** Dữ liệu vẫn dùng bản mẫu trong bộ nhớ (`RoomRepository`, `createPreviewRoomRepository()`); mở hồ sơ (TV1) và nhắn tin riêng (TV2) kết nối qua callback (`OpenUserProfile`, `OpenDirectMessage`) và hiển thị thông báo preview khi chưa ghép module thật. Chưa kiểm thử trực tiếp trên emulator trong đợt này.

### 24/11/2026 — TV3-06 Thông báo ghim
- **Phạm vi:** Thêm `RoomNotice` (tối đa 300 ký tự) và `RoomNoticeException`, hỗ trợ `initialNotices`, `pinnedNoticeOf`, `watchPinnedNotice`, `updatePinnedNotice` và `clearPinnedNotice` (chỉ `owner` được sửa/bỏ ghim) trong `RoomRepository`, dựng `PinnedNoticeBanner` dùng chung cho `RoomDetailScreen` và TV2 `ChatScreen`, cùng nút **Ghim thông báo** / **Sửa ghim** / **Bỏ ghim** cho chủ phòng.
- **Kiểm chứng đã chạy:**
  - `dart format --output=none --set-exit-if-changed lib/features/study_community test/study_community`: `Formatted 17 files (0 changed)` (exit code 0).
  - `flutter analyze --no-pub`: `No issues found!` (exit code 0).
  - `flutter test --no-pub`: `38 tests passed` (`1` test trong `test/app/app_smoke_test.dart` + `37` tests trong `test/study_community/`, gồm 8 test mới ở `pinned_notice_test.dart`, exit code 0).
- **Giới hạn hiện tại:** Dữ liệu ghim vẫn nằm trong bộ nhớ (`RoomRepository`, `createPreviewRoomRepository()`), chưa nối Firebase Realtime Database `/roomNotices/{roomId}` / Security Rules và chờ gắn `PinnedNoticeBanner` hoặc `watchPinnedNotice` vào `ChatScreen` TV2 khi tích hợp. Chưa kiểm thử trực tiếp trên emulator trong đợt này.

### 24/11/2026 — TV3-01 `HomeScreen` & TV3-07 Theme/`SettingsScreen`
- **Phạm vi:** Thêm `RecentConversationSummary` và `OpenConversationSummary` trong `domain/`, triển khai `ThemeModeStore`, `InMemoryThemeModeStore` và `ThemeController` trong `data/theme_controller.dart`, tạo `studyCommunityCardDecoration` (`BoxDecoration` dùng chung Light/Dark), `SettingsScreen` (chuyển Hệ thống/Sáng/Tối, đầu nối hồ sơ & đăng xuất TV1) và `HomeScreen` (lời chào sinh viên, lối tắt 4 khu vực, phòng đã tham gia + empty state, phòng mới/nổi bật, hội thoại gần đây từ TV2, trạng thái loading/error/retry).
- **Kiểm chứng đã chạy:**
  - `dart format --output=none --set-exit-if-changed lib/features/study_community test/study_community`: `Formatted 23 files (0 changed)` (exit code 0).
  - `flutter analyze --no-pub`: `No issues found!` (exit code 0).
  - `flutter test --no-pub`: `48 tests passed` (`1` test trong `test/app/app_smoke_test.dart` + `47` tests trong `test/study_community/`, gồm 10 test mới ở `theme_settings_test.dart` và `home_screen_test.dart`, exit code 0).
- **Giới hạn hiện tại:** `ThemeController` dùng `InMemoryThemeModeStore` trên nhánh `tv3` (chờ gắn `shared_preferences` ở PR TV3-08); `AppShell` / `AppRouter` (`lib/app/**`) chưa chỉnh trên `tv3` theo đúng quy ước phân quyền file; hội thoại gần đây và hồ sơ/đăng xuất nhận qua đầu nối TV1/TV2. Chưa kiểm thử trực tiếp trên emulator trong đợt này.

### 24/11/2026 — TV3-10 Contract & Firebase Rules fragment
- **Phạm vi:** Tạo interface `StudyCommunityContract` và `CreateRoomInput` trong `domain/study_community_contract.dart`, triển khai `watchRooms()`, `getRoom()`, `createRoomAsync()` trên `RoomRepository`, và bổ sung Security Rules fragment cho 3 node `/rooms`, `/roomMembers`, `/roomNotices` tại `lib/features/study_community/integration/study_community.rules.json`.
- **Kiểm chứng đã chạy:**
  - `dart format --output=none --set-exit-if-changed lib/features/study_community test/study_community`: `Formatted 25 files (0 changed)` (exit code 0).
  - `flutter analyze --no-pub`: `No issues found!` (exit code 0).
  - `flutter test --no-pub`: `50 tests passed` (`1` test trong `test/app/app_smoke_test.dart` + `49` tests trong `test/study_community/`, gồm 2 test mới ở `contract_test.dart`, exit code 0).
- **Giới hạn hiện tại:** `RoomRepository` vẫn lưu dữ liệu trong bộ nhớ; `study_community.rules.json` mới kiểm tra cú pháp JSON, chưa test chạy thực tế trên Firebase Emulator hay triển khai Firebase project chung. Chưa kiểm thử trên emulator Android thật (`flutter devices` hiện chỉ có Windows/Chrome/Edge).

### 24/11/2026 — TV3-08 `AppShell`, `AppRouter` & `shared_preferences` (nhánh `integration/tv3-app-shell`)
- **Phạm vi:** Thêm `shared_preferences: ^2.5.6` vào `pubspec.yaml` và triển khai `SharedPreferencesThemeModeStore`, thêm `AppRoutes` + tham số có kiểu (`RoomDetailRouteArgs`, `ProfileRouteArgs`, `ChatRouteArgs`) trong `lib/core/navigation/app_route_args.dart`, tạo `AppSessionController`, cập nhật `AppTheme`, `AppShell` (nối `HomeScreen` và `RoomsScreen` thật), `AppRouter` (10 route + auth guard + điều hướng đăng xuất về `/login`), `StudyChatApp`, và sửa `RoomsScreen.initState()` tránh gọi `loadRooms()` đồng thời khi gắn trong `IndexedStack`.
- **Kiểm chứng đã chạy:**
  - `flutter pub get --enforce-lockfile`: thành công (exit code 0).
  - `dart format --output=none --set-exit-if-changed lib test`: `Formatted 40 files (0 changed)` (exit code 0).
  - `flutter analyze --no-pub`: `No issues found!` (exit code 0).
  - `flutter test --no-pub`: `53 tests passed` (`4` tests ở `test/app/` + `49` tests ở `test/study_community/`, exit code 0).
- **Giới hạn hiện tại:** `/login`, `/register`, `/profile`, `/chats`, `/chat`, `/contacts` dùng màn hình/placeholder preview chờ nối TV1 (Auth/Profile/Contacts) và TV2 (Chat/Conversations); `RoomRepository` vẫn là bộ nhớ; chưa kiểm thử trực tiếp trên Android emulator thật.

### 30/11/2026 — Tầng `RoomRemoteGateway`, đồng bộ RTDB & chuẩn hóa Rules tương thích TV2
- **Phạm vi:** Thêm `RoomRemoteGateway` thuần Dart + bộ hàm parse dữ liệu RTDB (`room_remote_gateway.dart`), mở rộng `RoomRepository` hỗ trợ đồng bộ realtime (`rooms`, `profiles`, `roomMembers/{roomId}`, `roomNotices/{roomId}` chỉ cho thành viên/chủ phòng), ghi nguyên tử multi-location kèm `{'.sv': 'timestamp'}` và cô lập phiên `setActiveUser`, chuyển `CreateRoomScreen` sang gọi `createRoomAsync` có phục hồi trạng thái khi lỗi mạng, chuẩn hóa `study_community.rules.json` tương thích với `origin/tv2` (multi-path `newData.parent()...`, tiền tố `room_`, `now`, đọc tập hợp `/rooms` & `/roomMembers`, xóa ghim `!newData.exists()`) và bổ sung mẫu adapter `FirebaseDatabaseRoomGateway` trong `integration/README.md`.
- **Kiểm chứng đã chạy:**
  - `dart format --output=none --set-exit-if-changed lib/features/study_community test/study_community`: `0 changed` (exit code 0).
  - `flutter analyze --no-pub`: `No issues found!` (exit code 0).
  - `flutter test --no-pub`: `61 tests passed` (`1` test ở `test/app/app_smoke_test.dart` + `60` tests ở `test/study_community/`, gồm 10 test mới ở `room_remote_gateway_test.dart` và 1 widget test lỗi mạng ở `create_room_test.dart`, exit code 0).
- **Giới hạn hiện tại:** Chưa thêm trực tiếp `firebase_database` vào `pubspec.yaml` trên nhánh `tv3` theo đúng quy ước sở hữu file; adapter `FirebaseDatabaseRoomGateway` sẽ được gắn trên nhánh tích hợp chung cùng `origin/tv2` và `origin/tv1`.

### 01/12/2026 — Ghép tích hợp TV3 + TV2 & Firebase Emulator (nhánh `integration/tv3-tv2-firebase`)
- **Phạm vi:** Hợp nhất `tv3` (`bf13c35`), `integration/tv3-app-shell` (`5fec8c3`) và `origin/tv2` (`1c640df`) lên nhánh `integration/tv3-tv2-firebase`; triển khai `FirebaseDatabaseRoomGateway` nối thật `RoomRepository` với Firebase RTDB; hợp nhất `AppTheme`, `AppRouter`, `AppShell` và `StudyChatApp` (Tab 0 `HomeScreen` nhận `recentConversations` từ `ChatRepository.watchConversations`, Tab 1 `RoomsScreen`/`CreateRoomScreen`/`RoomDetailScreen`/`RoomMembersScreen` mở thật `ChatScreen` nhóm & 1-1 của TV2, Tab 2 `ConversationsScreen` TV2, Tab 3 `Bạn học` + `SessionForm`/`PublicProfile` tạm từ TV2 chờ TV1, Tab 4 `SettingsScreen` + `ThemeController` lưu `shared_preferences`); hợp nhất `firebase/database.rules.json` và mở rộng test Emulator `test/emulator/chat.test.mjs`.
- **Kiểm chứng đã chạy:**
  - `flutter pub get --enforce-lockfile`: thành công (exit code 0).
  - `dart format --output=none --set-exit-if-changed lib test`: `Formatted 66 files (0 changed)` (exit code 0).
  - `flutter analyze --no-pub`: `No issues found!` (exit code 0).
  - `flutter test --no-pub`: `74 tests passed` (gồm `test/app/`, `test/study_community/` và `test/realtime_chat/`, exit code 0).
  - `npx --yes firebase-tools@15.37.0 emulators:exec --only auth,database --project demo-classroom-tv2 "node --test test/emulator/chat.test.mjs"`: `10 tests passed, 0 failed` (xác nhận đọc `/roomMembers/{roomId}`, ghi atomic `/rooms` + `/roomMembers`, ghim và chủ phòng bỏ ghim `/roomNotices/{roomId}`, exit code 0).
- **Giới hạn hiện tại:** Đăng nhập/Đăng ký (`SessionForm`), danh bạ `Bạn học` (`ChatDirectory`), và `PublicProfile` vẫn dùng bản tạm từ `origin/tv2` do `origin/tv1` chưa đẩy module `auth_contacts`.

### 01/12/2026 (đợt 2) — Đồng bộ cập nhật mới nhất từ `origin/tv2` (`c4e8da3`)
- **Phạm vi:** Gộp thêm các cải tiến mới từ `origin/tv2` (`1c640df..c4e8da3`) vào `integration/sync-tv2-latest` xuất phát từ `origin/develop`: tìm kiếm & điều hướng tin nhắn trong chat (`chat_navigation.dart`), `chat_composer.dart`, `message_actions.dart`, 12 ảnh reaction trong `assets/reactions/`, `profile_editor.dart`, nâng cấp `ContactsPage` + `inviteUid` (nối Tab 3 `Bạn học` và nút badge lời mời kết bạn trong `AppShell`), cùng bộ Rules mở rộng (`profilePhotos`, `chatPrefs/marked`, `messages` query `kind`/`limitToFirst`, 12 reaction).
- **Kiểm chứng đã chạy:**
  - `flutter pub get --enforce-lockfile`: thành công (exit code 0).
  - `dart format --output=none --set-exit-if-changed lib test`: `Formatted 70 files (0 changed)` (exit code 0).
  - `flutter analyze --no-pub`: `No issues found!` (exit code 0).
  - `flutter test --no-pub`: `74 tests passed` (exit code 0).
  - `npx --yes firebase-tools@15.37.0 emulators:exec --only auth,database --project demo-classroom-tv2 "node --test test/emulator/chat.test.mjs"`: `10 tests passed, 0 failed` (exit code 0).

### 01/12/2026 (đợt 3) — Đồng bộ bảng tin nhóm, bình chọn, nhắc hẹn & phân quyền thành viên từ `origin/tv2` (`2a64bc5`)
- **Phạm vi:** Gộp thêm 8 commit mới nhất của `origin/tv2` (`c4e8da3..2a64bc5`) vào `integration/sync-tv2-group-tools` xuất phát từ `origin/develop` (`3ad94b5`): bảng tin nhóm (`roomNotes`), bình chọn (`roomPolls`, `roomVotes`), nhắc hẹn (`roomReminders`, `chatReminders`, `ChatReminder` trong `StudyChatApp`), vai trò phó nhóm (`deputy`), chuyển quyền trưởng nhóm (`rooms/$roomId/ownerId`), lời mời vào nhóm (`/join-room` + `JoinRoomPage` + `?joinRoom=`) và quy tắc sticker (`stickers`). Đồng thời cập nhật `RoomRemoteGateway`, `FirebaseDatabaseRoomGateway` và `RoomRepository` đọc `roomMembers/$roomId/$uid` theo phạm vi thành viên để khớp quy tắc `.read` mới trên `roomMembers/$roomId` và hỗ trợ parse `'deputy'`.
- **Kiểm chứng đã chạy:**
  - `flutter pub get --enforce-lockfile`: thành công (exit code 0).
  - `dart format --output=none --set-exit-if-changed lib test`: `Formatted 76 files (0 changed)` (exit code 0).
  - `flutter analyze --no-pub`: `No issues found!` (exit code 0).
  - `flutter test --no-pub`: `76 tests passed` (exit code 0).
  - `npx --yes firebase-tools@15.37.0 emulators:exec --only auth,database --project demo-classroom-tv2 "node --test test/emulator/chat.test.mjs"`: `11 tests passed, 0 failed` (exit code 0).


### Cập nhật UI Redesign (03/12/2026)
- **Light Mode (Pinterest Mẫu 1 + Mẫu 2):** Nền `#F7F8FA`, thẻ phòng học `20px` bo góc với viền mảnh `#E5E9F0`, mã màu + icon theo môn học (`SubjectPalette`), dải avatar xếp chồng (`RoomAvatarStack`), và thanh điều hướng đáy dạng viên nang nổi (`_FloatingCapsuleNavBar`).
- **Dark Mode (Pinterest Mẫu 5 — RelayDM):** Nền tối sâu `#0B0D0C`, thẻ `#151917` viền `1px` `#2A2F2C` sắc nét không đổ bóng đục, màu nhấn lime `#A3E635` tương phản cao.
- **NativeCook micro-patterns:** Hàng 3 ô KPI Bento (`Đang học`, `Tổng phòng`, `Gần đây`) trên `HomeScreen`, thanh pill lọc `Tất cả / Của tôi / Chưa vào` trên `RoomsScreen`, thẻ xem trước `Sáng / Tối` trực quan trên `SettingsScreen`, dùng chuyển động mượt `200ms` (`Cubic(0.23, 1, 0.32, 1)`).

### 04/12/2026 — Tích hợp TV1 cục bộ (chưa commit/push)
- Nguồn: `origin/tv1` commit `fde9343` của Phạm Văn Tú. Ghép `auth_contacts` vào live Firebase qua `AuthContactsGate`, repository chung và navigator tách theo UID; bản preview TV3 giữ nguyên.
- Tab Bạn học tách **Danh bạ đã lưu** (`/userContacts/{uid}/{peer}` của TV1) khỏi **Bạn bè và lời mời** (`/contacts/{uid}/{peer}` của TV2). Lưu danh bạ không cấp quyền chat; mở chat từ hồ sơ kiểm tra quan hệ `friends` và backend TV2 vẫn kiểm soát quyền. Hồ sơ TV1 có edit/QR/account security; Settings/theme giữ nguyên.
- Rules chung chỉ thêm index `profiles.displayName,email` và node `userContacts` riêng tư; giữ nguyên permissions chat/rooms, hồ sơ và ảnh legacy. Cập nhật hồ sơ TV1 dùng patch trường con để không xóa `description` và các trường cũ; avatar legacy giữ nguyên nếu chưa đổi.
- Tùy chọn `--dart-define=TV1_EMAIL_API_URL=https://...` cho backend email riêng; chỉ chấp nhận HTTP local (`localhost`, `127.0.0.1`, `10.0.2.2`) khi `FIREBASE_EMULATOR=true`. Chưa có backend SMTP trong app này: đăng ký xác nhận, OTP và quên mật khẩu sẽ báo chưa cấu hình, không bỏ qua xác minh. Đăng nhập mật khẩu tài khoản đã có vẫn dùng Firebase Auth.
- `flutter pub get --offline`: thành công sau khi người dùng tải gói mới qua Android Studio. `node --test test/emulator/tv1_rules_structure.test.mjs`: 2 structural tests đạt; đây **không** phải kiểm thử runtime Firebase Rules. Flutter tests trong phiên công cụ bị WebSocket localhost 403 trước khi chạy suite; cần chạy trên terminal Android Studio: `flutter test --no-pub` và kiểm thử emulator Auth/RTDB khi môi trường sẵn sàng. Rules chưa deploy; Firebase trong repo mặc định dùng emulator `demo-classroom-tv2`, chưa có production config.
- Rà soát bổ sung: tab Cá nhân mở trực tiếp hồ sơ TV1 và có nút Cài đặt; đăng xuất từ hồ sơ gọi callback tầng app để dọn presence TV2 trước khi Firebase Auth đăng xuất. Khi chưa cấu hình backend email, màn Login hiện thông báo rõ, chặn đường đăng ký và ẩn OTP/quên mật khẩu; không giả tạo tài khoản.
- `flutter analyze --no-pub`: `No issues found!`; `node --check test/emulator/chat.test.mjs`: cú pháp hợp lệ; `git diff --check`: sạch. `flutter build web --no-pub`: đã build thành công trước phần sửa sau review, chạy lại để xác minh bản cuối. Đã thêm ca kiểm thử emulator thật cho danh bạ/legacy profile vào `test/emulator/chat.test.mjs`, nhưng chưa chạy runtime emulator trong phiên này (không có Firebase CLI sẵn trên PATH); không xem 2 structural tests là bằng chứng quyền RTDB runtime.
- Sau review: `flutter build web --no-pub` chạy lại thành công (Wasm dry-run đạt; có cảnh báo font Cupertino không chặn build). Đăng xuất được gom cùng một Future để tránh hai thao tác đồng thời bỏ qua dọn presence; kiểm tra analyzer lại sau chỉnh sửa nhỏ này. Chưa chạy Flutter unit/widget tests hay Firebase emulator test thành công trong phiên công cụ; người dùng cần chạy test trên Android Studio.
- Xác minh cuối sau chỉnh sửa: `dart format --output=none --set-exit-if-changed lib test` → 100 file, 0 changed; `flutter analyze --no-pub` → No issues found; `node --check test/emulator/chat.test.mjs` → hợp lệ; `node --test test/emulator/tv1_rules_structure.test.mjs` → 2/2 đạt; `git diff --check` → sạch; `flutter build web --no-pub` → built `build/web` thành công. Flutter unit/widget tests và emulator runtime tests vẫn cần chạy trên máy/terminal người dùng.
- 20:29 — Sau khi người dùng chạy full suite: 248 test đạt, 2 file load lỗi; nguyên nhân gốc là test tích hợp mới `test/app/tv1_auth_navigation_test.dart` import TV1 qua `package:` còn fakes TV1 dùng relative `lib/`, tạo hai định danh Dart type khác nhau. Đã chuẩn hóa 7 file test TV1 dùng package URI và kiểm tra `flutter analyze --no-pub` sạch. `app_navigation_theme_test.dart` người dùng chạy riêng 3/3 đạt; lỗi compiler file đó trong full run là hệ quả khi file TV1 lỗi. Từ phiên công cụ chạy targeted test vẫn WebSocket localhost403 trước khi suite load, nên người dùng cần chạy lại `flutter test --no-pub` trên terminal Android Studio để xác nhận thực tế.

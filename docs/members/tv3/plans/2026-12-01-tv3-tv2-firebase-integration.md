# Kế hoạch triển khai: Ghép tích hợp TV3 + TV2 & Firebase Emulator

**Goal:** Hợp nhất `tv3`, `integration/tv3-app-shell` và `origin/tv2` trên nhánh `integration/tv3-tv2-firebase`, gắn `FirebaseDatabaseRoomGateway`, nối đầy đủ `HomeScreen`/`RoomsScreen`/`RoomMembersScreen`/`SettingsScreen` với `ChatRepository`/`ChatScreen`, hợp nhất Security Rules và kiểm chứng toàn bộ bằng `flutter test` và Firebase Emulator.

**Spec:** [2026-12-01-tv3-tv2-firebase-integration-design.md](../specs/2026-12-01-tv3-tv2-firebase-integration-design.md)

## Tasks

- [x] **Step 1:** Tạo nhánh `integration/tv3-tv2-firebase`, merge `tv3` (`bf13c35`) và bắt đầu merge `origin/tv2` (`1c640df`) kèm `flutter pub get --enforce-lockfile`.
- [x] **Step 2:** Lưu tài liệu thiết kế và kế hoạch tích hợp trong `docs/members/tv3/`.
- [x] **Step 3:** Tạo `FirebaseDatabaseRoomGateway` trong `lib/features/study_community/integration/firebase_database_room_gateway.dart` và export qua `study_community.dart`.
- [x] **Step 4:** Viết unit/widget test TDD cho cầu nối `resolveChatArgsForTv2`, `resolveProfileUid`, `mapChatSummariesToRecentConversations` (`test/app/tv3_tv2_integration_test.dart`), hợp nhất `app_theme.dart`, `app_router.dart`, `app_shell.dart`, `app.dart`, `test/app/app_smoke_test.dart`.
- [x] **Step 5:** Hợp nhất `firebase/database.rules.json` và bổ sung test đọc `roomMembers` + chủ phòng xóa `roomNotices` vào `test/emulator/chat.test.mjs`.
- [x] **Step 6:** Cập nhật `docs/members/tv3/README.md`, chạy `dart format`, `flutter analyze --no-pub`, `flutter test --no-pub`, chạy Firebase Emulator test `node --test test/emulator/chat.test.mjs`, commit và push `integration/tv3-tv2-firebase`.

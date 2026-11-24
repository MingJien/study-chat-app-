# TV3-08 (`AppShell`, `AppRouter`, Auth Guard & `shared_preferences`) — Kế hoạch

> **For agentic workers:** Triển khai trên nhánh `integration/tv3-app-shell`, chạy đủ bộ kiểm tra CI (`dart format`, `flutter analyze`, `flutter test`) trước khi commit cục bộ.

**Goal:** Nối `HomeScreen`, `RoomsScreen`, `SettingsScreen`, `ThemeController` (lưu `shared_preferences`) và `AppRouter` (10 route + auth guard + tham số thống nhất) vào `lib/app/` và `lib/core/navigation/`.

**Architecture:** `StudyChatApp` giữ `RoomRepository`, `ThemeController` (`SharedPreferencesThemeModeStore`) và `AppSessionController`; `AppRouter.onGenerateRoute` bảo vệ route theo trạng thái phiên; `AppShell` hiển thị `HomeScreen` và `RoomsScreen` thật cùng placeholder TV1/TV2.

**Tech Stack:** Flutter 3.47.7, Dart 3.13.5, `shared_preferences`.

**Spec:** [2026-11-24-tv3-08-app-shell-router-design.md](../specs/2026-11-24-tv3-08-app-shell-router-design.md)

## Global Constraints

- Làm việc trên nhánh `integration/tv3-app-shell`, không sửa nhánh `tv3`.
- Không sửa `lib/features/auth_contacts/**` và `lib/features/realtime_chat/**`.
- Giữ nguyên 49 test trong `test/study_community/`.
- Chỉ commit cục bộ trên `integration/tv3-app-shell` (không tự `git push`).

---

### Task 1: Tạo nhánh `integration/tv3-app-shell` và thêm `shared_preferences`
- [x] `git switch -c integration/tv3-app-shell`.
- [x] `flutter pub add shared_preferences` và `flutter pub get --enforce-lockfile`.

### Task 2: Lưu design doc & plan trong `docs/members/tv3/`
- [x] Tạo `specs/2026-11-24-tv3-08-app-shell-router-design.md` và `plans/2026-11-24-tv3-08-app-shell-router.md`.

### Task 3: Định nghĩa tham số route trong `lib/core/navigation/`
- [x] Tạo `lib/core/navigation/app_route_args.dart` với `AppRoutes`, `RoomDetailRouteArgs`, `ProfileRouteArgs`, `ChatRouteType`, `ChatRouteArgs`.

### Task 4: Triển khai tầng `lib/app/`
- [x] Tạo `SharedPreferencesThemeModeStore` và `AppSessionController`.
- [x] Cập nhật `AppTheme`, `AppShell`, `AppRouter`, `StudyChatApp`.

### Task 5: Cập nhật & viết test ở `test/app/`
- [x] Cập nhật `test/app/app_smoke_test.dart` và tạo `test/app/app_navigation_theme_test.dart`.

### Task 6: Kiểm chứng CI, cập nhật `README.md` và commit cục bộ
- [x] Chạy `dart format`, `flutter analyze --no-pub`, `flutter test --no-pub`.
- [x] Cập nhật `docs/members/tv3/README.md`, đánh dấu hoàn tất plan và commit cục bộ lên `integration/tv3-app-shell`.

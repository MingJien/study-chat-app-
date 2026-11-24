# Thiết kế: TV3-08 (`AppShell`, `AppRouter`, Auth Guard & Lưu Theme bền vững)

Ngày: 24/11/2026  
Nhánh tích hợp: `integration/tv3-app-shell` (tạo từ `tv3` commit `62ea358`)

## 1. Mục tiêu và phạm vi

- Gắn các màn hình thật của TV3 (`HomeScreen`, `RoomsScreen`, `SettingsScreen`) vào khung ứng dụng chung `lib/app/` mà không đụng code nội bộ của TV1/TV2.
- Thêm `shared_preferences` vào `pubspec.yaml` và triển khai `SharedPreferencesThemeModeStore` để lưu chế độ Sáng/Tối bền vững khi tắt/mở lại ứng dụng (**T20**, **T22**).
- Định nghĩa bộ route chuẩn (10 route + `/`) và tham số có kiểu trong `lib/core/navigation/app_route_args.dart`.
- Dựng `AppRouter` với auth guard chặn truy cập route bảo vệ khi chưa đăng nhập và tự chuyển về `/login` khi đăng xuất.

### Ràng buộc phạm vi
- Chỉ làm trên nhánh `integration/tv3-app-shell` (giữ nhánh `tv3` sạch cho PR #1).
- Không sửa `lib/features/auth_contacts/**`, `lib/features/realtime_chat/**`, hoặc xóa `community_placeholder.dart`.
- Giữ toàn bộ 49 test trong `test/study_community/` pass nguyên vẹn.

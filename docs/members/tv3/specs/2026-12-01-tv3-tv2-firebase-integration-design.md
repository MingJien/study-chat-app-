# Thiết kế: Ghép tích hợp TV3 (`study_community` + `AppShell`) với TV2 (`realtime_chat` + Firebase Auth/RTDB)

Ngày: 01/12/2026  
Nhánh làm việc: `integration/tv3-tv2-firebase`

## 1. Mục tiêu và phạm vi

- Tạo nhánh tích hợp chung `integration/tv3-tv2-firebase` hợp nhất toàn bộ đóng góp của **TV3** (`tv3` + `integration/tv3-app-shell`) và **TV2** (`origin/tv2`) trong lúc chờ TV1 đẩy module `auth_contacts`.
- **Phân công màn hình trong bản tích hợp:**
  - **Tab 0 (`Trang chủ`):** `HomeScreen` của TV3 đọc dữ liệu phòng/thành viên/thông báo ghim từ Firebase RTDB qua `FirebaseDatabaseRoomGateway` và nhận danh sách **Hội thoại gần đây** trực tiếp từ `ChatRepository.watchConversations(uid)`.
  - **Tab 1 (`Phòng học`):** Toàn bộ luồng `RoomsScreen` → `CreateRoomScreen` → `RoomDetailScreen` → `RoomMembersScreen` + `PinnedNoticeBanner` của TV3; nút **Vào thảo luận** mở `ChatScreen` nhóm của TV2 (`ChatArgs.room(roomId)`), nút **Nhắn tin** ở danh sách thành viên mở chat 1-1 của TV2 (`ChatArgs.direct(peerUid)`).
  - **Tab 2 (`Tin nhắn`):** `ConversationsScreen` + `ChatScreen` của TV2 kèm thanh thông báo offline, tin nhắn mới và nút **Câu mình đang theo dõi**.
  - **Tab 3 (`Bạn học`) & Auth/Hồ sơ (tạm từ `origin/tv2` chờ TV1):** Giữ tạm `SessionForm` (đăng nhập/đăng ký + 3 tài khoản demo Minh An / Hải Bình / Lan Chi), `ChatDirectory(repo, rooms: false)` và `PublicProfile`.
  - **Tab 4 (`Cá nhân`):** `SettingsScreen` của TV3 dùng chung `ThemeController` (`SharedPreferencesThemeModeStore`), nút mở hồ sơ cá nhân và đăng xuất sạch (`roomRepository.setActiveUser(null)` + `await chatRepository.close()` + `await auth.signOut()`).
- **Tương thích kiểm thử widget (`const StudyChatApp()`):** Khi không truyền `auth`/`db`/`endpoint`, ứng dụng chạy ở chế độ preview trong bộ nhớ để các widget test trong `test/app/` chạy độc lập không cần Emulator.

## 2. Cầu nối tham số và dữ liệu (`lib/app/`)

- `resolveChatArgsForTv2(Object? args, {required String currentUserId, Map<String, ChatSummary> knownSummaries})`:
  - Chuyển đổi liền mạch `ChatArgs` của TV2 và `ChatRouteArgs` của TV3 (`direct`, `group`, `existing` gồm cả giải mã `dm_<idA>|<idB>` với `%7C`/`%25` sang `peerUid` khi không có sẵn `ChatSummary`).
- `resolveProfileUid(Object? args, {required String fallbackUid})`:
  - Chấp nhận cả `ProfileRouteArgs` của TV3 lẫn `String` UID trực tiếp của TV2.
- `mapChatSummariesToRecentConversations(List<ChatSummary> summaries, {int limit = 5})`:
  - Lọc bỏ hội thoại lưu trữ (`archived`), sắp xếp giảm dần theo `time`, giới hạn 5 mục và ánh xạ sang `RecentConversationSummary` cho `HomeScreen`.

## 3. Hợp nhất Firebase Security Rules (`firebase/database.rules.json`)

- Mở quyền `.read: "auth != null"` cho node `/roomMembers` và `/roomMembers/$roomId` để `RoomRepository` đọc danh sách thành viên và đếm số lượng thành viên.
- Dùng `newData.parent().parent().parent().child('rooms').child($roomId)` ở `/roomMembers/$roomId/$uid` để cho phép ghi nguyên tử multi-location khi tạo phòng, và thêm `!newData.exists()` trên `/roomNotices/$cid` để chủ phòng bỏ ghim thông báo.

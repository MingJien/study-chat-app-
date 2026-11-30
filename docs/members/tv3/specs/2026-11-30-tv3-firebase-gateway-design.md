# Thiết kế: Tầng `RoomRemoteGateway` & đồng bộ Firebase Realtime Database cho TV3

Ngày: 30/11/2026  
Nhánh làm việc: `tv3` (cập nhật vào PR #1 `tv3 → develop`)

## 1. Bối cảnh và mục tiêu (Intent & Why)

- Toàn bộ giao diện và nghiệp vụ trong bộ nhớ của TV3 (`TV3-01` → `TV3-07`, `TV3-10`) đã hoàn tất trên nhánh `tv3` và mở sẵn PR #1 (`tv3 → develop`, CI xanh).
- Tuy nhiên `RoomRepository` hiện chỉ lưu trong RAM, còn `CreateRoomScreen` đang gọi đồng bộ `createRoom(...)`. Trong khi đó `origin/tv2` đã đẩy lên nhánh của họ cấu trúc Firebase Realtime Database và Emulator dùng trực tiếp các node `/rooms`, `/roomMembers`, `/roomNotices`, `/profiles`.
- Nhánh `tv3` theo quy ước `WORKFLOW.md` và `FILE_OWNERSHIP.md` **không được sửa `pubspec.yaml`** (nơi hiện chưa khai báo `firebase_core` / `firebase_database`).
- Vì vậy, thiết kế này bổ sung tầng cổng dữ liệu từ xa thuần Dart (`RoomRemoteGateway`) ngay trong `lib/features/study_community/data/`, nối trực tiếp vào `RoomRepository`, chuyển `CreateRoomScreen` sang luồng bất đồng bộ an toàn và chuẩn hóa `study_community.rules.json` khớp với định dạng dữ liệu thực tế của nhóm. Khi ghép ở nhánh tích hợp có `firebase_database`, chỉ cần viết một adapter mỏng (~70 dòng) thực thi `RoomRemoteGateway`.

### Goals (Mục tiêu cần đạt)
1. Định nghĩa `RoomRemoteGateway` thuần Dart phản ánh đúng thao tác của Firebase Realtime Database: lắng nghe stream theo đường dẫn (`rooms`, `roomMembers/{roomId}`, `roomNotices/{roomId}`, `profiles`), sinh `roomId` có tiền tố `room_`, hằng số `serverTimestamp` (`{'.sv': 'timestamp'}`) và ghi atomic multi-path (`updateMultiPath`).
2. Mở rộng `RoomRepository` để hoạt động ở **2 chế độ tương thích ngược**:
   - **Chế độ in-memory mặc định** (`remoteGateway == null`): giữ nguyên 100% hành vi và toàn bộ 50 test hiện có.
   - **Chế độ nối remote** (`remoteGateway != null`): đồng bộ realtime danh sách phòng, thành viên từng phòng, hồ sơ người dùng và thông báo ghim (chỉ đăng ký đọc `roomNotices/{roomId}` khi `activeUserId` là thành viên/chủ phòng, tự hủy khi rời phòng hoặc đổi phiên đăng nhập).
3. Chuyển `CreateRoomScreen` sang gọi `await repository.createRoomAsync(...)` có xử lý lỗi mạng/quyền ghi (hiện `SnackBar` và mở khóa lại nút `Tạo phòng` khi thất bại).
4. Chuẩn hóa `study_community.rules.json` để hỗ trợ đọc danh sách `/rooms`, đọc danh sách thành viên `/roomMembers/{roomId}`, kiểm tra tiền tố `room_`, `ServerValue.timestamp` (`now`) và cho phép chủ phòng xóa thông báo ghim (`!newData.exists()`).
5. Bổ sung bộ test TDD với `FakeRoomRemoteGateway` kiểm chứng đầy đủ luồng tạo phòng, tham gia/rời phòng, ghim/bỏ ghim, thu hồi listener khi rời phòng/đăng xuất và xử lý lỗi mạng trên UI.

### Non-goals & Anti-goals
- **Không** thêm `firebase_core` hoặc `firebase_database` vào `pubspec.yaml` trên nhánh `tv3`.
- **Không** sửa bất kỳ file nào ngoài `lib/features/study_community/**`, `test/study_community/**`, `docs/members/tv3/**`.
- **Không** đăng ký đọc toàn cục `/roomNotices` ở cấp gốc (sẽ bị lỗi `permission-denied` theo Security Rules vì chỉ thành viên từng phòng mới được đọc `/roomNotices/{roomId}`).
- **Không** để lọt subscription rò rỉ khi phòng bị xóa, người dùng rời phòng, đổi `activeUserId` hoặc `dispose()` repository.

---

## 2. Ràng buộc (Constraints)

- Phạm vi file hợp lệ trên `tv3`: `lib/features/study_community/**`, `test/study_community/**`, `docs/members/tv3/**`.
- Mọi kiểm tra CI bắt buộc phải xanh:
  - `dart format --output=none --set-exit-if-changed lib/features/study_community test/study_community`
  - `flutter analyze --no-pub`
  - `flutter test --no-pub`
- Định dạng bản ghi JSON trên Realtime Database (khớp `docs/data_schema.md` và `origin/tv2`):
  - `/rooms/{roomId}`: `{"roomId": String, "roomName": String, "subject": String, "description": String, "ownerId": String, "createdAt": int | {".sv": "timestamp"}}` (`roomId` bắt đầu bằng `"room_"`).
  - `/roomMembers/{roomId}/{uid}`: `{"uid": String, "role": "owner" | "member"}` (xóa thành viên = ghi `null`).
  - `/roomNotices/{roomId}`: `{"roomId": String, "content": String, "updatedBy": String, "updatedAt": int | {".sv": "timestamp"}}` (bỏ ghim = ghi `null`).
  - `/profiles/{uid}`: đọc `uid`, `displayName`, `avatarId` (fallback `'avatar_default'` khi thiếu/rỗng).

---

## 3. Các phương án đã cân nhắc (Approaches)

1. **Phương án A (Đã chọn) — `RoomRemoteGateway` thuần Dart trên `tv3` + adapter `FirebaseDatabase` mỏng ở nhánh tích hợp:**
   - *Ưu điểm:* Tuân thủ tuyệt đối quyền sửa file của nhánh `tv3`, không đụng `pubspec.yaml`, kiểm thử TDD 100% kịch bản realtime/multi-path/error ngay trong `flutter test` mà không phụ thuộc Emulator, cập nhật thẳng vào PR #1. Adapter thật ở nhánh tích hợp chỉ cần bọc `FirebaseDatabase.instance` trong ~70 dòng.
   - *Đánh đổi:* Có thêm 1 interface `RoomRemoteGateway` và parser Map JSON trong `data/`.
2. **Phương án B — Viết trực tiếp với `firebase_database` trên nhánh `integration/tv3-firebase`:**
   - *Ưu điểm:* Bớt 1 lớp trung gian.
   - *Nhược điểm (lý do loại):* Phải sửa `pubspec.yaml`/`pubspec.lock` (dễ xung đột với `origin/tv2`), không đưa được logic đồng bộ vào PR module `tv3`, khó unit-test thuần Dart.

---

## 4. Thiết kế chi tiết

### 4.1. `lib/features/study_community/data/room_remote_gateway.dart`
- Hằng số `kServerTimestampPlaceholder = <String, String>{'.sv': 'timestamp'}` (trùng khớp giá trị `ServerValue.timestamp` của `firebase_database` và REST API).
- Interface `RoomRemoteGateway`:
  - `Object get serverTimestamp => kServerTimestampPlaceholder;`
  - `String generateRoomId();` — trả về ID mới có tiền tố `'room_'`.
  - `Stream<Map<String, Object?>> watchRoomsMap();` — phát snapshot Map con của `/rooms` (`{}` khi trống).
  - `Stream<Map<String, Object?>> watchRoomMembersMap(String roomId);` — phát snapshot Map con của `/roomMembers/{roomId}` (`{}` khi trống).
  - `Stream<Map<String, Object?>?> watchRoomNoticeMap(String roomId);` — phát Map dữ liệu của `/roomNotices/{roomId}`, hoặc `null` khi chưa có/đã bỏ ghim.
  - `Stream<Map<String, Object?>> watchProfilesMap();` — phát snapshot Map con của `/profiles` (`{}` khi trống).
  - `Future<void> updateMultiPath(Map<String, Object?> updates);` — cập nhật nguyên tử nhiều đường dẫn tính từ gốc DB (giá trị `null` nghĩa là xóa node tại đường dẫn đó).
- Các hàm parse/serialize thuần khiết (dùng lại được cho cả repository và adapter tích hợp):
  - `StudyRoom? parseStudyRoomMap(String key, Object? raw)`
  - `RoomMember? parseRoomMemberMap(String key, Object? raw)`
  - `RoomNotice? parseRoomNoticeMap(String roomId, Object? raw)`
  - `UserProfile? parseUserProfileMap(String key, Object? raw)`
  - Chuyển đổi `createdAt` / `updatedAt` từ `int` hoặc `num` (epoch milliseconds UTC) sang `DateTime.fromMillisecondsSinceEpoch(..., isUtc: true)`; nếu bản ghi vừa ghi local chưa có số thực thì fallback `DateTime.fromMillisecondsSinceEpoch(0, isUtc: true)`.

### 4.2. Đồng bộ trong `lib/features/study_community/data/room_repository.dart`
- Bổ sung tham số tùy chọn vào constructor `RoomRepository`:
  - `RoomRemoteGateway? remoteGateway`
  - `String? activeUserId`
- Thêm phương thức quản lý phiên `void setActiveUser(String? uid)` *(quyết định kỹ thuật theo `docs/module_contracts.md` mục Luồng ghép #5)*:
  - Khi ở chế độ `remoteGateway != null` và `uid` thay đổi (kể cả khi `uid == null`/rỗng lúc đăng xuất hoặc chuyển trực tiếp từ `uidA` sang `uidB`): hủy toàn bộ remote listeners (`_cancelAllRemoteSubscriptions()`), xóa sạch dữ liệu phiên cũ (`_rooms.clear()`, `_membersByRoom.clear()`, `_noticesByRoom.clear()`, `_profiles.clear()`), cập nhật `_activeUserId`, đặt `_loadStatus = RoomsLoadStatus.idle` và gọi `notifyListeners()`. Việc đăng ký lại stream cho phiên mới diễn ra khi màn hình mới gọi `loadRooms()`, tránh lộ hoặc nháy dữ liệu của tài khoản trước.
  - Khi ở chế độ in-memory (`remoteGateway == null`): chỉ cập nhật `_activeUserId` và `notifyListeners()` nếu có thay đổi, không xóa dữ liệu mẫu preview.
- Hành vi `loadRooms()` khi có `remoteGateway`:
  - Đặt `_loadStatus = RoomsLoadStatus.loading; notifyListeners();`.
  - Hủy các subscription gốc cũ (nếu đang retry sau lỗi) và đăng ký `watchRoomsMap()` + `watchProfilesMap()`.
  - Khi nhận bản tin đầu tiên từ `watchRoomsMap()`:
    - Parse danh sách `StudyRoom`, sắp xếp `createdAt` giảm dần (nếu bằng nhau thì so sánh `roomId` giảm dần để thứ tự ổn định).
    - Với các `roomId` mới xuất hiện: đăng ký `watchRoomMembersMap(roomId)`. Với các `roomId` không còn tồn tại: hủy subscription `members` và `notice` của phòng đó, dọn khỏi `_membersByRoom` và `_noticesByRoom`.
    - Đánh dấu `_loadStatus = RoomsLoadStatus.loaded` và `notifyListeners()`.
  - Khi `watchRoomsMap()` báo lỗi: hủy subscription phòng để có thể retry sạch, đặt `_loadStatus = RoomsLoadStatus.error` và `notifyListeners()`.
  - Khi `watchRoomMembersMap(roomId)` phát dữ liệu: cập nhật `_membersByRoom[roomId]`, kiểm tra xem `_activeUserId` có phải chủ phòng hoặc thành viên của `roomId` không (`_canReadNotice(roomId)`):
    - Nếu có và chưa lắng nghe notice của `roomId`: đăng ký `watchRoomNoticeMap(roomId)` (nếu stream lỗi ví dụ `permission-denied` khi vừa rời phòng thì tự hủy subscription notice đó và xóa `_noticesByRoom[roomId]` mà không làm hỏng trạng thái toàn trang).
    - Nếu không còn là thành viên: hủy subscription notice của `roomId` và xóa `_noticesByRoom[roomId]`.
- Hành vi ghi khi có `remoteGateway`:
  - *Quyết định kỹ thuật cho `createRoom(...)` đồng bộ:* Giữ nguyên `createRoom(...)` đồng bộ khi `remoteGateway == null` để tương thích 100% với các test hiện có; nếu gọi `createRoom(...)` đồng bộ khi `remoteGateway != null` thì ném `UnsupportedError` để ngăn bỏ sót ghi dữ liệu lên Firebase (mọi luồng UI dùng `createRoomAsync`).
  - `createRoomAsync(CreateRoomInput input)`:
    - Kiểm tra hợp lệ đầu vào (`roomName` sau trim 1..60 ký tự, `subject` <= 60, `description` <= 200, `ownerId` không rỗng — ném `ArgumentError` nếu sai).
    - Sinh `roomId = remoteGateway.generateRoomId()` (kiểm tra đảm bảo bắt đầu bằng `'room_'`, nếu gateway trả thiếu tiền tố thì chuẩn hóa `'room_$raw'`).
    - Gọi `await remoteGateway.updateMultiPath({'rooms/$roomId': ..., 'roomMembers/$roomId/$ownerId': {'uid': ownerId, 'role': 'owner'}})`.
    - Cập nhật ngay bản ghi `StudyRoom` và `RoomMember(role: owner)` vào bộ nhớ cục bộ (upsert theo `roomId` để khi stream remote phát về ngay sau đó sẽ ghi đè mượt mà, không bị nhân đôi phòng), đặt `_loadStatus = RoomsLoadStatus.loaded`, đồng bộ subscription cho `roomId` và trả về `StudyRoom`.
  - `joinRoom(roomId, currentUserId)`:
    - Kiểm tra phòng tồn tại và `currentUserId` hợp lệ; nếu đã là thành viên thì return.
    - Xác định `role` (`owner` nếu `room.ownerId == currentUserId`, ngược lại `member`).
    - Gọi `await remoteGateway.updateMultiPath({'roomMembers/$roomId/$currentUserId': {'uid': currentUserId, 'role': roleName}})`, sau đó cập nhật `_membersByRoom`, kích hoạt subscription notice nếu khớp `_activeUserId` và `notifyListeners()`.
  - `leaveRoom(roomId, currentUserId)`:
    - Giữ nguyên kiểm tra chặn chủ phòng rời phòng (`RoomMembershipException`).
    - Gọi `await remoteGateway.updateMultiPath({'roomMembers/$roomId/$currentUserId': null})`, hủy subscription notice của `roomId` (nếu là `_activeUserId`), xóa khỏi `_membersByRoom[roomId]` và `_noticesByRoom.remove(roomId)`, rồi `notifyListeners()`.
  - `updatePinnedNotice(roomId, currentUserId, content)`:
    - Giữ nguyên toàn bộ kiểm tra quyền owner và giới hạn 300 ký tự (`RoomNoticeException`).
    - Nếu `trimmed.isEmpty`: gọi `await remoteGateway.updateMultiPath({'roomNotices/$roomId': null})`, xóa `_noticesByRoom[roomId]` và `notifyListeners()`.
    - Nếu không rỗng: gọi `await remoteGateway.updateMultiPath({'roomNotices/$roomId': {'roomId': roomId, 'content': trimmed, 'updatedBy': currentUserId, 'updatedAt': remoteGateway.serverTimestamp}})`, cập nhật `_noticesByRoom[roomId]` và `notifyListeners()`.
- `dispose()`: hủy toàn bộ stream subscriptions (`_roomsSub`, `_profilesSub`, `_memberSubs`, `_noticeSubs`) trước khi gọi `super.dispose()`.

### 4.3. Cập nhật `lib/features/study_community/presentation/create_room_screen.dart`
- Đổi `_createRoom()` sang `Future<void> _createRoom() async`:
  - Gọi `await repository.createRoomAsync(CreateRoomInput(...))` trong khối `try / catch`.
  - Nếu thành công và `mounted`: ẩn bàn phím và `pushReplacement` sang `RoomDetailScreen` như cũ.
  - Nếu ném lỗi: đặt lại `if (mounted) setState(() => _submitted = false)` và hiển thị `SnackBar` `'Không thể tạo phòng. Vui lòng thử lại.'` để người dùng không bị kẹt nút khóa vĩnh viễn.

### 4.4. Chuẩn hóa `lib/features/study_community/integration/study_community.rules.json` & tài liệu tích hợp
- Cập nhật `study_community.rules.json` *(đồng bộ tương thích với `origin/tv2:firebase/database.rules.json`)*:
  - Thêm `".read": "auth != null"` ở cấp `"rooms"` và `"roomMembers"` (cũng như `"roomMembers/$roomId"`) để truy vấn danh sách phòng và danh sách thành viên hoạt động được trên Firebase Emulator.
  - Ràng buộc `$roomId.beginsWith('room_')` trên `"rooms/$roomId"` và `"roomMembers/$roomId/$uid"`.
  - Cho phép trường `description` tùy chọn trong `hasChildren(['roomId', 'roomName', 'subject', 'ownerId', 'createdAt'])` (vẫn validate `isString() && length <= 200` khi có mặt, và parser mặc định `''` khi vắng mặt) + giữ quyền chủ phòng cập nhật `rooms/$roomId/roomName` để tương thích hoàn toàn với bộ test Emulator `T15–T18` của TV2.
  - Chấp nhận `createdAt == now` (server timestamp) trên `"rooms/$roomId"` và `updatedAt == now` trên `"roomNotices/$roomId"`, đồng thời giữ `!newData.exists() || ...` trên `"roomNotices/$roomId"` để chủ phòng xóa được thông báo ghim.
- Cập nhật `lib/features/study_community/integration/README.md` kèm mẫu lớp `FirebaseDatabaseRoomGateway` để khi ghép với `firebase_database` trên nhánh tích hợp có thể cắm vào ngay.
- Export `data/room_remote_gateway.dart` trong `lib/features/study_community/study_community.dart`.

# TV3 `RoomRemoteGateway` & Firebase RTDB Sync Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Bổ sung tầng `RoomRemoteGateway` thuần Dart, đồng bộ realtime cho `RoomRepository`, tạo phòng bất đồng bộ an toàn trong `CreateRoomScreen` và chuẩn hóa `study_community.rules.json` tương thích với `origin/tv2` ngay trên nhánh `tv3`.

**Architecture:** Đặt interface `RoomRemoteGateway` cùng bộ hàm parse dữ liệu RTDB trong `lib/features/study_community/data/room_remote_gateway.dart`. Mở rộng `RoomRepository` để hỗ trợ song song chế độ in-memory mặc định và chế độ đồng bộ qua `RoomRemoteGateway` (tự quản lý vòng đời listener cho `rooms`, `profiles`, `roomMembers/{roomId}`, `roomNotices/{roomId}` và cô lập phiên `setActiveUser`). Chuyển `CreateRoomScreen` sang gọi `createRoomAsync` có phục hồi trạng thái khi lỗi và đồng bộ Rules fragment với schema/test Emulator của TV2.

**Tech Stack:** Flutter 3.47.7, Dart 3.13.5, `flutter_test` (thuần Dart/Flutter SDK, không thêm dependency vào `pubspec.yaml`).

**Spec:** [2026-11-30-tv3-firebase-gateway-design.md](../specs/2026-11-30-tv3-firebase-gateway-design.md)

## Global Constraints

- Chỉ tạo/sửa file trong `lib/features/study_community/**`, `test/study_community/**`, `docs/members/tv3/**`.
- Không sửa `pubspec.yaml`, `pubspec.lock`, `lib/main.dart`, `lib/app/**`, `lib/core/**`, `test/app/**`, `community_placeholder.dart`.
- Giữ toàn bộ 50 test hiện có tiếp tục pass ở chế độ in-memory mặc định.
- Mọi lệnh kiểm tra CI (`dart format --output=none --set-exit-if-changed lib/features/study_community test/study_community`, `flutter analyze --no-pub`, `flutter test --no-pub`) phải đạt exit code 0 trước khi commit/push.
- Định dạng bản ghi ghi lên gateway: `roomId` bắt đầu bằng `'room_'`, timestamp server dùng `kServerTimestampPlaceholder = <String, String>{'.sv': 'timestamp'}`, xóa node dùng giá trị `null` trong `updateMultiPath`.

## Review Focus

1. **Snapshot từ Firebase có kiểu `Map<Object?, Object?>`, thiếu trường tùy chọn (`description`, `avatarId`) hoặc timestamp đang là `{'.sv': 'timestamp'}` / `double`:** bộ hàm `parse*Map` chuẩn hóa an toàn không ném `TypeError`, mặc định `description = ''`, `avatarId = 'avatar_default'`, timestamp chưa giải mã về epoch `0` UTC, và bỏ qua bản ghi hỏng thiếu trường bắt buộc (`roomName` hoặc `ownerId` rỗng). *(Kiểm thử ở Task 1)*
2. **Nhân đôi phòng khi vừa `createRoomAsync` vừa nhận snapshot `watchRoomsMap()` từ server:** cập nhật tại chỗ theo `roomId` (upsert), danh sách `repository.rooms` chỉ có duy nhất 1 bản ghi cho `roomId` đó với `createdAt` mới từ server. *(Kiểm thử ở Task 2)*
3. **Stream `watchRoomNoticeMap(roomId)` phát lỗi `permission-denied`:** tự hủy subscription notice của phòng đó và xóa `_noticesByRoom[roomId]` mà không ném lỗi chưa bắt hay làm hỏng `repository.loadStatus`. *(Kiểm thử ở Task 2)*
4. **Đổi tài khoản / đăng xuất qua `setActiveUser(null)` hoặc `setActiveUser(uidB)`:** hủy toàn bộ subscription đang mở (`rooms`, `profiles`, `roomMembers/*`, `roomNotices/*`), xóa sạch cache phiên cũ (`rooms`, thành viên, thông báo ghim, hồ sơ) và đưa `loadStatus` về `RoomsLoadStatus.idle`. *(Kiểm thử ở Task 2)*
5. **`createRoomAsync` ném lỗi mạng trên `CreateRoomScreen`:** nút `Tạo phòng` mở khóa trở lại (`_submitted = false`), hiện `SnackBar` `'Không thể tạo phòng. Vui lòng thử lại.'`, giữ nguyên dữ liệu đã nhập để bấm thử lại thành công khi hết lỗi. *(Kiểm thử ở Task 3)*

---

### Task 1: `RoomRemoteGateway` interface và bộ hàm parse dữ liệu RTDB

**Files:**
- Create: `lib/features/study_community/data/room_remote_gateway.dart`
- Modify: `lib/features/study_community/study_community.dart`
- Test: `test/study_community/room_remote_gateway_test.dart`

**Interfaces:**
- Consumes: `StudyRoom`, `RoomMember`, `RoomRole`, `RoomNotice`, `UserProfile` từ `lib/features/study_community/domain/study_room_models.dart`.
- Produces (export qua `study_community.dart`):
  - `const Map<String, String> kServerTimestampPlaceholder = <String, String>{'.sv': 'timestamp'};`
  - `abstract interface class RoomRemoteGateway`:
    - `Object get serverTimestamp;`
    - `String generateRoomId();`
    - `Stream<Map<String, Object?>> watchRoomsMap();`
    - `Stream<Map<String, Object?>> watchRoomMembersMap(String roomId);`
    - `Stream<Map<String, Object?>?> watchRoomNoticeMap(String roomId);`
    - `Stream<Map<String, Object?>> watchProfilesMap();`
    - `Future<void> updateMultiPath(Map<String, Object?> updates);`
  - `StudyRoom? parseStudyRoomMap(String key, Object? raw)`
  - `RoomMember? parseRoomMemberMap(String key, Object? raw)`
  - `RoomNotice? parseRoomNoticeMap(String roomId, Object? raw)`
  - `UserProfile? parseUserProfileMap(String key, Object? raw)`

- [x] **Step 1: Viết failing tests cho `parse*Map` và `kServerTimestampPlaceholder` trong `test/study_community/room_remote_gateway_test.dart`**

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:study_chat_app/features/study_community/study_community.dart';

void main() {
  group('RTDB snapshot parsers', () {
    test('parses valid StudyRoom and normalizes optional/untyped fields', () {
      final room = parseStudyRoomMap('room_abc', <Object?, Object?>{
        'roomName': '  Giải tích 1  ',
        'subject': 'Toán',
        'ownerId': 'uid_1',
        'createdAt': 1764000000000.0,
      });

      expect(room, isNotNull);
      expect(room!.roomId, 'room_abc');
      expect(room.roomName, 'Giải tích 1');
      expect(room.description, '');
      expect(
        room.createdAt,
        DateTime.fromMillisecondsSinceEpoch(1764000000000, isUtc: true),
      );
    });

    test('falls back to epoch 0 when server timestamp placeholder is unresolved and skips invalid rooms', () {
      final pending = parseStudyRoomMap('room_pending', <Object?, Object?>{
        'roomName': 'Mobile',
        'subject': '',
        'ownerId': 'uid_1',
        'createdAt': kServerTimestampPlaceholder,
      });
      expect(
        pending?.createdAt,
        DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      );

      expect(parseStudyRoomMap('room_bad', {'roomName': '   ', 'ownerId': 'u'}), isNull);
      expect(parseStudyRoomMap('room_bad2', 'not_a_map'), isNull);
    });

    test('parses RoomMember, RoomNotice, and UserProfile safely', () {
      final owner = parseRoomMemberMap('uid_1', <Object?, Object?>{'role': 'owner'});
      final member = parseRoomMemberMap('uid_2', <Object?, Object?>{'uid': 'uid_2', 'role': 'member'});
      expect(owner?.uid, 'uid_1');
      expect(owner?.role, RoomRole.owner);
      expect(member?.role, RoomRole.member);
      expect(parseRoomMemberMap('uid_3', {'role': 'invalid'}), isNull);

      final notice = parseRoomNoticeMap('room_1', <Object?, Object?>{
        'content': 'Họp nhóm 20h',
        'updatedBy': 'uid_1',
        'updatedAt': 1764000050000,
      });
      expect(notice?.roomId, 'room_1');
      expect(notice?.content, 'Họp nhóm 20h');
      expect(parseRoomNoticeMap('room_1', null), isNull);

      final profile = parseUserProfileMap('uid_1', <Object?, Object?>{
        'displayName': 'Minh An',
      });
      expect(profile?.uid, 'uid_1');
      expect(profile?.displayName, 'Minh An');
      expect(profile?.avatarId, UserProfile.defaultAvatarId);
    });
  });
}
```

- [x] **Step 2: Chạy test để xác nhận fail (RED)**

Run: `flutter test --no-pub test/study_community/room_remote_gateway_test.dart`
Expected: FAIL vì chưa có `parseStudyRoomMap`, `kServerTimestampPlaceholder`, v.v.

- [x] **Step 3: Triển khai `lib/features/study_community/data/room_remote_gateway.dart` và export trong `lib/features/study_community/study_community.dart`**

Định nghĩa `kServerTimestampPlaceholder`, `RoomRemoteGateway` và 4 hàm `parseStudyRoomMap`, `parseRoomMemberMap`, `parseRoomNoticeMap`, `parseUserProfileMap` chấp nhận `Map<Object?, Object?>` bất kỳ; thêm `export 'data/room_remote_gateway.dart';` vào `study_community.dart`.

- [x] **Step 4: Chạy test để xác nhận pass (GREEN)**

Run: `flutter test --no-pub test/study_community/room_remote_gateway_test.dart`
Expected: PASS (`3 tests passed`).

- [x] **Step 5: Commit Task 1**

```powershell
git add lib/features/study_community/data/room_remote_gateway.dart lib/features/study_community/study_community.dart test/study_community/room_remote_gateway_test.dart
git commit -m "feat(study_community): add RoomRemoteGateway interface and RTDB parsers"
```

---

### Task 2: Đồng bộ realtime, ghi multi-path và cô lập phiên trong `RoomRepository`

**Files:**
- Modify: `lib/features/study_community/data/room_repository.dart`
- Test: `test/study_community/room_remote_gateway_test.dart`

**Interfaces:**
- Consumes: `RoomRemoteGateway`, `kServerTimestampPlaceholder`, `parseStudyRoomMap`, `parseRoomMemberMap`, `parseRoomNoticeMap`, `parseUserProfileMap` từ Task 1.
- Produces trên `RoomRepository`:
  - Constructor nhận thêm `RoomRemoteGateway? remoteGateway`, `String? activeUserId`.
  - `String? get activeUserId`
  - `void setActiveUser(String? uid)`
  - Đồng bộ tự động `loadRooms()`, `createRoomAsync(CreateRoomInput)`, `joinRoom(...)`, `leaveRoom(...)`, `updatePinnedNotice(...)` và hủy toàn bộ subscription trong `dispose()`.
  - `createRoom(...)` đồng bộ ném `UnsupportedError` khi `remoteGateway != null`.

- [x] **Step 1: Viết thêm failing tests với `FakeRoomRemoteGateway` trong `test/study_community/room_remote_gateway_test.dart`**

Thêm `FakeRoomRemoteGateway implements RoomRemoteGateway` (giả lập in-memory RTDB có đếm số listener đang mở trên từng path, áp dụng `updateMultiPath` và thay `{'.sv': 'timestamp'}` bằng clock giả lập) và các bài test:
1. `loadRooms syncs rooms, profiles, members, and only subscribes to notices of joined rooms` — kiểm tra phòng chưa tham gia có `activeNoticeListeners == 0`, phòng đã tham gia nhận được `pinnedNoticeOf`.
2. `createRoomAsync writes atomic multi-path with server timestamp and deduplicates server echo` — kiểm tra payload gửi lên `updateMultiPath` có `'rooms/$id'` + `'roomMembers/$id/$uid'`, `rooms.where((r) => r.roomId == id).length == 1`, và gọi nhầm `repository.createRoom(...)` ném `UnsupportedError`.
3. `joinRoom, leaveRoom, and updatePinnedNotice update multi-path and manage notice subscriptions` — sau `joinRoom` tự mở listener notice; sau `leaveRoom` ghi `null` lên `roomMembers/$id/$uid` và đóng listener notice; chủ phòng `updatePinnedNotice` ghi `{'.sv': 'timestamp'}` và `clearPinnedNotice` ghi `null`.
4. `handles permission-denied on notice stream without breaking loadStatus and retry recovers from rooms stream error` — phát lỗi vào notice stream không làm `loadStatus` thành `error`; phát lỗi vào rooms stream chuyển `loadStatus == RoomsLoadStatus.error` và gọi lại `loadRooms()` phục hồi `loaded`.
5. `setActiveUser and dispose cancel all remote subscriptions and clear previous session data` — chuyển từ `uid_a` sang `null` rồi `uid_b` (hoặc `dispose()`) đưa tổng số listener đang mở trên `FakeRoomRemoteGateway` về `0` và xóa sạch `rooms`, `pinnedNoticeOf`.

- [x] **Step 2: Chạy test để xác nhận fail (RED)**

Run: `flutter test --no-pub test/study_community/room_remote_gateway_test.dart`
Expected: FAIL vì `RoomRepository` chưa có tham số `remoteGateway`, `activeUserId`, `setActiveUser`.

- [x] **Step 3: Cập nhật `lib/features/study_community/data/room_repository.dart`**

Triển khai lưu trữ `_remoteGateway`, `_activeUserId`, quản lý `_roomsSub`, `_profilesSub`, `_memberSubs`, `_noticeSubs`, logic upsert theo `roomId`, sắp xếp phòng theo `createdAt` giảm dần (hòa thì `roomId` giảm dần), validate đầu vào của `createRoomAsync`, chặn `createRoom` đồng bộ khi `_remoteGateway != null`, xử lý `setActiveUser` và `dispose()`.

- [x] **Step 4: Chạy toàn bộ test suite để xác nhận pass (GREEN)**

Run: `flutter test --no-pub`
Expected: PASS toàn bộ (cả 50 test cũ lẫn các test mới của `room_remote_gateway_test.dart`).

- [x] **Step 5: Commit Task 2**

```powershell
git add lib/features/study_community/data/room_repository.dart test/study_community/room_remote_gateway_test.dart
git commit -m "feat(study_community): wire RoomRepository realtime sync and session isolation"
```

---

### Task 3: Tạo phòng bất đồng bộ và phục hồi lỗi trên `CreateRoomScreen`

**Files:**
- Modify: `lib/features/study_community/presentation/create_room_screen.dart`
- Test: `test/study_community/create_room_test.dart`

**Interfaces:**
- Consumes: `RoomRepository.createRoomAsync(CreateRoomInput)` từ Task 2.
- Produces: `CreateRoomScreen` gọi `await widget.repository.createRoomAsync(...)`, khóa nút khi đang gửi, nếu lỗi thì mở khóa `_submitted = false` và hiện `SnackBar` `'Không thể tạo phòng. Vui lòng thử lại.'`.

- [x] **Step 1: Viết failing widget test cho trường hợp lỗi mạng khi tạo phòng trong `test/study_community/create_room_test.dart`**

Thêm test `Recovers button state and shows SnackBar when remote room creation fails, then succeeds on retry` sử dụng `RoomRepository(remoteGateway: failingOnceGateway, activeUserId: tv3PreviewUserId)`: lần bấm `Tạo phòng` đầu tiên ném lỗi → hiện `'Không thể tạo phòng. Vui lòng thử lại.'`, vẫn ở `CreateRoomScreen`; lần bấm thứ hai thành công → điều hướng sang `RoomDetailScreen`.

- [x] **Step 2: Chạy test để xác nhận fail (RED)**

Run: `flutter test --no-pub test/study_community/create_room_test.dart`
Expected: FAIL vì `CreateRoomScreen` hiện gọi `repository.createRoom(...)` đồng bộ (ném `UnsupportedError` khi có `remoteGateway` và không bắt lỗi hiện SnackBar).

- [x] **Step 3: Cập nhật `_createRoom()` trong `lib/features/study_community/presentation/create_room_screen.dart`**

Chuyển `_createRoom()` sang `Future<void> _createRoom() async`, gọi `await repository.createRoomAsync(CreateRoomInput(...))` trong `try / catch`, kiểm tra `if (!mounted) return;`, nếu lỗi đặt `setState(() => _submitted = false)` và hiển thị `SnackBar` `'Không thể tạo phòng. Vui lòng thử lại.'`.

- [x] **Step 4: Chạy test để xác nhận pass (GREEN)**

Run: `flutter test --no-pub test/study_community/create_room_test.dart`
Expected: PASS tất cả test trong `create_room_test.dart`.

- [x] **Step 5: Commit Task 3**

```powershell
git add lib/features/study_community/presentation/create_room_screen.dart test/study_community/create_room_test.dart
git commit -m "feat(study_community): make CreateRoomScreen async with error recovery"
```

---

### Task 4: Chuẩn hóa `study_community.rules.json`, tài liệu adapter tích hợp và kiểm chứng toàn nhánh

**Files:**
- Modify: `lib/features/study_community/integration/study_community.rules.json`
- Modify: `lib/features/study_community/integration/README.md`
- Modify: `test/study_community/contract_test.dart`
- Modify: `docs/members/tv3/README.md`
- Modify: `docs/members/tv3/plans/2026-11-30-tv3-firebase-gateway.md`

**Interfaces:**
- Consumes: Thiết kế mục §4.4 trong `2026-11-30-tv3-firebase-gateway-design.md`.
- Produces: File rules JSON đồng bộ với `origin/tv2` (hỗ trợ đọc `/rooms`, `/roomMembers`, tiền tố `room_`, `now`, `description` tùy chọn, chủ phòng đổi `roomName`, xóa `roomNotices` với `!newData.exists()`), hướng dẫn gắn `FirebaseDatabaseRoomGateway` ở `integration/README.md` và cập nhật biên bản bàn giao ở `docs/members/tv3/README.md`.

- [x] **Step 1: Mở rộng test kiểm tra cấu trúc rules trong `test/study_community/contract_test.dart`**

Thêm các kiểm tra cụ thể vào test `study_community.rules.json`:
- `rules['rooms']['.read'] == 'auth != null'`
- `rules['rooms'][r'$roomId']['.write']` chứa `beginsWith('room_')`
- `rules['rooms'][r'$roomId']['roomName']['.write']` tồn tại (tương thích đổi tên phòng của TV2)
- `rules['roomMembers']['.read'] == 'auth != null'`
- `rules['roomNotices'][r'$roomId']['.validate']` chứa `!newData.exists()` và `now`

- [x] **Step 2: Chạy test để xác nhận fail (RED)**

Run: `flutter test --no-pub test/study_community/contract_test.dart`
Expected: FAIL vì `study_community.rules.json` cũ chưa có `.read` cấp tập hợp, `beginsWith('room_')`, `roomName/.write` và `now`.

- [x] **Step 3: Cập nhật `study_community.rules.json`, `integration/README.md` và `docs/members/tv3/README.md`**

Cập nhật rules fragment theo đúng thiết kế §4.4, bổ sung mẫu triển khai `FirebaseDatabaseRoomGateway` dùng `FirebaseDatabase` vào `lib/features/study_community/integration/README.md`, cập nhật mục tiến độ & bàn giao ngày 30/11/2026 trong `docs/members/tv3/README.md`.

- [x] **Step 4: Chạy trọn bộ lệnh kiểm chứng CI của TV3 (GREEN)**

Run:
```powershell
dart format lib/features/study_community test/study_community
dart format --output=none --set-exit-if-changed lib/features/study_community test/study_community
flutter analyze --no-pub
flutter test --no-pub
git status
```
Expected: Tất cả lệnh đều exit code 0, không có file nào ngoài `lib/features/study_community/**`, `test/study_community/**`, `docs/members/tv3/**` bị chạm tới.

- [x] **Step 5: Commit toàn bộ tài liệu & rules và push cập nhật PR #1 (`tv3`) + nhánh `integration/tv3-app-shell`**

```powershell
git add lib/features/study_community test/study_community docs/members/tv3
git diff --cached --stat
git commit -m "docs(tv3): align RTDB rules fragment with TV2 and document Firebase gateway"
git push origin tv3
git push -u origin integration/tv3-app-shell
```

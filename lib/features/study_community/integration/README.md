# Tích hợp TV3

Đặt adapter và Rules fragment cho `rooms`, `roomMembers`, `roomNotices` ở đây. Chỉ là phần Rules của module; không deploy đè Rules chung. Ghi schema, dependency, route và cách kiểm tra trong `docs/members/tv3/` trước khi ghép.

## 1. Firebase Rules Fragment (`study_community.rules.json`)

File [study_community.rules.json](study_community.rules.json) chứa phần Rules cho 3 node do TV3 sở hữu và đã được chuẩn hóa khớp với `origin/tv2` (multi-path update & Firebase Emulator):
- `rooms`:
  - `.read: "auth != null"` cho phép tải danh sách phòng công khai khi đã đăng nhập.
  - `rooms/{roomId}`: chỉ `ownerId == auth.uid` tạo mới với tiền tố `room_`; kiểm tra `roomName` (1..60), `subject` (0..60), `description` tùy chọn (0..200), `createdAt == now` (`ServerValue.timestamp`), và cho phép chủ phòng đổi `roomName`.
- `roomMembers`:
  - `.read: "auth != null"` cho phép đếm số thành viên và hiển thị `RoomMembersScreen`.
  - `roomMembers/{roomId}/{uid}`: dùng `newData.parent().parent().parent().child('rooms').child($roomId)` để hỗ trợ ghi nguyên tử multi-location (`rooms/$id` + `roomMembers/$id/$uid`) trong cùng một lần gọi; chặn chủ phòng tự rời phòng.
- `roomNotices/{roomId}`:
  - Chỉ thành viên phòng (`root.child('roomMembers').child($roomId).child(auth.uid).exists()`) mới đọc được.
  - Chỉ chủ phòng (`ownerId == auth.uid`) mới tạo/sửa (`updatedAt == now`, tối đa 300 ký tự) hoặc bỏ ghim (`!newData.exists()`).

## 2. Adapter `FirebaseDatabaseRoomGateway` khi ghép trên nhánh tích hợp

Trên nhánh tích hợp đã khai báo `firebase_database` trong `pubspec.yaml`, tạo adapter mỏng thực thi `RoomRemoteGateway` và truyền vào `RoomRepository(remoteGateway: gateway, activeUserId: uid)`:

```dart
import 'package:firebase_database/firebase_database.dart';
import 'package:study_chat_app/features/study_community/study_community.dart';

class FirebaseDatabaseRoomGateway implements RoomRemoteGateway {
  FirebaseDatabaseRoomGateway(this._db);

  final FirebaseDatabase _db;

  @override
  Object get serverTimestamp => ServerValue.timestamp;

  @override
  String generateRoomId() => 'room_${_db.ref('rooms').push().key}';

  Map<String, Object?> _childrenToMap(DataSnapshot snapshot) {
    final value = snapshot.value;
    if (value is! Map) return const {};
    return {
      for (final entry in value.entries)
        if (entry.key != null) entry.key.toString(): entry.value,
    };
  }

  @override
  Stream<Map<String, Object?>> watchRoomsMap() =>
      _db.ref('rooms').onValue.map((event) => _childrenToMap(event.snapshot));

  @override
  Stream<Map<String, Object?>> watchRoomMembersMap(String roomId) => _db
      .ref('roomMembers/$roomId')
      .onValue
      .map((event) => _childrenToMap(event.snapshot));

  @override
  Stream<Map<String, Object?>?> watchRoomNoticeMap(String roomId) => _db
      .ref('roomNotices/$roomId')
      .onValue
      .map((event) => event.snapshot.exists ? _childrenToMap(event.snapshot) : null);

  @override
  Stream<Map<String, Object?>> watchProfilesMap() => _db
      .ref('profiles')
      .onValue
      .map((event) => _childrenToMap(event.snapshot));

  @override
  Future<void> updateMultiPath(Map<String, Object?> updates) =>
      _db.ref().update(updates);
}
```

Khi người dùng đăng xuất hoặc đổi tài khoản, gọi `repository.setActiveUser(newUid)` để tự động hủy toàn bộ listener của phiên trước và xóa dữ liệu đệm cũ.

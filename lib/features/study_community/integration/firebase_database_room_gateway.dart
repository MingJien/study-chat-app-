import 'package:firebase_core/firebase_core.dart' show FirebaseException;
import 'package:firebase_database/firebase_database.dart';

import '../data/room_remote_gateway.dart';

/// Signed-in profile directory contains only the public projection.
const String kRoomProfileDirectoryPath = 'publicProfiles';

/// Firebase Realtime Database implementation of [RoomRemoteGateway] used when
/// TV3 `study_community` is integrated with `firebase_database`.
class FirebaseDatabaseRoomGateway
    implements RoomRemoteGateway, RoomDiscoveryGateway {
  FirebaseDatabaseRoomGateway(this._db);

  final FirebaseDatabase _db;

  @override
  Object get serverTimestamp => ServerValue.timestamp;

  @override
  String generateRoomId() {
    final key = _db.ref('rooms').push().key;
    if (key == null || key.isEmpty) {
      throw StateError('Firebase push() did not return a room key.');
    }
    return 'room_$key';
  }

  Map<String, Object?> _childrenToMap(DataSnapshot snapshot) {
    final value = snapshot.value;
    if (value is! Map) return const <String, Object?>{};
    return {
      for (final entry in value.entries)
        if (entry.key != null) entry.key.toString(): entry.value,
    };
  }

  @override
  Stream<Map<String, Object?>> watchOwnMembershipIndex(String uid) => _db
      .ref('userRoomMemberships/$uid')
      .onValue
      .map((event) => _childrenToMap(event.snapshot));

  @override
  Stream<Map<String, Object?>> watchOwnInvitationIndex(String uid) => _db
      .ref('userRoomInvitations/$uid')
      .onValue
      .map((event) => _childrenToMap(event.snapshot));

  @override
  Stream<Map<String, Object?>> watchDiscoverableRooms() => _db
      .ref('roomDiscovery')
      .onValue
      .map((event) => _childrenToMap(event.snapshot));

  @override
  Stream<Map<String, Object?>?> watchRoomMap(String roomId) => _db
      .ref('rooms/$roomId')
      .onValue
      .map(
        (event) =>
            event.snapshot.exists ? _childrenToMap(event.snapshot) : null,
      );

  @override
  Stream<Map<String, Object?>> watchRoomMembersMap(String roomId) => _db
      .ref('roomMembers/$roomId')
      .onValue
      .map((event) => _childrenToMap(event.snapshot));

  @override
  Stream<Map<String, Object?>?> watchOwnRoomMemberMap(
    String roomId,
    String uid,
  ) => _db
      .ref('roomMembers/$roomId/$uid')
      .onValue
      .map(
        (event) =>
            event.snapshot.exists ? _childrenToMap(event.snapshot) : null,
      );

  @override
  Stream<Map<String, Object?>?> watchRoomNoticeMap(String roomId) => _db
      .ref('roomNotices/$roomId')
      .onValue
      .map(
        (event) =>
            event.snapshot.exists ? _childrenToMap(event.snapshot) : null,
      );

  @override
  Stream<Map<String, Object?>?> watchOwnJoinRequestMap(
    String roomId,
    String uid,
  ) => _db
      .ref('roomJoinRequests/$roomId/$uid')
      .onValue
      .map(
        (event) =>
            event.snapshot.exists ? _childrenToMap(event.snapshot) : null,
      );

  @override
  Stream<Map<String, Object?>> watchRoomJoinRequestsMap(String roomId) => _db
      .ref('roomJoinRequests/$roomId')
      .onValue
      .map((event) => _childrenToMap(event.snapshot));

  @override
  Stream<Map<String, Object?>?> watchOwnInvitationMap(
    String roomId,
    String uid,
  ) => _db
      .ref('roomInvitations/$roomId/$uid')
      .onValue
      .map(
        (event) =>
            event.snapshot.exists ? _childrenToMap(event.snapshot) : null,
      );

  @override
  Stream<Map<String, Object?>> watchProfilesMap() => _db
      .ref(kRoomProfileDirectoryPath)
      .onValue
      .map((event) => _childrenToMap(event.snapshot));

  @override
  Future<void> updateMultiPath(Map<String, Object?> updates) async {
    try {
      await _db.ref().update(updates);
    } on FirebaseException catch (error) {
      if (error.code.toLowerCase().replaceAll('_', '-') !=
          'permission-denied') {
        rethrow;
      }
      throw RoomWriteDenied(
        updates.keys.any((key) => key.startsWith('roomDiscovery/'))
            ? 'Không đổi được Khám phá. Kiểm tra quyền chủ phòng và Rules của máy chủ.'
            : 'Máy chủ từ chối thay đổi phòng. Kiểm tra quyền thành viên và Rules của ứng dụng.',
      );
    }
  }
}

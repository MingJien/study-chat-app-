import '../domain/study_room_models.dart';

/// Matches Firebase Realtime Database `ServerValue.timestamp` wire format.
const Map<String, String> kServerTimestampPlaceholder = <String, String>{
  '.sv': 'timestamp',
};

class RoomWriteDenied extends RoomMembershipException {
  const RoomWriteDenied(super.message);
}

/// Pure-Dart gateway over Firebase Realtime Database paths owned or read by TV3:
/// `/rooms`, `/roomMembers/{roomId}`, `/roomNotices/{roomId}`, and `/profiles`.
abstract interface class RoomRemoteGateway {
  Object get serverTimestamp => kServerTimestampPlaceholder;

  /// Generates a unique room identifier prefixed with `room_`.
  String generateRoomId();

  /// Streams only this account's membership index (`roomId -> true`).
  Stream<Map<String, Object?>> watchOwnMembershipIndex(String uid);

  /// Streams only this account's invitation index (`roomId -> true`).
  Stream<Map<String, Object?>> watchOwnInvitationIndex(String uid);

  /// Streams one room's metadata after an indexed membership or invitation.
  Stream<Map<String, Object?>?> watchRoomMap(String roomId);

  /// Streams child map of `/roomMembers/{roomId}` (`uid -> memberJson`).
  Stream<Map<String, Object?>> watchRoomMembersMap(String roomId);

  /// Streams map of `/roomMembers/{roomId}/{uid}`, or `null` when not a member.
  Stream<Map<String, Object?>?> watchOwnRoomMemberMap(
    String roomId,
    String uid,
  );

  /// Streams map of `/roomNotices/{roomId}`, or `null` when absent/cleared.
  Stream<Map<String, Object?>?> watchRoomNoticeMap(String roomId);

  /// Streams own request without granting access to the room's private data.
  Stream<Map<String, Object?>?> watchOwnJoinRequestMap(
    String roomId,
    String uid,
  );

  /// Only the room owner subscribes to all pending requests.
  Stream<Map<String, Object?>> watchRoomJoinRequestsMap(String roomId);

  /// Streams the signed-in recipient's invitation only.
  Stream<Map<String, Object?>?> watchOwnInvitationMap(
    String roomId,
    String uid,
  );

  /// Streams child map of `/profiles` (`uid -> profileJson`).
  Stream<Map<String, Object?>> watchProfilesMap();

  /// Atomically applies multi-location updates from database root (`null` deletes).
  Future<void> updateMultiPath(Map<String, Object?> updates);
}

abstract interface class RoomDiscoveryGateway {
  Stream<Map<String, Object?>> watchDiscoverableRooms();
}

Map<String, Object?>? _asStringKeyMap(Object? raw) {
  if (raw is! Map) return null;
  final result = <String, Object?>{};
  for (final entry in raw.entries) {
    final key = entry.key;
    if (key is String) {
      result[key] = entry.value;
    } else if (key != null) {
      result[key.toString()] = entry.value;
    }
  }
  return result;
}

String _readTrimmedString(Map<String, Object?> map, String key) {
  final value = map[key];
  return value is String ? value.trim() : '';
}

DateTime _readEpochMillisUtc(Object? raw) {
  if (raw is int) {
    return DateTime.fromMillisecondsSinceEpoch(raw, isUtc: true);
  }
  if (raw is num) {
    return DateTime.fromMillisecondsSinceEpoch(raw.toInt(), isUtc: true);
  }
  return DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
}

StudyRoom? parseStudyRoomMap(String key, Object? raw) {
  final map = _asStringKeyMap(raw);
  if (map == null) return null;

  final roomId = _readTrimmedString(map, 'roomId');
  final resolvedId = roomId.isEmpty ? key.trim() : roomId;
  final roomName = _readTrimmedString(map, 'roomName');
  final ownerId = _readTrimmedString(map, 'ownerId');
  if (resolvedId.isEmpty || roomName.isEmpty || ownerId.isEmpty) {
    return null;
  }

  return StudyRoom(
    roomId: resolvedId,
    roomName: roomName,
    subject: _readTrimmedString(map, 'subject'),
    description: _readTrimmedString(map, 'description'),
    ownerId: ownerId,
    createdAt: _readEpochMillisUtc(map['createdAt']),
  );
}

RoomMember? parseRoomMemberMap(String key, Object? raw) {
  final map = _asStringKeyMap(raw);
  if (map == null) return null;

  final uidField = _readTrimmedString(map, 'uid');
  final resolvedUid = uidField.isEmpty ? key.trim() : uidField;
  if (resolvedUid.isEmpty) return null;

  final roleRaw = _readTrimmedString(map, 'role');
  final role = switch (roleRaw) {
    'owner' => RoomRole.owner,
    'member' || 'deputy' => RoomRole.member,
    _ => null,
  };
  if (role == null) return null;

  return RoomMember(uid: resolvedUid, role: role);
}

RoomJoinRequest? parseRoomJoinRequestMap(String uid, Object? raw) {
  final map = _asStringKeyMap(raw);
  if (map == null || _readTrimmedString(map, 'uid') != uid) return null;
  return RoomJoinRequest(
    uid: uid,
    createdAt: _readEpochMillisUtc(map['createdAt']),
  );
}

RoomInvitation? parseRoomInvitationMap(Object? raw) {
  final map = _asStringKeyMap(raw);
  if (map == null) return null;
  final inviterId = _readTrimmedString(map, 'inviterId');
  if (inviterId.isEmpty) return null;
  return RoomInvitation(
    inviterId: inviterId,
    createdAt: _readEpochMillisUtc(map['createdAt']),
  );
}

RoomNotice? parseRoomNoticeMap(String roomId, Object? raw) {
  final map = _asStringKeyMap(raw);
  if (map == null) return null;

  final resolvedRoomId = roomId.trim().isEmpty
      ? _readTrimmedString(map, 'roomId')
      : roomId.trim();
  final content = _readTrimmedString(map, 'content');
  final updatedBy = _readTrimmedString(map, 'updatedBy');
  if (resolvedRoomId.isEmpty || content.isEmpty || updatedBy.isEmpty) {
    return null;
  }

  return RoomNotice(
    roomId: resolvedRoomId,
    content: content,
    updatedBy: updatedBy,
    updatedAt: _readEpochMillisUtc(map['updatedAt']),
  );
}

UserProfile? parseUserProfileMap(String key, Object? raw) {
  final map = _asStringKeyMap(raw);
  if (map == null) return null;

  final uidField = _readTrimmedString(map, 'uid');
  final resolvedUid = uidField.isEmpty ? key.trim() : uidField;
  final displayName = _readTrimmedString(map, 'displayName');
  if (resolvedUid.isEmpty || displayName.isEmpty) return null;

  final avatarRaw = _readTrimmedString(map, 'avatarId');
  return UserProfile(
    uid: resolvedUid,
    displayName: displayName,
    avatarId: avatarRaw.isEmpty ? UserProfile.defaultAvatarId : avatarRaw,
  );
}

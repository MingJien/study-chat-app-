import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:study_chat_app/features/study_community/study_community.dart';

class FakeRoomRemoteGateway implements RoomRemoteGateway {
  FakeRoomRemoteGateway({
    Map<String, Map<String, Object?>> initialRooms = const {},
    Map<String, Map<String, Map<String, Object?>>> initialMembers = const {},
    Map<String, Map<String, Object?>> initialNotices = const {},
    Map<String, Map<String, Object?>> initialProfiles = const {},
    int initialClockMillis = 1764000000000,
  }) : _clockMillis = initialClockMillis {
    for (final entry in initialRooms.entries) {
      _rooms[entry.key] = Map<String, Object?>.of(entry.value);
    }
    for (final entry in initialMembers.entries) {
      _members[entry.key] = {
        for (final m in entry.value.entries)
          m.key: Map<String, Object?>.of(m.value),
      };
    }
    for (final entry in initialNotices.entries) {
      _notices[entry.key] = Map<String, Object?>.of(entry.value);
    }
    for (final entry in initialProfiles.entries) {
      _profiles[entry.key] = Map<String, Object?>.of(entry.value);
    }
  }

  final _rooms = <String, Map<String, Object?>>{};
  final _members = <String, Map<String, Map<String, Object?>>>{};
  final _notices = <String, Map<String, Object?>>{};
  final _profiles = <String, Map<String, Object?>>{};

  final _roomsControllers = <StreamController<Map<String, Object?>>>{};
  final _profilesControllers = <StreamController<Map<String, Object?>>>{};
  final _memberControllers =
      <String, Set<StreamController<Map<String, Object?>>>>{};
  final _ownMemberControllers =
      <String, Set<StreamController<Map<String, Object?>?>>>{};
  final _noticeControllers =
      <String, Set<StreamController<Map<String, Object?>?>>>{};

  final List<Map<String, Object?>> updatesLog = [];
  bool failNextUpdate = false;
  bool suppressAutoBroadcast = false;
  Completer<void>? pauseNextUpdate;
  int watchRoomsSubscribeCount = 0;
  int _nextId = 1;
  int _clockMillis;

  int get activeRoomsListeners => _roomsControllers.length;
  int get activeProfilesListeners => _profilesControllers.length;
  int activeMemberListenersFor(String roomId) =>
      _memberControllers[roomId]?.length ?? 0;
  int activeOwnMemberListenersFor(String roomId, String uid) =>
      _ownMemberControllers['$roomId/$uid']?.length ?? 0;
  int activeNoticeListenersFor(String roomId) =>
      _noticeControllers[roomId]?.length ?? 0;

  int get totalActiveListeners =>
      activeRoomsListeners +
      activeProfilesListeners +
      _memberControllers.values.fold<int>(0, (sum, s) => sum + s.length) +
      _ownMemberControllers.values.fold<int>(0, (sum, s) => sum + s.length) +
      _noticeControllers.values.fold<int>(0, (sum, s) => sum + s.length);

  @override
  Object get serverTimestamp => kServerTimestampPlaceholder;

  @override
  String generateRoomId() => 'room_remote_${_nextId++}';

  Map<String, Object?> _snapshotRooms() => {
    for (final e in _rooms.entries) e.key: Map<String, Object?>.of(e.value),
  };

  Map<String, Object?> _snapshotProfiles() => {
    for (final e in _profiles.entries) e.key: Map<String, Object?>.of(e.value),
  };

  Map<String, Object?> _snapshotMembers(String roomId) => {
    for (final e in (_members[roomId] ?? const {}).entries)
      e.key: Map<String, Object?>.of(e.value),
  };

  Map<String, Object?>? _snapshotOwnMember(String roomId, String uid) {
    final m = _members[roomId]?[uid];
    return m == null ? null : Map<String, Object?>.of(m);
  }

  Map<String, Object?>? _snapshotNotice(String roomId) {
    final n = _notices[roomId];
    return n == null ? null : Map<String, Object?>.of(n);
  }

  @override
  Stream<Map<String, Object?>> watchRoomsMap() {
    late final StreamController<Map<String, Object?>> controller;
    controller = StreamController<Map<String, Object?>>(
      onListen: () {
        watchRoomsSubscribeCount++;
        _roomsControllers.add(controller);
        scheduleMicrotask(() {
          if (!controller.isClosed) controller.add(_snapshotRooms());
        });
      },
      onCancel: () async {
        _roomsControllers.remove(controller);
        if (!controller.isClosed) await controller.close();
      },
    );
    return controller.stream;
  }

  @override
  Stream<Map<String, Object?>> watchProfilesMap() {
    late final StreamController<Map<String, Object?>> controller;
    controller = StreamController<Map<String, Object?>>(
      onListen: () {
        _profilesControllers.add(controller);
        scheduleMicrotask(() {
          if (!controller.isClosed) controller.add(_snapshotProfiles());
        });
      },
      onCancel: () async {
        _profilesControllers.remove(controller);
        if (!controller.isClosed) await controller.close();
      },
    );
    return controller.stream;
  }

  @override
  Stream<Map<String, Object?>> watchRoomMembersMap(String roomId) {
    late final StreamController<Map<String, Object?>> controller;
    controller = StreamController<Map<String, Object?>>(
      onListen: () {
        _memberControllers.putIfAbsent(roomId, () => {}).add(controller);
        scheduleMicrotask(() {
          if (!controller.isClosed) controller.add(_snapshotMembers(roomId));
        });
      },
      onCancel: () async {
        _memberControllers[roomId]?.remove(controller);
        if (_memberControllers[roomId]?.isEmpty ?? false) {
          _memberControllers.remove(roomId);
        }
        if (!controller.isClosed) await controller.close();
      },
    );
    return controller.stream;
  }

  @override
  Stream<Map<String, Object?>?> watchOwnRoomMemberMap(
    String roomId,
    String uid,
  ) {
    final key = '$roomId/$uid';
    late final StreamController<Map<String, Object?>?> controller;
    controller = StreamController<Map<String, Object?>?>(
      onListen: () {
        _ownMemberControllers.putIfAbsent(key, () => {}).add(controller);
        scheduleMicrotask(() {
          if (!controller.isClosed) {
            controller.add(_snapshotOwnMember(roomId, uid));
          }
        });
      },
      onCancel: () async {
        _ownMemberControllers[key]?.remove(controller);
        if (_ownMemberControllers[key]?.isEmpty ?? false) {
          _ownMemberControllers.remove(key);
        }
        if (!controller.isClosed) await controller.close();
      },
    );
    return controller.stream;
  }

  @override
  Stream<Map<String, Object?>?> watchRoomNoticeMap(String roomId) {
    late final StreamController<Map<String, Object?>?> controller;
    controller = StreamController<Map<String, Object?>?>(
      onListen: () {
        _noticeControllers.putIfAbsent(roomId, () => {}).add(controller);
        scheduleMicrotask(() {
          if (!controller.isClosed) controller.add(_snapshotNotice(roomId));
        });
      },
      onCancel: () async {
        _noticeControllers[roomId]?.remove(controller);
        if (_noticeControllers[roomId]?.isEmpty ?? false) {
          _noticeControllers.remove(roomId);
        }
        if (!controller.isClosed) await controller.close();
      },
    );
    return controller.stream;
  }

  void emitRoomsError(Object error) {
    for (final c in List.of(_roomsControllers)) {
      if (!c.isClosed) c.addError(error);
    }
  }

  void emitNoticeError(String roomId, Object error) {
    for (final c in List.of(
      _noticeControllers[roomId] ??
          const <StreamController<Map<String, Object?>?>>{},
    )) {
      if (!c.isClosed) c.addError(error);
    }
  }

  Map<String, Object?> _resolveTimestamps(Map<String, Object?> raw) {
    final resolved = <String, Object?>{};
    for (final entry in raw.entries) {
      if (entry.value is Map && (entry.value as Map)['.sv'] == 'timestamp') {
        _clockMillis += 1000;
        resolved[entry.key] = _clockMillis;
      } else {
        resolved[entry.key] = entry.value;
      }
    }
    return resolved;
  }

  void pushMembersSnapshot(
    String roomId,
    Map<String, Map<String, Object?>> members,
  ) {
    _members[roomId] = {
      for (final e in members.entries) e.key: Map<String, Object?>.of(e.value),
    };
    final snap = _snapshotMembers(roomId);
    for (final c in List.of(
      _memberControllers[roomId] ??
          const <StreamController<Map<String, Object?>>>{},
    )) {
      if (!c.isClosed) c.add(snap);
    }
  }

  @override
  Future<void> updateMultiPath(Map<String, Object?> updates) async {
    final pause = pauseNextUpdate;
    pauseNextUpdate = null;
    if (pause != null) {
      await pause.future;
    }
    if (failNextUpdate) {
      failNextUpdate = false;
      throw StateError('Simulated RTDB write failure');
    }
    updatesLog.add(Map<String, Object?>.of(updates));
    if (suppressAutoBroadcast) {
      return;
    }

    var roomsChanged = false;
    final changedMemberRooms = <String>{};
    final changedNoticeRooms = <String>{};

    for (final entry in updates.entries) {
      final segments = entry.key.split('/').where((s) => s.isNotEmpty).toList();
      if (segments.length == 2 && segments[0] == 'rooms') {
        final roomId = segments[1];
        if (entry.value == null) {
          _rooms.remove(roomId);
        } else {
          _rooms[roomId] = _resolveTimestamps(
            Map<String, Object?>.from(entry.value! as Map),
          );
        }
        roomsChanged = true;
      } else if (segments.length == 3 && segments[0] == 'roomMembers') {
        final roomId = segments[1];
        final uid = segments[2];
        if (entry.value == null) {
          _members[roomId]?.remove(uid);
        } else {
          _members.putIfAbsent(roomId, () => {})[uid] =
              Map<String, Object?>.from(entry.value! as Map);
        }
        changedMemberRooms.add(roomId);
      } else if (segments.length == 2 && segments[0] == 'roomNotices') {
        final roomId = segments[1];
        if (entry.value == null) {
          _notices.remove(roomId);
        } else {
          _notices[roomId] = _resolveTimestamps(
            Map<String, Object?>.from(entry.value! as Map),
          );
        }
        changedNoticeRooms.add(roomId);
      }
    }

    if (roomsChanged) {
      final snap = _snapshotRooms();
      for (final c in List.of(_roomsControllers)) {
        if (!c.isClosed) c.add(snap);
      }
    }
    for (final roomId in changedMemberRooms) {
      final snap = _snapshotMembers(roomId);
      for (final c in List.of(
        _memberControllers[roomId] ??
            const <StreamController<Map<String, Object?>>>{},
      )) {
        if (!c.isClosed) c.add(snap);
      }
      final prefix = '$roomId/';
      for (final entry in List.of(_ownMemberControllers.entries)) {
        if (entry.key.startsWith(prefix)) {
          final uid = entry.key.substring(prefix.length);
          final ownSnap = _snapshotOwnMember(roomId, uid);
          for (final c in List.of(entry.value)) {
            if (!c.isClosed) c.add(ownSnap);
          }
        }
      }
    }
    for (final roomId in changedNoticeRooms) {
      final snap = _snapshotNotice(roomId);
      for (final c in List.of(
        _noticeControllers[roomId] ??
            const <StreamController<Map<String, Object?>?>>{},
      )) {
        if (!c.isClosed) c.add(snap);
      }
    }
  }
}

Future<void> _flushStreams() async {
  await Future<void>.delayed(Duration.zero);
  await Future<void>.delayed(Duration.zero);
  await Future<void>.delayed(Duration.zero);
}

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

      expect(
        parseStudyRoomMap('room_bad', {'roomName': '   ', 'ownerId': 'u'}),
        isNull,
      );
      expect(
        parseStudyRoomMap('room_bad_owner', {
          'roomName': 'Valid',
          'ownerId': '   ',
        }),
        isNull,
      );
      expect(parseStudyRoomMap('room_bad2', 'not_a_map'), isNull);
    });

    test('parses RoomMember, RoomNotice, and UserProfile safely', () {
      final owner = parseRoomMemberMap('uid_1', <Object?, Object?>{
        'role': 'owner',
      });
      final member = parseRoomMemberMap('uid_2', <Object?, Object?>{
        'uid': 'uid_2',
        'role': 'member',
      });
      final deputy = parseRoomMemberMap('uid_4', <Object?, Object?>{
        'uid': 'uid_4',
        'role': 'deputy',
      });
      expect(owner?.uid, 'uid_1');
      expect(owner?.role, RoomRole.owner);
      expect(member?.uid, 'uid_2');
      expect(member?.role, RoomRole.member);
      expect(deputy?.uid, 'uid_4');
      expect(deputy?.role, RoomRole.member);
      expect(parseRoomMemberMap('uid_3', {'role': 'invalid'}), isNull);

      final notice = parseRoomNoticeMap('room_1', <Object?, Object?>{
        'content': 'Họp nhóm 20h',
        'updatedBy': 'uid_1',
        'updatedAt': 1764000050000,
      });
      expect(notice?.roomId, 'room_1');
      expect(notice?.content, 'Họp nhóm 20h');
      expect(parseRoomNoticeMap('room_1', null), isNull);
      expect(
        parseRoomNoticeMap('room_1', {'content': '   ', 'updatedBy': 'uid_1'}),
        isNull,
      );

      final profile = parseUserProfileMap('uid_1', <Object?, Object?>{
        'displayName': 'Minh An',
      });
      expect(profile?.uid, 'uid_1');
      expect(profile?.displayName, 'Minh An');
      expect(profile?.avatarId, UserProfile.defaultAvatarId);
    });
  });

  group('RoomRepository with RoomRemoteGateway', () {
    test('loadRooms syncs rooms, profiles, members, and only subscribes to notices of joined rooms', () async {
      final gateway = FakeRoomRemoteGateway(
        initialRooms: {
          'room_joined': {
            'roomId': 'room_joined',
            'roomName': 'Flutter nâng cao',
            'subject': 'Mobile',
            'description': 'Nhóm 3',
            'ownerId': 'uid_owner',
            'createdAt': 1764000010000,
          },
          'room_other': {
            'roomId': 'room_other',
            'roomName': 'Cơ sở dữ liệu',
            'subject': 'SQL',
            'description': '',
            'ownerId': 'uid_owner',
            'createdAt': 1764000020000,
          },
        },
        initialMembers: {
          'room_joined': {
            'uid_owner': {'uid': 'uid_owner', 'role': 'owner'},
            'uid_me': {'uid': 'uid_me', 'role': 'member'},
          },
          'room_other': {
            'uid_owner': {'uid': 'uid_owner', 'role': 'owner'},
          },
        },
        initialNotices: {
          'room_joined': {
            'roomId': 'room_joined',
            'content': 'Nộp bài thứ 6',
            'updatedBy': 'uid_owner',
            'updatedAt': 1764000030000,
          },
          'room_other': {
            'roomId': 'room_other',
            'content': 'Thông báo nội bộ phòng khác',
            'updatedBy': 'uid_owner',
            'updatedAt': 1764000030000,
          },
        },
        initialProfiles: {
          'uid_owner': {
            'uid': 'uid_owner',
            'displayName': 'Hải Bình',
            'avatarId': 'avatar_2',
          },
        },
      );

      final repository = RoomRepository(
        remoteGateway: gateway,
        activeUserId: 'uid_me',
      );
      addTearDown(repository.dispose);

      await repository.loadRooms();
      await _flushStreams();

      expect(repository.loadStatus, RoomsLoadStatus.loaded);
      expect(repository.rooms.map((r) => r.roomId), [
        'room_other',
        'room_joined',
      ]);
      expect(repository.displayNameOf('uid_owner'), 'Hải Bình');
      expect(repository.avatarIdOf('uid_owner'), 'avatar_2');
      expect(repository.memberCountOf('room_joined'), 2);
      expect(gateway.activeMemberListenersFor('room_joined'), 1);
      expect(gateway.activeMemberListenersFor('room_other'), 0);
      expect(gateway.activeOwnMemberListenersFor('room_joined', 'uid_me'), 1);
      expect(gateway.activeOwnMemberListenersFor('room_other', 'uid_me'), 1);
      expect(gateway.activeNoticeListenersFor('room_joined'), 1);
      expect(gateway.activeNoticeListenersFor('room_other'), 0);
      expect(
        repository.pinnedNoticeOf('room_joined')?.content,
        'Nộp bài thứ 6',
      );
      expect(repository.pinnedNoticeOf('room_other'), isNull);
    });

    test('createRoomAsync writes atomic multi-path with server timestamp and deduplicates server echo', () async {
      final gateway = FakeRoomRemoteGateway();
      final repository = RoomRepository(
        remoteGateway: gateway,
        activeUserId: 'uid_owner',
      );
      addTearDown(repository.dispose);

      await repository.loadRooms();
      await _flushStreams();

      expect(
        () => repository.createRoom(
          roomName: 'Sync call',
          subject: '',
          description: '',
          ownerId: 'uid_owner',
        ),
        throwsUnsupportedError,
      );

      final created = await repository.createRoomAsync(
        const CreateRoomInput(
          roomName: '  Lập trình di động  ',
          subject: '  Flutter ',
          description: '  Đồ án  ',
          ownerId: 'uid_owner',
        ),
      );
      await _flushStreams();

      expect(created.roomId, 'room_remote_1');
      expect(gateway.updatesLog, hasLength(1));
      final payload = gateway.updatesLog.single;
      expect(payload['rooms/room_remote_1'], {
        'roomId': 'room_remote_1',
        'roomName': 'Lập trình di động',
        'subject': 'Flutter',
        'description': 'Đồ án',
        'ownerId': 'uid_owner',
        'createdAt': kServerTimestampPlaceholder,
      });
      expect(payload['roomMembers/room_remote_1/uid_owner'], {
        'uid': 'uid_owner',
        'role': 'owner',
      });

      expect(
        repository.rooms.where((r) => r.roomId == 'room_remote_1'),
        hasLength(1),
      );
      expect(
        repository.rooms.single.createdAt.millisecondsSinceEpoch,
        greaterThan(1764000000000),
      );
      expect(
        repository.memberOf('room_remote_1', 'uid_owner')?.role,
        RoomRole.owner,
      );
    });

    test('joinRoom, leaveRoom, and updatePinnedNotice update multi-path and manage notice subscriptions', () async {
      final gateway = FakeRoomRemoteGateway(
        initialRooms: {
          'room_1': {
            'roomId': 'room_1',
            'roomName': 'Mạng máy tính',
            'subject': 'Net',
            'description': '',
            'ownerId': 'uid_owner',
            'createdAt': 1764000010000,
          },
        },
        initialMembers: {
          'room_1': {
            'uid_owner': {'uid': 'uid_owner', 'role': 'owner'},
          },
        },
        initialNotices: {
          'room_1': {
            'roomId': 'room_1',
            'content': 'Lịch thi giữa kỳ',
            'updatedBy': 'uid_owner',
            'updatedAt': 1764000020000,
          },
        },
      );

      final memberRepo = RoomRepository(
        remoteGateway: gateway,
        activeUserId: 'uid_student',
      );
      addTearDown(memberRepo.dispose);
      await memberRepo.loadRooms();
      await _flushStreams();

      expect(gateway.activeMemberListenersFor('room_1'), 0);
      expect(gateway.activeNoticeListenersFor('room_1'), 0);
      expect(memberRepo.pinnedNoticeOf('room_1'), isNull);

      await memberRepo.joinRoom('room_1', currentUserId: 'uid_student');
      await _flushStreams();
      expect(gateway.updatesLog.last, {
        'roomMembers/room_1/uid_student': {
          'uid': 'uid_student',
          'role': 'member',
        },
      });
      expect(gateway.activeMemberListenersFor('room_1'), 1);
      expect(gateway.activeNoticeListenersFor('room_1'), 1);
      expect(memberRepo.pinnedNoticeOf('room_1')?.content, 'Lịch thi giữa kỳ');

      await memberRepo.leaveRoom('room_1', currentUserId: 'uid_student');
      await _flushStreams();
      expect(gateway.updatesLog.last, {'roomMembers/room_1/uid_student': null});
      expect(gateway.activeMemberListenersFor('room_1'), 0);
      expect(gateway.activeNoticeListenersFor('room_1'), 0);
      expect(memberRepo.pinnedNoticeOf('room_1'), isNull);

      final ownerRepo = RoomRepository(
        remoteGateway: gateway,
        activeUserId: 'uid_owner',
      );
      addTearDown(ownerRepo.dispose);
      await ownerRepo.loadRooms();
      await _flushStreams();

      await ownerRepo.updatePinnedNotice(
        'room_1',
        currentUserId: 'uid_owner',
        content: '  Đổi phòng học sang B203  ',
      );
      await _flushStreams();
      expect(gateway.updatesLog.last, {
        'roomNotices/room_1': {
          'roomId': 'room_1',
          'content': 'Đổi phòng học sang B203',
          'updatedBy': 'uid_owner',
          'updatedAt': kServerTimestampPlaceholder,
        },
      });
      expect(
        ownerRepo.pinnedNoticeOf('room_1')?.content,
        'Đổi phòng học sang B203',
      );

      await ownerRepo.clearPinnedNotice('room_1', currentUserId: 'uid_owner');
      await _flushStreams();
      expect(gateway.updatesLog.last, {'roomNotices/room_1': null});
      expect(ownerRepo.pinnedNoticeOf('room_1'), isNull);
    });

    test('handles permission-denied on notice stream without breaking loadStatus and retry recovers from rooms stream error', () async {
      final gateway = FakeRoomRemoteGateway(
        initialRooms: {
          'room_1': {
            'roomId': 'room_1',
            'roomName': 'AI cơ bản',
            'subject': 'AI',
            'description': '',
            'ownerId': 'uid_owner',
            'createdAt': 1764000010000,
          },
        },
        initialMembers: {
          'room_1': {
            'uid_owner': {'uid': 'uid_owner', 'role': 'owner'},
          },
        },
        initialNotices: {
          'room_1': {
            'roomId': 'room_1',
            'content': 'Ghim ban đầu',
            'updatedBy': 'uid_owner',
            'updatedAt': 1764000020000,
          },
        },
      );

      final repository = RoomRepository(
        remoteGateway: gateway,
        activeUserId: 'uid_owner',
      );
      addTearDown(repository.dispose);

      await repository.loadRooms();
      await _flushStreams();
      expect(repository.pinnedNoticeOf('room_1')?.content, 'Ghim ban đầu');

      gateway.emitNoticeError('room_1', Exception('permission-denied'));
      await _flushStreams();
      expect(repository.loadStatus, RoomsLoadStatus.loaded);
      expect(repository.pinnedNoticeOf('room_1'), isNull);
      expect(gateway.activeNoticeListenersFor('room_1'), 0);

      gateway.emitRoomsError(Exception('network-down'));
      await _flushStreams();
      expect(repository.loadStatus, RoomsLoadStatus.error);

      await repository.loadRooms();
      await _flushStreams();
      expect(repository.loadStatus, RoomsLoadStatus.loaded);
      expect(repository.rooms, hasLength(1));
    });

    test('setActiveUser and dispose cancel all remote subscriptions and clear previous session data', () async {
      final gateway = FakeRoomRemoteGateway(
        initialRooms: {
          'room_1': {
            'roomId': 'room_1',
            'roomName': 'An toàn thông tin',
            'subject': 'Security',
            'description': '',
            'ownerId': 'uid_a',
            'createdAt': 1764000010000,
          },
        },
        initialMembers: {
          'room_1': {
            'uid_a': {'uid': 'uid_a', 'role': 'owner'},
          },
        },
        initialNotices: {
          'room_1': {
            'roomId': 'room_1',
            'content': 'Mật mã học',
            'updatedBy': 'uid_a',
            'updatedAt': 1764000020000,
          },
        },
        initialProfiles: {
          'uid_a': {'uid': 'uid_a', 'displayName': 'Sinh viên A'},
        },
      );

      final repository = RoomRepository(
        remoteGateway: gateway,
        activeUserId: 'uid_a',
      );

      await repository.loadRooms();
      await _flushStreams();
      expect(gateway.totalActiveListeners, greaterThan(0));
      expect(repository.rooms, hasLength(1));
      expect(repository.pinnedNoticeOf('room_1'), isNotNull);

      repository.setActiveUser('uid_b');
      await _flushStreams();
      expect(gateway.totalActiveListeners, 0);
      expect(repository.rooms, isEmpty);
      expect(repository.pinnedNoticeOf('room_1'), isNull);
      expect(repository.profileOf('uid_a'), isNull);
      expect(repository.loadStatus, RoomsLoadStatus.idle);

      await repository.loadRooms();
      await _flushStreams();
      expect(gateway.activeNoticeListenersFor('room_1'), 0);

      repository.setActiveUser(null);
      await _flushStreams();
      expect(gateway.totalActiveListeners, 0);
      expect(repository.rooms, isEmpty);

      repository.dispose();
      expect(gateway.totalActiveListeners, 0);
    });

    testWidgets(
      'loadRooms is idempotent when already loaded and HomeScreen -> RoomsScreen push keeps live streams without FlutterError',
      (tester) async {
        final gateway = FakeRoomRemoteGateway(
          initialRooms: {
            'room_1': {
              'roomId': 'room_1',
              'roomName': 'Kiến trúc máy tính',
              'subject': 'CS',
              'description': '',
              'ownerId': 'uid_me',
              'createdAt': 1764000010000,
            },
          },
          initialMembers: {
            'room_1': {
              'uid_me': {'uid': 'uid_me', 'role': 'owner'},
            },
          },
        );
        final repository = RoomRepository(
          remoteGateway: gateway,
          activeUserId: 'uid_me',
        );
        addTearDown(repository.dispose);

        await tester.pumpWidget(
          MaterialApp(
            home: HomeScreen(repository: repository, currentUserId: 'uid_me'),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Kiến trúc máy tính'), findsOneWidget);
        expect(gateway.watchRoomsSubscribeCount, 1);

        await tester.tap(find.widgetWithText(OutlinedButton, 'Phòng học'));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.byType(RoomsScreen), findsOneWidget);
        expect(find.text('Kiến trúc máy tính'), findsOneWidget);
        expect(gateway.watchRoomsSubscribeCount, 1);
      },
    );

    test('in-flight updateMultiPath survives concurrent member map replacement and does not leak into switched session', () async {
      final gateway = FakeRoomRemoteGateway(
        initialRooms: {
          'room_1': {
            'roomId': 'room_1',
            'roomName': 'Phân tích thiết kế',
            'subject': 'SE',
            'description': '',
            'ownerId': 'uid_a',
            'createdAt': 1764000010000,
          },
        },
        initialMembers: {
          'room_1': {
            'uid_a': {'uid': 'uid_a', 'role': 'owner'},
          },
        },
      );
      final repository = RoomRepository(
        remoteGateway: gateway,
        activeUserId: 'uid_a',
      );
      addTearDown(repository.dispose);
      await repository.loadRooms();
      await _flushStreams();

      gateway.suppressAutoBroadcast = true;
      final joinGate = Completer<void>();
      gateway.pauseNextUpdate = joinGate;
      final joinFuture = repository.joinRoom(
        'room_1',
        currentUserId: 'uid_student',
      );

      gateway.pushMembersSnapshot('room_1', {
        'uid_a': {'uid': 'uid_a', 'role': 'owner'},
        'uid_peer': {'uid': 'uid_peer', 'role': 'member'},
      });
      await _flushStreams();

      joinGate.complete();
      await joinFuture;
      expect(repository.memberOf('room_1', 'uid_student'), isNotNull);

      final createGate = Completer<void>();
      gateway.pauseNextUpdate = createGate;
      final createFuture = repository.createRoomAsync(
        const CreateRoomInput(
          roomName: 'Phòng của A',
          subject: 'SE',
          description: '',
          ownerId: 'uid_a',
        ),
      );

      repository.setActiveUser('uid_b');
      createGate.complete();
      await createFuture;

      expect(repository.rooms, isEmpty);
      expect(repository.loadStatus, RoomsLoadStatus.idle);
    });
  });
}

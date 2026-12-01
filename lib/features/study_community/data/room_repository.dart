import 'dart:async';

import 'package:flutter/widgets.dart';

import '../domain/study_community_contract.dart';
import '../domain/study_room_models.dart';
import 'room_remote_gateway.dart';

String? _normalizeUid(String? uid) {
  final trimmed = uid?.trim() ?? '';
  return trimmed.isEmpty ? null : trimmed;
}

class RoomRepository extends ChangeNotifier implements StudyCommunityContract {
  RoomRepository({
    List<StudyRoom> initialRooms = const [],
    Map<String, List<RoomMember>> initialMembers = const {},
    Map<String, RoomNotice> initialNotices = const {},
    Map<String, UserProfile> profiles = const {},
    this.onLoad,
    this._remoteGateway,
    String? activeUserId,
  }) : _rooms = List.of(initialRooms),
       _profiles = Map.of(profiles),
       _activeUserId = _normalizeUid(activeUserId) {
    for (final entry in initialMembers.entries) {
      _membersByRoom[entry.key] = {
        for (final member in entry.value) member.uid: member,
      };
    }
    _noticesByRoom.addAll(initialNotices);
  }

  final List<StudyRoom> _rooms;
  final _membersByRoom = <String, Map<String, RoomMember>>{};
  final _noticesByRoom = <String, RoomNotice>{};
  final Map<String, UserProfile> _profiles;
  final Future<void> Function()? onLoad;
  final RoomRemoteGateway? _remoteGateway;

  String? _activeUserId;
  StreamSubscription<Map<String, Object?>>? _roomsSub;
  StreamSubscription<Map<String, Object?>>? _profilesSub;
  final _memberSubs = <String, StreamSubscription<Map<String, Object?>>>{};
  final _ownMemberSubs = <String, StreamSubscription<Map<String, Object?>?>>{};
  final _noticeSubs = <String, StreamSubscription<Map<String, Object?>?>>{};
  Completer<void>? _pendingInitialLoad;
  bool _disposed = false;

  int _nextRoomNumber = 1;
  RoomsLoadStatus _loadStatus = RoomsLoadStatus.idle;

  List<StudyRoom> get rooms => List.unmodifiable(_rooms);
  RoomsLoadStatus get loadStatus => _loadStatus;
  String? get activeUserId => _activeUserId;

  void _safeNotifyListeners() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  void _completePendingLoad() {
    final pending = _pendingInitialLoad;
    if (pending != null && !pending.isCompleted) {
      pending.complete();
    }
    _pendingInitialLoad = null;
  }

  void _cancelAllRemoteSubscriptions() {
    _completePendingLoad();
    final roomsSub = _roomsSub;
    _roomsSub = null;
    if (roomsSub != null) {
      unawaited(roomsSub.cancel());
    }

    final profilesSub = _profilesSub;
    _profilesSub = null;
    if (profilesSub != null) {
      unawaited(profilesSub.cancel());
    }

    for (final sub in _memberSubs.values) {
      unawaited(sub.cancel());
    }
    _memberSubs.clear();

    for (final sub in _ownMemberSubs.values) {
      unawaited(sub.cancel());
    }
    _ownMemberSubs.clear();

    for (final sub in _noticeSubs.values) {
      unawaited(sub.cancel());
    }
    _noticeSubs.clear();
  }

  void setActiveUser(String? uid) {
    final normalized = _normalizeUid(uid);
    if (_activeUserId == normalized) return;
    _activeUserId = normalized;

    if (_remoteGateway != null) {
      _cancelAllRemoteSubscriptions();
      _rooms.clear();
      _membersByRoom.clear();
      _noticesByRoom.clear();
      _profiles.clear();
      _loadStatus = RoomsLoadStatus.idle;
    }
    _safeNotifyListeners();
  }

  bool _canReadNotice(String roomId) {
    final uid = _activeUserId;
    if (uid == null) return false;
    final room = roomOf(roomId);
    if (room == null) return false;
    return room.ownerId == uid || memberOf(roomId, uid) != null;
  }

  void _syncNoticeSubscriptionForRoom(String roomId) {
    final gateway = _remoteGateway;
    if (gateway == null) return;

    if (_canReadNotice(roomId)) {
      if (_roomsSub == null || _noticeSubs.containsKey(roomId)) return;
      _noticeSubs[roomId] = gateway
          .watchRoomNoticeMap(roomId)
          .listen(
            (rawNotice) {
              final parsed = parseRoomNoticeMap(roomId, rawNotice);
              if (parsed == null) {
                _noticesByRoom.remove(roomId);
              } else {
                _noticesByRoom[roomId] = parsed;
              }
              _safeNotifyListeners();
            },
            onError: (Object _) {
              final sub = _noticeSubs.remove(roomId);
              if (sub != null) {
                unawaited(sub.cancel());
              }
              _noticesByRoom.remove(roomId);
              _safeNotifyListeners();
            },
          );
    } else {
      final sub = _noticeSubs.remove(roomId);
      if (sub != null) {
        unawaited(sub.cancel());
      }
      if (_noticesByRoom.remove(roomId) != null) {
        _safeNotifyListeners();
      }
    }
  }

  void _ensureOwnMemberSubscription(String roomId) {
    final gateway = _remoteGateway;
    final uid = _activeUserId;
    if (gateway == null ||
        uid == null ||
        _roomsSub == null ||
        _ownMemberSubs.containsKey(roomId)) {
      return;
    }

    _ownMemberSubs[roomId] = gateway
        .watchOwnRoomMemberMap(roomId, uid)
        .listen(
          (rawMember) {
            final parsed = parseRoomMemberMap(uid, rawMember);
            if (parsed == null) {
              _membersByRoom[roomId]?.remove(uid);
            } else {
              _membersByRoom.putIfAbsent(roomId, () => {})[uid] = parsed;
            }
            _syncMemberSubscriptionForRoom(roomId);
            _syncNoticeSubscriptionForRoom(roomId);
            _safeNotifyListeners();
          },
          onError: (Object _) {
            final sub = _ownMemberSubs.remove(roomId);
            if (sub != null) {
              unawaited(sub.cancel());
            }
          },
        );
  }

  void _syncMemberSubscriptionForRoom(String roomId) {
    final gateway = _remoteGateway;
    if (gateway == null) return;

    if (_canReadNotice(roomId)) {
      if (_roomsSub == null || _memberSubs.containsKey(roomId)) return;
      _memberSubs[roomId] = gateway
          .watchRoomMembersMap(roomId)
          .listen(
            (rawMembers) {
              final parsed = <String, RoomMember>{};
              for (final entry in rawMembers.entries) {
                final member = parseRoomMemberMap(entry.key, entry.value);
                if (member != null) {
                  parsed[member.uid] = member;
                }
              }
              _membersByRoom[roomId] = parsed;
              _syncMemberSubscriptionForRoom(roomId);
              _syncNoticeSubscriptionForRoom(roomId);
              _safeNotifyListeners();
            },
            onError: (Object _) {
              final sub = _memberSubs.remove(roomId);
              if (sub != null) {
                unawaited(sub.cancel());
              }
            },
          );
    } else {
      final sub = _memberSubs.remove(roomId);
      if (sub != null) {
        unawaited(sub.cancel());
      }
    }
  }

  void _applyRoomsSnapshot(Map<String, Object?> rawRooms) {
    final parsed = <StudyRoom>[];
    for (final entry in rawRooms.entries) {
      final room = parseStudyRoomMap(entry.key, entry.value);
      if (room != null) {
        parsed.add(room);
      }
    }
    parsed.sort((a, b) {
      final timeCompare = b.createdAt.compareTo(a.createdAt);
      if (timeCompare != 0) return timeCompare;
      return b.roomId.compareTo(a.roomId);
    });

    _rooms
      ..clear()
      ..addAll(parsed);

    final activeIds = {for (final room in _rooms) room.roomId};
    final staleOwnMemberIds = _ownMemberSubs.keys
        .where((id) => !activeIds.contains(id))
        .toList();
    for (final staleId in staleOwnMemberIds) {
      final sub = _ownMemberSubs.remove(staleId);
      if (sub != null) unawaited(sub.cancel());
    }

    final staleMemberIds = _memberSubs.keys
        .where((id) => !activeIds.contains(id))
        .toList();
    for (final staleId in staleMemberIds) {
      final sub = _memberSubs.remove(staleId);
      if (sub != null) unawaited(sub.cancel());
      _membersByRoom.remove(staleId);
    }

    final staleNoticeIds = _noticeSubs.keys
        .where((id) => !activeIds.contains(id))
        .toList();
    for (final staleId in staleNoticeIds) {
      final sub = _noticeSubs.remove(staleId);
      if (sub != null) unawaited(sub.cancel());
      _noticesByRoom.remove(staleId);
    }

    for (final room in _rooms) {
      _ensureOwnMemberSubscription(room.roomId);
      _syncMemberSubscriptionForRoom(room.roomId);
      _syncNoticeSubscriptionForRoom(room.roomId);
    }
  }

  void _upsertRoomLocally(StudyRoom room) {
    final index = _rooms.indexWhere(
      (existing) => existing.roomId == room.roomId,
    );
    if (index >= 0) {
      _rooms[index] = room;
    } else {
      _rooms.insert(0, room);
    }
  }

  RoomMember? memberOf(String roomId, String uid) =>
      _membersByRoom[roomId]?[uid];

  StudyRoom? roomOf(String roomId) {
    for (final room in _rooms) {
      if (room.roomId == roomId) return room;
    }
    return null;
  }

  int memberCountOf(String roomId) => _membersByRoom[roomId]?.length ?? 0;

  StudyRoom _requireRoom(String roomId, String uid) {
    final room = roomOf(roomId);
    if (room == null) {
      throw const RoomMembershipException('Phòng không còn tồn tại.');
    }
    if (uid.trim().isEmpty) {
      throw const RoomMembershipException('Không xác định được tài khoản.');
    }
    return room;
  }

  @override
  Future<void> joinRoom(String roomId, {required String currentUserId}) async {
    final room = _requireRoom(roomId, currentUserId);
    final uid = currentUserId.trim();
    if (memberOf(roomId, uid) != null) return;

    final role = room.ownerId == uid ? RoomRole.owner : RoomRole.member;
    final sessionUser = _activeUserId;
    final gateway = _remoteGateway;
    if (gateway != null) {
      await gateway.updateMultiPath({
        'roomMembers/$roomId/$uid': {
          'uid': uid,
          'role': role == RoomRole.owner ? 'owner' : 'member',
        },
      });
      if (_disposed || _activeUserId != sessionUser) return;
    }

    _membersByRoom.putIfAbsent(roomId, () => {})[uid] = RoomMember(
      uid: uid,
      role: role,
    );
    if (gateway != null) {
      _syncMemberSubscriptionForRoom(roomId);
      _syncNoticeSubscriptionForRoom(roomId);
    }
    _safeNotifyListeners();
  }

  @override
  Future<void> leaveRoom(String roomId, {required String currentUserId}) async {
    final room = _requireRoom(roomId, currentUserId);
    final uid = currentUserId.trim();
    if (room.ownerId == uid || memberOf(roomId, uid)?.role == RoomRole.owner) {
      throw const RoomMembershipException('Chủ phòng không thể rời phòng.');
    }

    final sessionUser = _activeUserId;
    final gateway = _remoteGateway;
    if (gateway != null) {
      await gateway.updateMultiPath({'roomMembers/$roomId/$uid': null});
      if (_disposed || _activeUserId != sessionUser) return;
    }

    final removed = _membersByRoom[roomId]?.remove(uid) != null;
    if (gateway != null) {
      _syncMemberSubscriptionForRoom(roomId);
      _syncNoticeSubscriptionForRoom(roomId);
    }
    if (removed) {
      _safeNotifyListeners();
    }
  }

  void requireMembership(String roomId, {required String currentUserId}) {
    _requireRoom(roomId, currentUserId);
    if (memberOf(roomId, currentUserId.trim()) == null) {
      throw const RoomMembershipException(
        'Bạn cần tham gia phòng trước khi vào thảo luận.',
      );
    }
  }

  UserProfile? profileOf(String uid) => _profiles[uid];

  String displayNameOf(String uid) =>
      profileOf(uid)?.displayName ?? 'Người dùng ẩn danh';

  String creatorNameOf(StudyRoom room) => displayNameOf(room.ownerId);

  String avatarIdOf(String uid) {
    final avatarId = profileOf(uid)?.avatarId.trim() ?? '';
    return avatarId.isEmpty ? UserProfile.defaultAvatarId : avatarId;
  }

  List<RoomMember> membersOf(String roomId) {
    final room = roomOf(roomId);
    final members = _membersByRoom[roomId];
    if (room == null || members == null || members.isEmpty) {
      return const [];
    }

    final sorted = members.values.toList()
      ..sort((a, b) {
        final aIsOwner = a.role == RoomRole.owner || a.uid == room.ownerId;
        final bIsOwner = b.role == RoomRole.owner || b.uid == room.ownerId;
        if (aIsOwner != bIsOwner) return aIsOwner ? -1 : 1;

        final nameCompare = displayNameOf(a.uid)
            .toLowerCase()
            .compareTo(displayNameOf(b.uid).toLowerCase());
        if (nameCompare != 0) return nameCompare;

        return a.uid.compareTo(b.uid);
      });
    return List.unmodifiable(sorted);
  }

  @override
  Stream<List<RoomMember>> watchRoomMembers(String roomId) {
    late final StreamController<List<RoomMember>> controller;
    void emit() {
      if (!controller.isClosed) {
        controller.add(membersOf(roomId));
      }
    }

    controller = StreamController<List<RoomMember>>(
      onListen: () {
        emit();
        addListener(emit);
      },
      onCancel: () async {
        removeListener(emit);
        if (!controller.isClosed) {
          await controller.close();
        }
      },
    );
    return controller.stream;
  }

  bool _isOwner(StudyRoom room, String uid) =>
      room.ownerId == uid || memberOf(room.roomId, uid)?.role == RoomRole.owner;

  RoomNotice? pinnedNoticeOf(String roomId) =>
      roomOf(roomId) == null ? null : _noticesByRoom[roomId];

  @override
  Stream<RoomNotice?> watchPinnedNotice(String roomId) {
    late final StreamController<RoomNotice?> controller;
    void emit() {
      if (!controller.isClosed) {
        controller.add(pinnedNoticeOf(roomId));
      }
    }

    controller = StreamController<RoomNotice?>(
      onListen: () {
        emit();
        addListener(emit);
      },
      onCancel: () async {
        removeListener(emit);
        if (!controller.isClosed) {
          await controller.close();
        }
      },
    );
    return controller.stream;
  }

  @override
  Future<void> updatePinnedNotice(
    String roomId, {
    required String currentUserId,
    required String content,
  }) async {
    final room = roomOf(roomId);
    if (room == null) {
      throw const RoomNoticeException('Phòng không còn tồn tại.');
    }
    final uid = currentUserId.trim();
    if (uid.isEmpty) {
      throw const RoomNoticeException('Không xác định được tài khoản.');
    }
    if (!_isOwner(room, uid)) {
      throw const RoomNoticeException(
        'Chỉ chủ phòng mới có thể quản lý thông báo ghim.',
      );
    }

    final sessionUser = _activeUserId;
    final trimmed = content.trim();
    if (trimmed.isEmpty) {
      final gateway = _remoteGateway;
      if (gateway != null) {
        await gateway.updateMultiPath({'roomNotices/$roomId': null});
        if (_disposed || _activeUserId != sessionUser) return;
      }
      if (_noticesByRoom.remove(roomId) != null) {
        _safeNotifyListeners();
      }
      return;
    }

    if (trimmed.characters.length > RoomNotice.maxContentLength) {
      throw const RoomNoticeException('Thông báo ghim tối đa 300 ký tự.');
    }

    final gateway = _remoteGateway;
    if (gateway != null) {
      await gateway.updateMultiPath({
        'roomNotices/$roomId': {
          'roomId': roomId,
          'content': trimmed,
          'updatedBy': uid,
          'updatedAt': gateway.serverTimestamp,
        },
      });
      if (_disposed || _activeUserId != sessionUser) return;
    }

    _noticesByRoom[roomId] = RoomNotice(
      roomId: roomId,
      content: trimmed,
      updatedBy: uid,
      updatedAt: DateTime.now().toUtc(),
    );
    _safeNotifyListeners();
  }

  Future<void> clearPinnedNotice(
    String roomId, {
    required String currentUserId,
  }) => updatePinnedNotice(roomId, currentUserId: currentUserId, content: '');

  List<StudyRoom> searchRooms(String query) {
    final normalizedQuery = query.trim().toLowerCase();
    if (normalizedQuery.isEmpty) return rooms;

    return List.unmodifiable(
      _rooms.where((room) {
        return room.roomName.toLowerCase().contains(normalizedQuery) ||
            room.subject.toLowerCase().contains(normalizedQuery);
      }),
    );
  }

  Future<void> loadRooms({bool force = false}) async {
    final gateway = _remoteGateway;
    if (gateway == null) {
      _loadStatus = RoomsLoadStatus.loading;
      _safeNotifyListeners();

      try {
        await onLoad?.call();
        _loadStatus = RoomsLoadStatus.loaded;
      } catch (_) {
        _loadStatus = RoomsLoadStatus.error;
      }
      _safeNotifyListeners();
      return;
    }

    if (!force) {
      final inFlight = _pendingInitialLoad;
      if (inFlight != null) {
        return inFlight.future;
      }
      if (_roomsSub != null && _loadStatus == RoomsLoadStatus.loaded) {
        return;
      }
    }

    _cancelAllRemoteSubscriptions();
    final initialLoad = Completer<void>();
    _pendingInitialLoad = initialLoad;
    _loadStatus = RoomsLoadStatus.loading;
    _safeNotifyListeners();

    try {
      await onLoad?.call();
    } catch (_) {
      _completePendingLoad();
      _loadStatus = RoomsLoadStatus.error;
      _safeNotifyListeners();
      return;
    }

    if (_disposed || _pendingInitialLoad != initialLoad) {
      _completePendingLoad();
      return;
    }

    _profilesSub = gateway.watchProfilesMap().listen(
      (rawProfiles) {
        final parsed = <String, UserProfile>{};
        for (final entry in rawProfiles.entries) {
          final profile = parseUserProfileMap(entry.key, entry.value);
          if (profile != null) {
            parsed[profile.uid] = profile;
          }
        }
        _profiles
          ..clear()
          ..addAll(parsed);
        _safeNotifyListeners();
      },
      onError: (Object _) {
        final sub = _profilesSub;
        _profilesSub = null;
        if (sub != null) unawaited(sub.cancel());
      },
    );

    _roomsSub = gateway.watchRoomsMap().listen(
      (rawRooms) {
        _applyRoomsSnapshot(rawRooms);
        _loadStatus = RoomsLoadStatus.loaded;
        _completePendingLoad();
        _safeNotifyListeners();
      },
      onError: (Object _) {
        _cancelAllRemoteSubscriptions();
        _loadStatus = RoomsLoadStatus.error;
        _safeNotifyListeners();
      },
    );

    return initialLoad.future;
  }

  @override
  Stream<List<StudyRoom>> watchRooms() {
    late final StreamController<List<StudyRoom>> controller;
    void emit() {
      if (!controller.isClosed) {
        controller.add(rooms);
      }
    }

    controller = StreamController<List<StudyRoom>>(
      onListen: () {
        emit();
        addListener(emit);
      },
      onCancel: () async {
        removeListener(emit);
        if (!controller.isClosed) {
          await controller.close();
        }
      },
    );
    return controller.stream;
  }

  @override
  Future<StudyRoom?> getRoom(String roomId) async => roomOf(roomId);

  @override
  Future<StudyRoom> createRoomAsync(CreateRoomInput input) async {
    final gateway = _remoteGateway;
    if (gateway == null) {
      return createRoom(
        roomName: input.roomName,
        subject: input.subject,
        description: input.description,
        ownerId: input.ownerId,
      );
    }

    final trimmedName = input.roomName.trim();
    final trimmedSubject = input.subject.trim();
    final trimmedDescription = input.description.trim();
    final ownerId = input.ownerId.trim();

    if (ownerId.isEmpty) {
      throw ArgumentError.value(
        input.ownerId,
        'ownerId',
        'ownerId must not be empty.',
      );
    }
    if (trimmedName.isEmpty || trimmedName.characters.length > 60) {
      throw ArgumentError.value(
        input.roomName,
        'roomName',
        'roomName must be 1..60 characters.',
      );
    }
    if (trimmedSubject.characters.length > 60) {
      throw ArgumentError.value(
        input.subject,
        'subject',
        'subject must be <= 60 characters.',
      );
    }
    if (trimmedDescription.characters.length > 200) {
      throw ArgumentError.value(
        input.description,
        'description',
        'description must be <= 200 characters.',
      );
    }

    final rawRoomId = gateway.generateRoomId().trim();
    if (rawRoomId.isEmpty) {
      throw StateError('Generated roomId must not be empty.');
    }
    final roomId = rawRoomId.startsWith('room_')
        ? rawRoomId
        : 'room_$rawRoomId';

    final sessionUser = _activeUserId;
    await gateway.updateMultiPath({
      'rooms/$roomId': {
        'roomId': roomId,
        'roomName': trimmedName,
        'subject': trimmedSubject,
        'description': trimmedDescription,
        'ownerId': ownerId,
        'createdAt': gateway.serverTimestamp,
      },
      'roomMembers/$roomId/$ownerId': {'uid': ownerId, 'role': 'owner'},
    });

    final fallbackRoom = StudyRoom(
      roomId: roomId,
      roomName: trimmedName,
      subject: trimmedSubject,
      description: trimmedDescription,
      ownerId: ownerId,
      createdAt: DateTime.now().toUtc(),
    );
    if (_disposed || _activeUserId != sessionUser) {
      return fallbackRoom;
    }

    final optimistic = roomOf(roomId) ?? fallbackRoom;
    _upsertRoomLocally(optimistic);
    _membersByRoom.putIfAbsent(roomId, () => {})[ownerId] = RoomMember(
      uid: ownerId,
      role: RoomRole.owner,
    );
    _loadStatus = RoomsLoadStatus.loaded;
    _ensureOwnMemberSubscription(roomId);
    _syncMemberSubscriptionForRoom(roomId);
    _syncNoticeSubscriptionForRoom(roomId);
    _safeNotifyListeners();
    return roomOf(roomId) ?? optimistic;
  }

  StudyRoom createRoom({
    required String roomName,
    required String subject,
    required String description,
    required String ownerId,
  }) {
    if (_remoteGateway != null) {
      throw UnsupportedError(
        'Use createRoomAsync when remoteGateway is configured.',
      );
    }

    late String roomId;
    do {
      roomId = 'room_${_nextRoomNumber++}';
    } while (_rooms.any((room) => room.roomId == roomId));

    final room = StudyRoom(
      roomId: roomId,
      roomName: roomName.trim(),
      subject: subject.trim(),
      description: description.trim(),
      ownerId: ownerId,
      createdAt: DateTime.now().toUtc(),
    );

    _membersByRoom[room.roomId] = {
      ownerId: RoomMember(uid: ownerId, role: RoomRole.owner),
    };
    _rooms.insert(0, room);
    _loadStatus = RoomsLoadStatus.loaded;
    _safeNotifyListeners();
    return room;
  }

  @override
  void dispose() {
    _disposed = true;
    _cancelAllRemoteSubscriptions();
    super.dispose();
  }
}

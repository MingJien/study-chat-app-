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
  final _requestsByRoom = <String, Map<String, RoomJoinRequest>>{};
  final _invitationsByRoom = <String, Map<String, RoomInvitation>>{};
  final Map<String, UserProfile> _profiles;
  final Future<void> Function()? onLoad;
  final RoomRemoteGateway? _remoteGateway;

  String? _activeUserId;
  StreamSubscription<Map<String, Object?>>? _membershipIndexSub;
  StreamSubscription<Map<String, Object?>>? _invitationIndexSub;
  StreamSubscription<Map<String, Object?>>? _discoverySub;
  final _roomMetadataSubs =
      <String, StreamSubscription<Map<String, Object?>?>>{};
  final _roomMetadata = <String, Map<String, Object?>>{};
  final _indexedMemberships = <String>{};
  final _indexedInvitations = <String>{};
  final _discoverable = <String>{};
  bool _memberIndexLoaded = false;
  bool _inviteIndexLoaded = false;
  int _sessionEpoch = 0;
  StreamSubscription<Map<String, Object?>>? _profilesSub;
  final _memberSubs = <String, StreamSubscription<Map<String, Object?>>>{};
  final _ownMemberSubs = <String, StreamSubscription<Map<String, Object?>?>>{};
  final _noticeSubs = <String, StreamSubscription<Map<String, Object?>?>>{};
  final _ownRequestSubs = <String, StreamSubscription<Map<String, Object?>?>>{};
  final _codeRequestSubs =
      <String, StreamSubscription<Map<String, Object?>?>>{};
  final _roomRequestSubs = <String, StreamSubscription<Map<String, Object?>>>{};
  final _ownInvitationSubs =
      <String, StreamSubscription<Map<String, Object?>?>>{};
  Completer<void>? _pendingInitialLoad;
  bool _disposed = false;

  int _nextRoomNumber = 1;
  RoomsLoadStatus _loadStatus = RoomsLoadStatus.idle;

  List<StudyRoom> get rooms => List.unmodifiable(_rooms);
  RoomsLoadStatus get loadStatus => _loadStatus;
  String? get activeUserId => _activeUserId;
  bool get supportsDiscovery => _remoteGateway is RoomDiscoveryGateway;
  bool isDiscoverable(String roomId) => _discoverable.contains(roomId);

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

  void _clearRemoteState() {
    _rooms.clear();
    _membersByRoom.clear();
    _noticesByRoom.clear();
    _requestsByRoom.clear();
    _invitationsByRoom.clear();
    _profiles.clear();
  }

  void _cancelAllRemoteSubscriptions() {
    _completePendingLoad();
    _sessionEpoch++;
    final membershipSub = _membershipIndexSub;
    _membershipIndexSub = null;
    if (membershipSub != null) unawaited(membershipSub.cancel());
    final invitationSub = _invitationIndexSub;
    _invitationIndexSub = null;
    if (invitationSub != null) unawaited(invitationSub.cancel());
    final discoverySub = _discoverySub;
    _discoverySub = null;
    if (discoverySub != null) unawaited(discoverySub.cancel());
    for (final sub in _roomMetadataSubs.values) {
      unawaited(sub.cancel());
    }
    _roomMetadataSubs.clear();
    _roomMetadata.clear();
    _indexedMemberships.clear();
    _indexedInvitations.clear();
    _discoverable.clear();
    _memberIndexLoaded = false;
    _inviteIndexLoaded = false;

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
    for (final sub in _ownRequestSubs.values) {
      unawaited(sub.cancel());
    }
    _ownRequestSubs.clear();
    for (final sub in _codeRequestSubs.values) {
      unawaited(sub.cancel());
    }
    _codeRequestSubs.clear();
    for (final sub in _roomRequestSubs.values) {
      unawaited(sub.cancel());
    }
    _roomRequestSubs.clear();
    for (final sub in _ownInvitationSubs.values) {
      unawaited(sub.cancel());
    }
    _ownInvitationSubs.clear();
  }

  void setActiveUser(String? uid) {
    final normalized = _normalizeUid(uid);
    if (_activeUserId == normalized) return;
    _activeUserId = normalized;

    if (_remoteGateway != null) {
      _cancelAllRemoteSubscriptions();
      _clearRemoteState();
      _loadStatus = RoomsLoadStatus.idle;
    }
    _safeNotifyListeners();
  }

  bool _canReadNotice(String roomId) {
    final uid = _activeUserId;
    if (uid == null) return false;
    final room = roomOf(roomId);
    if (room == null) return false;
    return memberOf(roomId, uid) != null;
  }

  void _syncNoticeSubscriptionForRoom(String roomId) {
    final gateway = _remoteGateway;
    if (gateway == null) return;

    if (_canReadNotice(roomId)) {
      if (_membershipIndexSub == null || _noticeSubs.containsKey(roomId)) {
        return;
      }
      final sessionUid = _activeUserId;
      _noticeSubs[roomId] = gateway
          .watchRoomNoticeMap(roomId)
          .listen(
            (rawNotice) {
              if (_disposed ||
                  _activeUserId != sessionUid ||
                  !_canReadNotice(roomId)) {
                return;
              }
              final parsed = parseRoomNoticeMap(roomId, rawNotice);
              if (parsed == null) {
                _noticesByRoom.remove(roomId);
              } else {
                _noticesByRoom[roomId] = parsed;
              }
              _safeNotifyListeners();
            },
            onError: (Object _) {
              if (_disposed || _activeUserId != sessionUid) return;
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
        _membershipIndexSub == null ||
        _ownMemberSubs.containsKey(roomId)) {
      return;
    }

    _ownMemberSubs[roomId] = gateway
        .watchOwnRoomMemberMap(roomId, uid)
        .listen(
          (rawMember) {
            if (_disposed || _activeUserId != uid) return;
            final parsed = parseRoomMemberMap(uid, rawMember);
            if (parsed == null) {
              _membersByRoom[roomId]?.remove(uid);
              _indexedMemberships.remove(roomId);
              _reconcileIndexedRooms();
            } else {
              _membersByRoom.putIfAbsent(roomId, () => {})[uid] = parsed;
            }
            _syncMemberSubscriptionForRoom(roomId);
            _syncNoticeSubscriptionForRoom(roomId);
            _safeNotifyListeners();
          },
          onError: (Object _) {
            if (_disposed || _activeUserId != uid) return;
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
      if (_membershipIndexSub == null || _memberSubs.containsKey(roomId)) {
        return;
      }
      final sessionUid = _activeUserId;
      _memberSubs[roomId] = gateway
          .watchRoomMembersMap(roomId)
          .listen(
            (rawMembers) {
              if (_disposed ||
                  _activeUserId != sessionUid ||
                  !_canReadNotice(roomId)) {
                return;
              }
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
              if (_disposed || _activeUserId != sessionUid) return;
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
      // A cancelled private stream must not retain the old roster in memory.
      _membersByRoom.remove(roomId);
    }
  }

  void _syncAdmissionSubscriptions(String roomId) {
    final gateway = _remoteGateway;
    final uid = _activeUserId;
    if (gateway == null || uid == null || _membershipIndexSub == null) return;
    if (!_ownRequestSubs.containsKey(roomId)) {
      _ownRequestSubs[roomId] = gateway
          .watchOwnJoinRequestMap(roomId, uid)
          .listen(
            (raw) {
              if (_disposed || _activeUserId != uid) return;
              final request = parseRoomJoinRequestMap(uid, raw);
              final entries = _requestsByRoom.putIfAbsent(roomId, () => {});
              if (request == null) {
                entries.remove(uid);
              } else {
                entries[uid] = request;
              }
              _safeNotifyListeners();
            },
            onError: (Object _) {
              if (_disposed || _activeUserId != uid) return;
              _ownRequestSubs.remove(roomId);
            },
          );
    }
    if (!_ownInvitationSubs.containsKey(roomId)) {
      _ownInvitationSubs[roomId] = gateway
          .watchOwnInvitationMap(roomId, uid)
          .listen(
            (raw) {
              if (_disposed || _activeUserId != uid) return;
              final invitation = parseRoomInvitationMap(raw);
              final entries = _invitationsByRoom.putIfAbsent(roomId, () => {});
              if (invitation == null) {
                entries.remove(uid);
                _indexedInvitations.remove(roomId);
                _reconcileIndexedRooms();
              } else {
                entries[uid] = invitation;
              }
              _safeNotifyListeners();
            },
            onError: (Object _) {
              if (_disposed || _activeUserId != uid) return;
              _ownInvitationSubs.remove(roomId);
            },
          );
    }
    final isOwner = roomOf(roomId)?.ownerId == uid;
    if (isOwner && !_roomRequestSubs.containsKey(roomId)) {
      _roomRequestSubs[roomId] = gateway
          .watchRoomJoinRequestsMap(roomId)
          .listen(
            (raw) {
              if (_disposed ||
                  _activeUserId != uid ||
                  roomOf(roomId)?.ownerId != uid) {
                return;
              }
              final entries = <String, RoomJoinRequest>{};
              for (final entry in raw.entries) {
                final request = parseRoomJoinRequestMap(entry.key, entry.value);
                if (request != null) entries[entry.key] = request;
              }
              _requestsByRoom[roomId] = entries;
              _safeNotifyListeners();
            },
            onError: (Object _) {
              if (_disposed || _activeUserId != uid) return;
              _roomRequestSubs.remove(roomId);
            },
          );
    } else if (!isOwner) {
      final sub = _roomRequestSubs.remove(roomId);
      if (sub != null) unawaited(sub.cancel());
      _requestsByRoom[roomId]?.removeWhere((key, _) => key != uid);
    }
  }

  void _reconcileIndexedRooms() {
    final gateway = _remoteGateway;
    final uid = _activeUserId;
    if (gateway == null || uid == null) return;
    final indexed = {..._indexedMemberships, ..._indexedInvitations};
    final allowed = {...indexed, ..._discoverable};
    for (final roomId in _roomMetadataSubs.keys.toList()) {
      if (allowed.contains(roomId)) continue;
      unawaited(_roomMetadataSubs.remove(roomId)!.cancel());
      _roomMetadata.remove(roomId);
      _membersByRoom.remove(roomId);
      _noticesByRoom.remove(roomId);
      final ownRequest = _requestsByRoom[roomId]?[uid];
      _requestsByRoom.remove(roomId);
      if (ownRequest != null) _requestsByRoom[roomId] = {uid: ownRequest};
      _invitationsByRoom.remove(roomId);
    }
    _applyRoomsSnapshot(_roomMetadata);
    final epoch = _sessionEpoch;
    for (final roomId in allowed) {
      if (_roomMetadataSubs.containsKey(roomId)) continue;
      _roomMetadataSubs[roomId] = gateway
          .watchRoomMap(roomId)
          .listen(
            (raw) {
              if (_disposed ||
                  _sessionEpoch != epoch ||
                  _activeUserId != uid ||
                  !(_indexedMemberships.contains(roomId) ||
                      _indexedInvitations.contains(roomId) ||
                      _discoverable.contains(roomId))) {
                return;
              }
              if (raw == null || parseStudyRoomMap(roomId, raw) == null) {
                _roomMetadata.remove(roomId);
              } else {
                _roomMetadata[roomId] = raw;
              }
              _applyRoomsSnapshot(_roomMetadata);
              _safeNotifyListeners();
            },
            onError: (Object _) {
              if (_sessionEpoch != epoch || _activeUserId != uid) return;
              final sub = _roomMetadataSubs.remove(roomId);
              if (sub != null) unawaited(sub.cancel());
              _roomMetadata.remove(roomId);
              _applyRoomsSnapshot(_roomMetadata);
              _safeNotifyListeners();
            },
          );
    }
    if (_memberIndexLoaded && _inviteIndexLoaded) {
      _loadStatus = RoomsLoadStatus.loaded;
      _completePendingLoad();
    }
    _safeNotifyListeners();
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

    final activeIds = {
      for (final room in _rooms)
        if (_indexedMemberships.contains(room.roomId) ||
            _indexedInvitations.contains(room.roomId))
          room.roomId,
    };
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

    for (final staleId in {
      ..._ownRequestSubs.keys,
      ..._roomRequestSubs.keys,
      ..._ownInvitationSubs.keys,
    }.where((id) => !activeIds.contains(id)).toList()) {
      for (final subs in [
        _ownRequestSubs,
        _roomRequestSubs,
        _ownInvitationSubs,
      ]) {
        final sub = subs.remove(staleId);
        if (sub != null) unawaited(sub.cancel());
      }
      final uid = _activeUserId;
      final ownRequest = uid == null ? null : _requestsByRoom[staleId]?[uid];
      _requestsByRoom.remove(staleId);
      if (uid != null && ownRequest != null) {
        _requestsByRoom[staleId] = {uid: ownRequest};
      }
      _invitationsByRoom.remove(staleId);
    }

    for (final room in _rooms) {
      if (!activeIds.contains(room.roomId)) continue;
      _ensureOwnMemberSubscription(room.roomId);
      _syncMemberSubscriptionForRoom(room.roomId);
      _syncNoticeSubscriptionForRoom(room.roomId);
      _syncAdmissionSubscriptions(room.roomId);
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

  void _requireSession(String uid) {
    if (_remoteGateway != null && _activeUserId != uid) {
      throw const RoomMembershipException('Phiên đăng nhập đã thay đổi.');
    }
  }

  bool hasJoinRequest(String roomId, String uid) =>
      _requestsByRoom[roomId]?.containsKey(uid) ?? false;

  List<RoomJoinRequest> pendingRequestsOf(String roomId) => List.unmodifiable(
    _requestsByRoom[roomId]?.values ?? const <RoomJoinRequest>[],
  );

  RoomInvitation? invitationOf(String roomId, String uid) =>
      _invitationsByRoom[roomId]?[uid];

  bool hasInvitationIndex(String roomId) =>
      _indexedInvitations.contains(roomId);

  Future<void> setDiscoverable(
    String roomId,
    bool visible, {
    required String currentUserId,
  }) async {
    _requireSession(currentUserId);
    final room = _requireRoom(roomId, currentUserId);
    if (room.ownerId != currentUserId || !supportsDiscovery) {
      throw const RoomMembershipException(
        'Chỉ chủ phòng có thể đổi chế độ khám phá.',
      );
    }
    await _remoteGateway!.updateMultiPath({
      'roomDiscovery/$roomId': visible ? true : null,
    });
  }

  List<String> get unavailableInvitationCodes => List.unmodifiable(
    _indexedInvitations.where((roomId) => roomOf(roomId) == null),
  );

  Future<void> refreshCodeRequestStatus(
    String roomId, {
    required String currentUserId,
  }) async {
    final uid = currentUserId.trim();
    if (!RegExp(r'^room_[A-Za-z0-9_-]{1,100}$').hasMatch(roomId)) {
      throw const RoomMembershipException(
        'Không thể kiểm tra yêu cầu. Vui lòng thử lại.',
      );
    }
    _requireSession(uid);
    final gateway = _remoteGateway;
    if (gateway == null) return;
    final epoch = _sessionEpoch;
    try {
      final raw = await gateway.watchOwnJoinRequestMap(roomId, uid).first;
      if (_disposed || _sessionEpoch != epoch || _activeUserId != uid) return;
      final request = parseRoomJoinRequestMap(uid, raw);
      if (request == null) {
        _requestsByRoom[roomId]?.remove(uid);
      } else {
        _requestsByRoom.putIfAbsent(roomId, () => {})[uid] = request;
      }
      trackCodeRequest(roomId, currentUserId: uid);
      _safeNotifyListeners();
    } catch (_) {
      throw const RoomMembershipException(
        'Không thể kiểm tra yêu cầu. Vui lòng thử lại.',
      );
    }
  }

  Stream<bool> watchOwnJoinRequest(String roomId, String uid) =>
      _watchAdmissionState(() => hasJoinRequest(roomId, uid));

  Stream<RoomInvitation?> watchOwnInvitation(String roomId, String uid) =>
      _watchAdmissionState(() => invitationOf(roomId, uid));

  Stream<List<RoomJoinRequest>> watchPendingRequests(String roomId) =>
      _watchAdmissionState(() => pendingRequestsOf(roomId));

  Stream<T> _watchAdmissionState<T>(T Function() read) {
    late final StreamController<T> controller;
    void emit() {
      if (!controller.isClosed) controller.add(read());
    }

    controller = StreamController<T>(
      onListen: () {
        emit();
        addListener(emit);
      },
      onCancel: () async {
        removeListener(emit);
        await controller.close();
      },
    );
    return controller.stream;
  }

  List<UserProfile> inviteCandidates(String roomId, String currentUserId) {
    final invited = _invitationsByRoom[roomId];
    return List.unmodifiable(
      _profiles.values.where(
        (profile) =>
            profile.uid != currentUserId &&
            memberOf(roomId, profile.uid) == null &&
            !(invited?.containsKey(profile.uid) ?? false),
      ),
    );
  }

  /// Tracks only the signed-in account's request for a code not in the directory.
  void trackCodeRequest(String roomId, {required String currentUserId}) {
    final uid = currentUserId.trim();
    _requireSession(uid);
    final gateway = _remoteGateway;
    if (gateway == null ||
        _codeRequestSubs.containsKey(roomId) ||
        _ownRequestSubs.containsKey(roomId)) {
      return;
    }
    final epoch = _sessionEpoch;
    _codeRequestSubs[roomId] = gateway
        .watchOwnJoinRequestMap(roomId, uid)
        .listen(
          (raw) {
            if (_disposed || _sessionEpoch != epoch || _activeUserId != uid) {
              return;
            }
            final request = parseRoomJoinRequestMap(uid, raw);
            if (request == null) {
              _requestsByRoom[roomId]?.remove(uid);
            } else {
              _requestsByRoom.putIfAbsent(roomId, () => {})[uid] = request;
            }
            _safeNotifyListeners();
          },
          onError: (Object _) {
            if (_sessionEpoch != epoch || _activeUserId != uid) return;
            final sub = _codeRequestSubs.remove(roomId);
            if (sub != null) unawaited(sub.cancel());
            _requestsByRoom[roomId]?.remove(uid);
            _safeNotifyListeners();
          },
        );
  }

  void stopTrackingCodeRequest(String roomId) {
    final sub = _codeRequestSubs.remove(roomId);
    if (sub != null) unawaited(sub.cancel());
  }

  /// Submits a blind code request; never reads room metadata to validate the code.
  Future<void> requestRoomByCode(
    String roomId, {
    required String currentUserId,
  }) async {
    final code = roomId.trim();
    final uid = currentUserId.trim();
    if (!RegExp(r'^room_[A-Za-z0-9_-]{1,100}$').hasMatch(code) || uid.isEmpty) {
      throw const RoomMembershipException(
        'Không thể gửi yêu cầu. Vui lòng kiểm tra mã và thử lại.',
      );
    }
    _requireSession(uid);
    final gateway = _remoteGateway;
    final session = _activeUserId;
    try {
      // Only the caller's own request status is read; room metadata is never fetched.
      if (gateway != null) {
        final existing = await gateway.watchOwnJoinRequestMap(code, uid).first;
        if (existing != null) {
          if (!_disposed && _activeUserId == session) {
            final parsed = parseRoomJoinRequestMap(uid, existing);
            if (parsed != null) {
              _requestsByRoom.putIfAbsent(code, () => {})[uid] = parsed;
              _safeNotifyListeners();
            }
          }
          return;
        }
      }
      if (_disposed || _activeUserId != session) return;
      await gateway?.updateMultiPath({
        'roomJoinRequests/$code/$uid': {
          'uid': uid,
          'createdAt': gateway.serverTimestamp,
        },
      });
    } catch (_) {
      throw const RoomMembershipException(
        'Không thể gửi yêu cầu. Vui lòng kiểm tra mã và thử lại.',
      );
    }
    if (_disposed || _activeUserId != session) return;
    _requestsByRoom.putIfAbsent(code, () => {})[uid] = RoomJoinRequest(
      uid: uid,
      createdAt: DateTime.now().toUtc(),
    );
    _safeNotifyListeners();
  }

  @override
  Future<void> joinRoom(String roomId, {required String currentUserId}) async {
    final room = _requireRoom(roomId, currentUserId);
    final uid = currentUserId.trim();
    _requireSession(uid);
    if (memberOf(roomId, uid) != null || hasJoinRequest(roomId, uid)) return;
    if (room.ownerId == uid) {
      throw const RoomMembershipException(
        'Chủ phòng cần khôi phục quyền sở hữu.',
      );
    }
    final sessionUser = _activeUserId;
    final gateway = _remoteGateway;
    if (gateway != null) {
      await gateway.updateMultiPath({
        'roomJoinRequests/$roomId/$uid': {
          'uid': uid,
          'createdAt': gateway.serverTimestamp,
        },
      });
      if (_disposed || _activeUserId != sessionUser) return;
    }
    _requestsByRoom.putIfAbsent(roomId, () => {})[uid] = RoomJoinRequest(
      uid: uid,
      createdAt: DateTime.now().toUtc(),
    );
    _safeNotifyListeners();
  }

  Future<void> cancelJoinRequest(
    String roomId, {
    required String currentUserId,
  }) async {
    final uid = currentUserId.trim();
    _requireSession(uid);
    if (!hasJoinRequest(roomId, uid) && _remoteGateway == null) return;
    final sessionUser = _activeUserId;
    await _remoteGateway?.updateMultiPath({
      'roomJoinRequests/$roomId/$uid': null,
    });
    if (_disposed || _activeUserId != sessionUser) return;
    _requestsByRoom[roomId]?.remove(uid);
    _safeNotifyListeners();
  }

  Future<void> inviteToRoom(
    String roomId,
    String inviteeUid, {
    required String currentUserId,
  }) async {
    _requireRoom(roomId, currentUserId);
    final uid = currentUserId.trim();
    final invitee = inviteeUid.trim();
    _requireSession(uid);
    if (memberOf(roomId, uid) == null ||
        invitee.isEmpty ||
        uid == invitee ||
        memberOf(roomId, invitee) != null) {
      throw const RoomMembershipException(
        'Không thể mời tài khoản này vào phòng.',
      );
    }
    if (_invitationsByRoom[roomId]?.containsKey(invitee) ?? false) {
      throw const RoomMembershipException(
        'Bạn học này đã được mời vào phòng trước đó.',
      );
    }
    final sessionUser = _activeUserId;
    final gateway = _remoteGateway;
    await gateway?.updateMultiPath({
      'roomInvitations/$roomId/$invitee': {
        'inviterId': uid,
        'createdAt': gateway.serverTimestamp,
      },
      'userRoomInvitations/$invitee/$roomId': true,
    });
    if (_disposed || _activeUserId != sessionUser) return;
    _invitationsByRoom.putIfAbsent(roomId, () => {})[invitee] = RoomInvitation(
      inviterId: uid,
      createdAt: DateTime.now().toUtc(),
    );
    _safeNotifyListeners();
  }

  Future<void> acceptRoomInvitation(
    String roomId, {
    required String currentUserId,
  }) async {
    final room = _requireRoom(roomId, currentUserId);
    final uid = currentUserId.trim();
    _requireSession(uid);
    final invitation = invitationOf(roomId, uid);
    if (invitation == null ||
        (_remoteGateway == null &&
            memberOf(roomId, invitation.inviterId) == null)) {
      throw const RoomMembershipException('Lời mời không còn hiệu lực.');
    }
    final ownerInvite = room.ownerId == invitation.inviterId;
    if (!ownerInvite && hasJoinRequest(roomId, uid)) {
      throw const RoomMembershipException(
        'Yêu cầu tham gia đang chờ chủ phòng duyệt.',
      );
    }
    final sessionUser = _activeUserId;
    final gateway = _remoteGateway;
    final updates = <String, Object?>{
      'roomInvitations/$roomId/$uid': null,
      'userRoomInvitations/$uid/$roomId': null,
      if (ownerInvite) 'userRoomMemberships/$uid/$roomId': true,
      if (ownerInvite) 'roomJoinRequests/$roomId/$uid': null,
      if (ownerInvite)
        'roomMembers/$roomId/$uid': {'uid': uid, 'role': 'member'},
      if (!ownerInvite)
        'roomJoinRequests/$roomId/$uid': {
          'uid': uid,
          'createdAt': gateway?.serverTimestamp ?? kServerTimestampPlaceholder,
        },
    };
    await gateway?.updateMultiPath(updates);
    if (_disposed || _activeUserId != sessionUser) return;
    _invitationsByRoom[roomId]?.remove(uid);
    if (gateway != null) {
      _indexedInvitations.remove(roomId);
      if (ownerInvite) _indexedMemberships.add(roomId);
      _reconcileIndexedRooms();
    }
    if (ownerInvite) {
      _requestsByRoom[roomId]?.remove(uid);
      _membersByRoom.putIfAbsent(roomId, () => {})[uid] = RoomMember(
        uid: uid,
        role: RoomRole.member,
      );
      _syncMemberSubscriptionForRoom(roomId);
      _syncNoticeSubscriptionForRoom(roomId);
    } else {
      _requestsByRoom.putIfAbsent(roomId, () => {})[uid] = RoomJoinRequest(
        uid: uid,
        createdAt: DateTime.now().toUtc(),
      );
    }
    _safeNotifyListeners();
  }

  Future<void> declineRoomInvitation(
    String roomId, {
    required String currentUserId,
  }) async {
    final uid = currentUserId.trim();
    _requireSession(uid);
    if (_remoteGateway == null && invitationOf(roomId, uid) == null) return;
    final sessionUser = _activeUserId;
    await _remoteGateway?.updateMultiPath({
      'roomInvitations/$roomId/$uid': null,
      'userRoomInvitations/$uid/$roomId': null,
    });
    if (_disposed || _activeUserId != sessionUser) return;
    _invitationsByRoom[roomId]?.remove(uid);
    if (_remoteGateway != null) {
      _indexedInvitations.remove(roomId);
      _reconcileIndexedRooms();
    }
    _safeNotifyListeners();
  }

  Future<void> approveJoinRequest(
    String roomId,
    String requesterUid, {
    required String currentUserId,
  }) => _reviewJoinRequest(
    roomId,
    requesterUid,
    currentUserId: currentUserId,
    approve: true,
  );

  Future<void> rejectJoinRequest(
    String roomId,
    String requesterUid, {
    required String currentUserId,
  }) => _reviewJoinRequest(
    roomId,
    requesterUid,
    currentUserId: currentUserId,
    approve: false,
  );

  Future<void> _reviewJoinRequest(
    String roomId,
    String requesterUid, {
    required String currentUserId,
    required bool approve,
  }) async {
    final room = _requireRoom(roomId, currentUserId);
    final uid = currentUserId.trim();
    _requireSession(uid);
    if (room.ownerId != uid || memberOf(roomId, uid) == null) {
      throw const RoomMembershipException('Chỉ chủ phòng được duyệt yêu cầu.');
    }
    final requester = requesterUid.trim();
    if (!hasJoinRequest(roomId, requester)) {
      throw const RoomMembershipException('Yêu cầu không còn hiệu lực.');
    }
    final sessionUser = _activeUserId;
    await _remoteGateway?.updateMultiPath({
      'roomJoinRequests/$roomId/$requester': null,
      if (approve)
        'roomMembers/$roomId/$requester': {'uid': requester, 'role': 'member'},
      if (approve) 'userRoomMemberships/$requester/$roomId': true,
    });
    if (_disposed || _activeUserId != sessionUser) return;
    _requestsByRoom[roomId]?.remove(requester);
    if (approve) {
      _membersByRoom.putIfAbsent(roomId, () => {})[requester] = RoomMember(
        uid: requester,
        role: RoomRole.member,
      );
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
      await gateway.updateMultiPath({
        'roomMembers/$roomId/$uid': null,
        'userRoomMemberships/$uid/$roomId': null,
      });
      if (_disposed || _activeUserId != sessionUser) return;
    }

    final removed = _membersByRoom[roomId]?.remove(uid) != null;
    if (gateway != null) {
      _indexedMemberships.remove(roomId);
      _reconcileIndexedRooms();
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
    final term = query.trim().toLowerCase();
    int relevance(StudyRoom room) {
      final id = room.roomId.toLowerCase();
      final name = room.roomName.toLowerCase();
      final subject = room.subject.toLowerCase();
      if (term.isEmpty || id == term) return 0;
      if (name.startsWith(term)) return 1;
      if (subject.startsWith(term) || id.startsWith(term)) return 2;
      if (name.contains(term) || subject.contains(term) || id.contains(term)) {
        return 3;
      }
      return 4;
    }

    final found = _rooms.where((room) => relevance(room) < 4).toList()
      ..sort((a, b) {
        final rank = relevance(a).compareTo(relevance(b));
        if (rank != 0) return rank;
        final date = b.createdAt.compareTo(a.createdAt);
        return date == 0 ? a.roomId.compareTo(b.roomId) : date;
      });
    return List.unmodifiable(found);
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
      if (_membershipIndexSub != null &&
          _loadStatus == RoomsLoadStatus.loaded) {
        return;
      }
    }

    _cancelAllRemoteSubscriptions();
    _clearRemoteState();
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

    final uid = _activeUserId;
    if (uid == null) {
      _loadStatus = RoomsLoadStatus.error;
      _completePendingLoad();
      _safeNotifyListeners();
      return initialLoad.future;
    }
    final epoch = _sessionEpoch;
    _profilesSub = gateway.watchProfilesMap().listen(
      (rawProfiles) {
        if (_disposed || _sessionEpoch != epoch || _activeUserId != uid) return;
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
        if (_disposed || _sessionEpoch != epoch || _activeUserId != uid) return;
        final sub = _profilesSub;
        _profilesSub = null;
        if (sub != null) unawaited(sub.cancel());
      },
    );

    void fail(Object _) {
      if (_sessionEpoch != epoch || _activeUserId != uid) return;
      _cancelAllRemoteSubscriptions();
      _clearRemoteState();
      _loadStatus = RoomsLoadStatus.error;
      _safeNotifyListeners();
    }

    _membershipIndexSub = gateway.watchOwnMembershipIndex(uid).listen((raw) {
      if (_sessionEpoch != epoch || _activeUserId != uid) return;
      _indexedMemberships
        ..clear()
        ..addAll(
          raw.entries
              .where((entry) => entry.value == true)
              .map((entry) => entry.key),
        );
      _memberIndexLoaded = true;
      _reconcileIndexedRooms();
    }, onError: fail);
    _invitationIndexSub = gateway.watchOwnInvitationIndex(uid).listen((raw) {
      if (_sessionEpoch != epoch || _activeUserId != uid) return;
      _indexedInvitations
        ..clear()
        ..addAll(
          raw.entries
              .where((entry) => entry.value == true)
              .map((entry) => entry.key),
        );
      _inviteIndexLoaded = true;
      _reconcileIndexedRooms();
    }, onError: fail);

    if (gateway is RoomDiscoveryGateway) {
      final discovery = gateway as RoomDiscoveryGateway;
      _discoverySub = discovery.watchDiscoverableRooms().listen(
        (raw) {
          if (_sessionEpoch != epoch || _activeUserId != uid) return;
          _discoverable
            ..clear()
            ..addAll(
              raw.entries
                  .where((entry) => entry.value == true)
                  .map((entry) => entry.key),
            );
          _reconcileIndexedRooms();
        },
        onError: (Object _) {
          if (_sessionEpoch != epoch || _activeUserId != uid) return;
          _discoverable.clear();
          _reconcileIndexedRooms();
        },
      );
    }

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
    final epoch = _sessionEpoch;
    final published = input.discoverable && supportsDiscovery;
    final discovery = 'roomDiscovery/$roomId';
    final changes = <String, Object?>{
      'rooms/$roomId': {
        'roomId': roomId,
        'roomName': trimmedName,
        'subject': trimmedSubject,
        'description': trimmedDescription,
        'ownerId': ownerId,
        'createdAt': gateway.serverTimestamp,
      },
      'roomMembers/$roomId/$ownerId': {'uid': ownerId, 'role': 'owner'},
      'userRoomMemberships/$ownerId/$roomId': true,
      if (published) discovery: true,
    };
    var listed = published;
    try {
      await gateway.updateMultiPath(changes);
    } on RoomWriteDenied {
      if (!published || _disposed || epoch != _sessionEpoch) rethrow;
      // Old Rules can reject discovery alone. Keep owner + indexes atomic,
      // reuse the same ID, and tell the user if publication was unavailable.
      await gateway.updateMultiPath({...changes}..remove(discovery));
      listed = false;
    }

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

    if (epoch != _sessionEpoch) return fallbackRoom;
    if (listed) {
      _discoverable.add(roomId);
    } else {
      _discoverable.remove(roomId);
    }
    final optimistic = roomOf(roomId) ?? fallbackRoom;
    _upsertRoomLocally(optimistic);
    _roomMetadata[roomId] = {
      'roomId': roomId,
      'roomName': trimmedName,
      'subject': trimmedSubject,
      'description': trimmedDescription,
      'ownerId': ownerId,
      'createdAt': fallbackRoom.createdAt.millisecondsSinceEpoch,
    };
    _indexedMemberships.add(roomId);
    _reconcileIndexedRooms();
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

part of 'chat_repository.dart';

String? roomInviteId(String input) {
  final text = input.trim();
  final uri = Uri.tryParse(text);
  final id = uri?.hasScheme == true ? uri!.queryParameters['joinRoom'] : text;
  return id != null && RegExp(r'^room_[A-Za-z0-9_-]{1,100}$').hasMatch(id)
      ? id
      : null;
}

String roomShareLink(String cid, Uri base, String configured) {
  final web = {'http', 'https'}.contains(base.scheme)
      ? base
      : Uri.tryParse(configured);
  if (web != null &&
      {'http', 'https'}.contains(web.scheme) &&
      web.host.isNotEmpty) {
    return web
        .replace(queryParameters: {'joinRoom': cid}, fragment: '')
        .toString();
  }
  return Uri(
    scheme: 'studychat',
    host: 'group',
    queryParameters: {'joinRoom': cid},
  ).toString();
}

Set<String> visibleRoomIds(Object? memberships, Object? invitations) => {
  for (final entry in fields(memberships).entries)
    if (entry.value == true) entry.key,
  for (final entry in fields(invitations).entries)
    if (entry.value == true) entry.key,
};

Map<String, Object?> roomCreationUpdates(
  String cid,
  String name,
  String owner,
) => {
  'rooms/$cid': {
    'roomId': cid,
    'roomName': name,
    'ownerId': owner,
    'subject': name,
    'description': '',
    'createdAt': ServerValue.timestamp,
  },
  'roomMembers/$cid/$owner': {'uid': owner, 'role': 'owner'},
  'userRoomMemberships/$owner/$cid': true,
};

Map<String, Object?> roomInvitationDecline(String cid, String uid) => {
  'roomInvitations/$cid/$uid': null,
  'userRoomInvitations/$uid/$cid': null,
};

Map<String, Object?> roomLeaveUpdates(String cid, String uid) => {
  'roomMembers/$cid/$uid': null,
  'userRoomMemberships/$uid/$cid': null,
};

Map<String, Object> roomJoinRequest(String uid) => {
  'uid': uid,
  'createdAt': ServerValue.timestamp,
};

Map<String, Object?> roomInvitationUpdates(
  String cid,
  String inviter,
  Set<String> friends,
) => {
  for (final friend in friends)
    'roomInvitations/$cid/$friend': {
      'inviterId': inviter,
      'createdAt': ServerValue.timestamp,
    },
  for (final friend in friends) 'userRoomInvitations/$friend/$cid': true,
};

Map<String, Object?> roomInvitationAcceptance(
  String cid,
  String invitee, {
  required bool ownerInvite,
}) => {
  'roomInvitations/$cid/$invitee': null,
  'userRoomInvitations/$invitee/$cid': null,
  if (ownerInvite) 'roomJoinRequests/$cid/$invitee': null,
  if (ownerInvite) 'userRoomMemberships/$invitee/$cid': true,
  if (ownerInvite)
    'roomMembers/$cid/$invitee': {'uid': invitee, 'role': 'member'}
  else
    'roomJoinRequests/$cid/$invitee': roomJoinRequest(invitee),
};

Map<String, Object?> roomRequestApproval(String cid, String requester) => {
  'roomJoinRequests/$cid/$requester': null,
  'roomMembers/$cid/$requester': {'uid': requester, 'role': 'member'},
  'userRoomMemberships/$requester/$cid': true,
};

extension GroupTools on ChatRepository {
  Future<void> joinRoom(String cid) async {
    _check(network: true);
    if (roomInviteId(cid) != cid) {
      throw const ChatFailure('Mã nhóm không hợp lệ.');
    }
    // An outsider cannot read room metadata. Rules decide whether this exact
    // full-ID request is admissible; never probe existence before writing.
    try {
      await write('roomJoinRequests/$cid/$uid', roomJoinRequest(uid));
    } on ChatFailure {
      throw const ChatFailure('Không gửi được yêu cầu tham gia.');
    }
  }

  Future<void> cancelJoinRequest(String cid) =>
      write('roomJoinRequests/$cid/$uid', null);

  Future<void> acceptRoomInvitation(String cid) async {
    _check(network: true);
    final invitation = fields(
      await rest.request(uid, 'GET', 'roomInvitations/$cid/$uid'),
    );
    final inviter = invitation['inviterId'];
    if (inviter is! String || inviter.isEmpty) {
      throw const ChatFailure('Lời mời không còn hiệu lực.');
    }
    final room = fields(await rest.request(uid, 'GET', 'rooms/$cid'));
    if (room.isEmpty) throw const ChatFailure('Không tìm thấy nhóm này.');
    // Outsiders cannot read the inviter's private membership; Rules validate
    // that the inviter is still admitted when consuming the invitation.
    if (await rest.request(uid, 'GET', 'roomMembers/$cid/$uid') != null) {
      throw const ChatFailure('Bạn đã là thành viên nhóm.');
    }
    final ownerInvite = room['ownerId'] == inviter;
    _check(network: true);
    await rest.request(
      uid,
      'PATCH',
      '',
      roomInvitationAcceptance(cid, uid, ownerInvite: ownerInvite),
    );
  }

  Future<void> declineRoomInvitation(String cid) async {
    _check(network: true);
    await rest.request(uid, 'PATCH', '', roomInvitationDecline(cid, uid));
  }

  Future<void> approveJoinRequest(String cid, String requester) async {
    _check(network: true);
    final room = fields(await rest.request(uid, 'GET', 'rooms/$cid'));
    if (room['ownerId'] != uid) {
      throw const ChatFailure('Chỉ trưởng nhóm được duyệt yêu cầu.');
    }
    await updateChatActivity(
      cid,
      'joined',
      roomRequestApproval(cid, requester),
    );
  }

  Future<void> rejectJoinRequest(String cid, String requester) async {
    _check(network: true);
    final room = fields(await rest.request(uid, 'GET', 'rooms/$cid'));
    if (room['ownerId'] != uid) {
      throw const ChatFailure('Chỉ trưởng nhóm được từ chối yêu cầu.');
    }
    await write('roomJoinRequests/$cid/$requester', null);
  }

  Future<void> leaveRoom(String cid) async {
    _check(network: true);
    await updateChatActivity(cid, 'left', roomLeaveUpdates(cid, uid));
    await cache.forget(uid, cid);
  }

  Future<void> disbandRoom(String cid) async {
    _check(network: true);
    if (roomInviteId(cid) != cid) {
      throw const ChatFailure('Mã nhóm không hợp lệ.');
    }
    final room = fields(await rest.request(uid, 'GET', 'rooms/$cid'));
    if (room['ownerId'] != uid) {
      throw const ChatFailure('Chỉ trưởng nhóm được giải tán nhóm.');
    }
    final snapshots = await Future.wait([
      rest.request(uid, 'GET', 'roomMembers/$cid'),
      rest.request(uid, 'GET', 'roomInvitations/$cid'),
    ]);
    _check(network: true);
    await rest.request(uid, 'PATCH', '', {
      'rooms/$cid': null,
      'roomDiscovery/$cid': null,
      'disbandedRooms/$cid': true,
      'roomJoinRequests/$cid': null,
      for (final member in fields(snapshots[0]).keys)
        ...roomLeaveUpdates(cid, member),
      for (final invitee in fields(snapshots[1]).keys)
        ...roomInvitationDecline(cid, invitee),
    });
  }

  Future<void> addFriendsToRoom(String cid, Set<String> friends) async {
    _check(network: true);
    if (friends.isEmpty || friends.length > 20) {
      throw const ChatFailure('Chọn từ 1 đến 20 bạn bè mỗi lần.');
    }
    for (final friend in friends) {
      if (friend == uid ||
          await rest.request(uid, 'GET', 'roomMembers/$cid/$friend') != null) {
        throw const ChatFailure('Một bạn đã tham gia nhóm.');
      }
    }
    _check(network: true);
    try {
      await updateChatActivity(
        cid,
        'invited',
        roomInvitationUpdates(cid, uid, friends),
      );
    } on ChatFailure {
      throw const ChatFailure(
        'Không gửi được lời mời. Một bạn có thể đã được mời hoặc bạn không còn quyền mời.',
      );
    }
  }

  Future<void> setDeputy(String cid, String member, bool deputy) =>
      updateChatActivity(cid, 'role', {
        'roomMembers/$cid/$member/role': deputy ? 'deputy' : 'member',
      });

  Future<void> transferRoom(String cid, String nextOwner) async {
    await updateChatActivity(cid, 'leader', {
      'rooms/$cid/ownerId': nextOwner,
      'roomMembers/$cid/$nextOwner/role': 'owner',
      'roomMembers/$cid/$uid/role': 'member',
    });
  }

  Future<void> updateContact(String peer, String? mine, String? theirs) async {
    _check(network: true);
    await rest.request(uid, 'PATCH', '', {
      'contacts/$uid/$peer': mine,
      'contacts/$peer/$uid': theirs,
    });
  }

  Future<void> deleteSticker(String id) async {
    _check(network: true);
    await rest.request(uid, 'PATCH', '', {
      'stickers/$uid/$id': null,
      'stickerArt/$uid/$id': null,
    });
  }

  Future<void> createRoomNote(String cid, String text) => write(
    'roomNotes/$cid/${db.ref().push().key}',
    {'text': text, 'author': uid, 'createdAt': ServerValue.timestamp},
  );

  Future<void> createRoomPoll(
    String cid,
    String text,
    List<String> options, {
    required bool multiple,
    required bool pinned,
    DateTime? deadline,
  }) {
    if (options.length < 2 ||
        options.length > 8 ||
        options.map((s) => s.toLowerCase()).toSet().length != options.length) {
      throw const ChatFailure('Bình chọn cần từ 2 đến 8 lựa chọn khác nhau.');
    }
    return write('roomPolls/$cid/${db.ref().push().key}', {
      'text': text,
      'author': uid,
      'createdAt': ServerValue.timestamp,
      'multiple': multiple,
      'pinned': pinned,
      'limit': (1 << options.length) - 1,
      'options': {
        for (final (i, option) in options.indexed) 'v${1 << i}': option,
      },
      if (deadline != null) 'closesAt': deadline.millisecondsSinceEpoch,
    });
  }

  Future<void> voteInRoom(String cid, String poll, int mask) =>
      updateChatActivity(cid, 'vote', {
        'roomVotes/$cid/$poll/$uid': mask == 0 ? null : mask,
      });

  Future<void> setBoardPin(String cid, String itemPath, bool pinned) =>
      itemPath.startsWith('chatReminders/')
      ? write('$itemPath/pinned', pinned)
      : updateChatActivity(cid, pinned ? 'pinned' : 'unpinned', {
          '$itemPath/pinned': pinned,
        });

  Future<void> closeRoomPoll(String cid, String id) =>
      updateChatActivity(cid, 'closed', {'roomPolls/$cid/$id/closed': true});

  Future<void> removeFriend(String peer) async {
    _check(network: true);
    final cid = directId(uid, peer);
    final chat = await rest
        .request(uid, 'GET', 'directChats/$cid')
        .onError<ChatFailure>((_, _) => null);
    if (chat == null) {
      await updateContact(peer, null, null);
    } else {
      await updateChatActivity(cid, 'unfriend', {
        'contacts/$uid/$peer': null,
        'contacts/$peer/$uid': null,
      });
    }
  }

  Future<void> createReminder(
    String cid,
    String text,
    DateTime at,
    ReminderRepeat repeat,
    int days, {
    required bool personal,
    bool pinned = false,
  }) {
    if (!at.isAfter(DateTime.now())) {
      throw const ChatFailure('Chọn giờ nhắc trong tương lai.');
    }
    if (repeat == ReminderRepeat.days) {
      if (days < 1 || days > 127) {
        throw const ChatFailure('Chọn ít nhất một ngày lặp.');
      }
      while (days & (1 << (at.weekday - 1)) == 0) {
        at = DateTime(at.year, at.month, at.day + 1, at.hour, at.minute);
      }
    }
    return write('${reminderPath(cid, personal)}/${db.ref().push().key}', {
      'text': text,
      'author': uid,
      'createdAt': ServerValue.timestamp,
      'at': at.millisecondsSinceEpoch,
      'offset': at.timeZoneOffset.inMinutes,
      'repeat': repeat.name,
      'days': days,
      if (pinned) 'pinned': true,
    });
  }

  String reminderPath(String cid, bool personal) => personal
      ? 'chatReminders/$uid/$cid'
      : cid.startsWith('dm_')
      ? 'directReminders/$cid'
      : 'roomReminders/$cid';

  Stream<List<ChatReminder>> watchReminders() {
    List<ChatReminder> decode(Object? raw) =>
        fields(raw).entries
            .map((e) => ChatReminder.decode(e.key, e.value))
            .nonNulls
            .toList();
    final personal = value('chatReminders/$uid')
        .map((raw) => fields(raw).values.expand(decode).toList());
    final shared =
        Rx.combineLatest2(
              _roomConversations,
              value('userDirectChats/$uid'),
              (rooms, direct) => {
                ...rooms.map((room) => room.id),
                ...fields(direct).keys,
              },
            )
            .distinct((a, b) => a.length == b.length && a.containsAll(b))
            .switchMap(
              (ids) => _combine([
                for (final id in ids)
                  value(reminderPath(id, false))
                      .map(decode)
                      .onErrorReturn(const <ChatReminder>[]),
              ]).map((groups) => groups.expand((rows) => rows).toList()),
            );
    return Rx.combineLatest2(personal, shared, (a, b) => [...a, ...b]);
  }

  Map<String, Object> activityUpdate(String cid, String kind) => {
    'chatActivity/$cid/${db.ref().push().key}': {
      'author': uid,
      'kind': kind,
      'createdAt': ServerValue.timestamp,
    },
  };

  Future<void> updateChatActivity(
    String cid,
    String kind,
    Map<String, Object?> updates,
  ) async {
    _check(network: true);
    await rest.updateWithActivity(uid, updates, activityUpdate(cid, kind));
  }
}

part of 'chat_repository.dart';

String? roomInviteId(String input) {
  final text = input.trim();
  final uri = Uri.tryParse(text);
  final id = uri?.hasScheme == true ? uri!.queryParameters['joinRoom'] : text;
  return id != null && RegExp(r'^room_[A-Za-z0-9_-]{1,100}$').hasMatch(id)
      ? id
      : null;
}

extension GroupTools on ChatRepository {
  Future<void> joinRoom(String cid) async {
    _check(network: true);
    final room = fields(await rest.request(uid, 'GET', 'rooms/$cid'));
    if (room.isEmpty) throw const ChatFailure('Không tìm thấy nhóm này.');
    final path = 'roomMembers/$cid/$uid';
    if (await rest.request(uid, 'GET', path) != null) return;
    await write(path, {
      'uid': uid,
      'role': room['ownerId'] == uid ? 'owner' : 'member',
    });
  }

  Future<void> leaveRoom(String cid) async {
    await write('roomMembers/$cid/$uid', null);
    await cache.forget(uid, cid);
  }

  Future<void> addFriendsToRoom(String cid, Set<String> friends) async {
    _check(network: true);
    if (friends.isEmpty || friends.length > 20) {
      throw const ChatFailure('Chọn từ 1 đến 20 bạn bè mỗi lần.');
    }
    await rest.request(uid, 'PATCH', '', {
      for (final friend in friends)
        'roomMembers/$cid/$friend': {'uid': friend, 'role': 'member'},
    });
  }

  Future<void> setDeputy(String cid, String member, bool deputy) =>
      write('roomMembers/$cid/$member/role', deputy ? 'deputy' : 'member');

  Future<void> transferRoom(String cid, String nextOwner) async {
    _check(network: true);
    await rest.request(uid, 'PATCH', '', {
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
      write('roomVotes/$cid/$poll/$uid', mask == 0 ? null : mask);

  Future<void> createReminder(
    String cid,
    String text,
    DateTime at,
    ReminderRepeat repeat,
    int days, {
    required bool personal,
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
    });
  }

  String reminderPath(String cid, bool personal) =>
      personal ? 'chatReminders/$uid/$cid' : 'roomReminders/$cid';

  Stream<List<ChatReminder>> watchReminders() {
    List<ChatReminder> decode(Object? raw) =>
        fields(raw).entries
            .map((e) => ChatReminder.decode(e.key, e.value))
            .nonNulls
            .toList();
    final personal = value('chatReminders/$uid')
        .map((raw) => fields(raw).values.expand(decode).toList());
    final shared = value('rooms')
        .map((raw) => fields(raw).keys.toSet())
        .distinct((a, b) => a.length == b.length && a.containsAll(b))
        .switchMap(
          (ids) => _combine([
            for (final id in ids)
              value('roomMembers/$id/$uid').switchMap((membership) {
                if (membership == null) {
                  return Stream.value(const <ChatReminder>[]);
                }
                return value('roomReminders/$id')
                    .map(decode)
                    .onErrorReturn(const <ChatReminder>[]);
              }),
          ]).map((groups) => groups.expand((rows) => rows).toList()),
        );
    return Rx.combineLatest2(personal, shared, (a, b) => [...a, ...b]);
  }
}

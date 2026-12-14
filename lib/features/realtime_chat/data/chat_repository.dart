import 'dart:async';
import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:rxdart/rxdart.dart';

import '../domain/chat.dart';
import '../domain/chat_reminder.dart';
import 'chat_cache.dart';
import 'chat_rest.dart';

part 'question_follows.dart';
part 'group_tools.dart';

/// Canonical profile data is self-only; peer surfaces use the public projection.
String profileReadPath(String viewer, String target, {String? field}) {
  final base = viewer == target ? 'profiles/$target' : 'publicProfiles/$target';
  return field == null ? base : '$base/$field';
}

class ChatRepository implements ChatApi {
  ChatRepository(this.uid, this.auth, this.db, this.cache, this.rest) {
    connection = db
        .ref('.info/connected')
        .onValue
        .map((e) => e.snapshot.value == true)
        .distinct()
        .shareReplay(maxSize: 1);
    _presence = connection.listen(
      _onConnection,
      onError: (Object e) {
        _errors.add(e);
      },
    );
  }
  final String uid;
  final FirebaseAuth auth;
  final FirebaseDatabase db;
  final ChatCache cache;
  final ChatRest rest;
  late final followedQuestions = _watchFollowedQuestions().shareReplay(
    maxSize: 1,
  );
  late final Stream<bool> connection;
  late final StreamSubscription<bool> _presence;
  final _errors = StreamController<Object>.broadcast();
  Stream<Object> get errors => _errors.stream;
  bool online = false, _closed = false;
  int _generation = 0;
  DatabaseReference? _session;
  bool get active => !_closed && auth.currentUser?.uid == uid;

  void _check({bool network = false}) {
    if (!active) throw const ChatFailure('Phiên đăng nhập đã kết thúc.');
    if (network && !online) {
      throw const ChatFailure(
        'Bạn đang ngoại tuyến. Chỉ có thể xem tin đã lưu.',
      );
    }
  }

  Future<void> _onConnection(bool connected) async {
    final generation = ++_generation;
    online = connected;
    if (!connected || !active) return;
    final base = db.ref('presence/$uid');
    final session = base.child('sessions').push();
    _session = session;
    try {
      await base.onDisconnect().update({
        'sessions/${session.key}': null,
        'lastSeen': ServerValue.timestamp,
      });
      if (active && generation == _generation) await session.set(true);
    } catch (e) {
      if (active && generation == _generation) _errors.add(e);
    }
  }

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    _generation++;
    await _presence.cancel();
    try {
      if (online && auth.currentUser?.uid == uid && _session != null) {
        final base = db.ref('presence/$uid');
        await base
            .update({
              'sessions/${_session!.key}': null,
              'lastSeen': ServerValue.timestamp,
            })
            .timeout(const Duration(seconds: 3));
        await base.onDisconnect().cancel().timeout(const Duration(seconds: 3));
      }
    } finally {
      rest.client.close();
      await _errors.close();
    }
  }

  // The inbox, profile and open conversation can observe the same query.
  // Replay its current snapshot to every screen, including an empty snapshot.
  final _queries = <String, Stream<DatabaseEvent>>{};

  Stream<DatabaseEvent> _watch(String key, Query Function() query) => Rx.defer(
    () => _queries.putIfAbsent(
      key,
      () => query().onValue
          .doOnCancel(() {
            _queries.remove(key);
          })
          .shareReplay(maxSize: 1),
    ),
    reusable: true,
  );

  Stream<Object?> value(String path) =>
      _watch(path, () => db.ref(path)).map((event) => event.snapshot.value);
  @override
  Stream<ChatPresence> watchPresence(String uid) =>
      value('presence/$uid').map((v) {
        final p = fields(v);
        return ChatPresence(
          fields(p['sessions']).isNotEmpty,
          p['lastSeen'] as int?,
        );
      });
  @override
  Future<String> openDirectConversation(String peerUid) async {
    _check(network: true);
    final id = directId(uid, peerUid);
    final pair = [uid, peerUid]..sort();
    await rest.request(uid, 'PATCH', '', {
      'directChats/$id': {'first': pair.first, 'second': pair.last},
      'userDirectChats/$uid/$id': true,
      'userDirectChats/$peerUid/$id': true,
    });
    return id;
  }

  String newMessageId(String id) => db.ref('messages/$id').push().key!;
  @override
  Future<void> sendMessage(
    String conversationId,
    String content, {
    String? messageId,
    String? kind,
    String? replyTo,
    String? attachment,
    QuestionAnchor? anchor,
  }) async {
    _check(network: true);
    if (conversationId.startsWith('dm_')) {
      final body = conversationId.substring(3);
      final sep = body.indexOf('|');
      if (sep <= 0) {
        throw const ChatFailure('Cuộc trò chuyện trực tiếp không hợp lệ.');
      }
      String decodePart(String s) =>
          s.replaceAll('%7C', '|').replaceAll('%25', '%');
      final first = decodePart(body.substring(0, sep));
      final second = decodePart(body.substring(sep + 1));
      final peer = first == uid ? second : (second == uid ? first : null);
      if (peer == null || peer.isEmpty) {
        throw const ChatFailure('Bạn không thuộc cuộc trò chuyện này.');
      }
      final status = await rest.request(uid, 'GET', 'contacts/$uid/$peer');
      if (status != 'friends') {
        throw const ChatFailure(
          'Hai bạn không còn là bạn bè. Hãy kết bạn lại để nhắn tin.',
        );
      }
    }
    final clean = validateContent(content);
    final id = messageId ?? newMessageId(conversationId);
    final path = 'messages/$conversationId/$id';
    try {
      final payload = {
        'senderId': uid,
        'content': clean,
        'createdAt': ServerValue.timestamp,
        'kind': ?kind,
        'replyTo': ?replyTo,
        'anchor': ?anchor?.toJson(),
      };
      await rest.request(uid, 'PATCH', '', {
        path: payload,
        'attachments/$conversationId/$id': ?attachment,
        if (anchor != null)
          'interactions/$conversationId/$replyTo/anchors/$id': anchor.toJson(),
      });
    } on ChatFailure {
      // An earlier attempt can have reached the server before the reply was lost.
      if (!online || !active) rethrow;
      final existing = fields(await rest.request(uid, 'GET', path));
      if (existing['senderId'] != uid ||
          existing['content'] != clean ||
          existing['kind'] != kind ||
          existing['replyTo'] != replyTo ||
          QuestionAnchor.decode(existing['anchor']) != anchor) {
        rethrow;
      }
    }
  }

  Stream<List<ChatMessage>> _recent(String id, int limit) =>
      _watch(
        'messages/$id?recent=$limit',
        () =>
            db.ref('messages/$id').orderByChild('createdAt').limitToLast(limit),
      ).map((e) {
        final rows = <ChatMessage>[];
        for (final child in e.snapshot.children) {
          final message = ChatMessage.decode(child.key!, child.value);
          if (message != null) rows.add(message);
        }
        return rows..sort(ChatMessage.compare);
      });

  @override
  Future<List<ChatMessage>> getCachedMessages(String conversationId) async {
    _check();
    if (conversationId.startsWith('room_') && !online) {
      await cache.forget(uid, conversationId);
      throw const ChatFailure(
        'Không thể xác thực quyền phòng khi ngoại tuyến.',
      );
    }
    final rows = await cache.read(uid, conversationId);
    _check();
    return rows;
  }

  @override
  Stream<ChatPageData> watchMessages(
    String conversationId,
    ChatType type,
  ) async* {
    _check();
    Stream<ChatPageData> live() =>
        Rx.combineLatest2(
          _recent(conversationId, 30),
          value('chatPrefs/$uid/$conversationId'),
          (rows, p) => ChatPageData(
            visible(rows, fields(p)),
            cached: false,
            mayHaveOlder: rows.length == 30,
          ),
        ).asyncMap((page) async {
          _check();
          await cache.saveMessages(
            uid,
            conversationId,
            page.messages,
            snapshot: true,
          );
          return page;
        });
    yield* connection.switchMap((connected) {
      if (!connected) {
        return Stream.fromFuture(
          getCachedMessages(conversationId)
              .then((r) => ChatPageData(r, cached: true)),
        );
      }
      if (type == ChatType.direct) return live();
      return value('roomMembers/$conversationId/$uid').switchMap((membership) {
        if (membership != null) return live();
        return Stream.fromFuture(
          cache
              .forget(uid, conversationId)
              .then<ChatPageData>(
                (_) => throw const ChatFailure(
                  'Nhóm đã giải tán hoặc bạn không còn là thành viên.',
                ),
              ),
        );
      });
    });
  }

  List<ChatMessage> visible(
    List<ChatMessage> rows,
    Map<String, dynamic> prefs,
  ) => rows
      .where(
        (m) =>
            m.createdAt > (prefs['clearedAt'] as int? ?? 0) &&
            !fields(prefs['hidden']).containsKey(m.id),
      )
      .toList();
  Future<void> write(String path, Object? data) async {
    _check(network: true);
    await rest.request(uid, data == null ? 'DELETE' : 'PUT', path, data);
  }

  Future<void> preference(String cid, String field, Object? data) =>
      write('chatPrefs/$uid/$cid/$field', data);

  Future<void> hideMessages(String cid, Iterable<ChatMessage> messages) async {
    _check(network: true);
    await rest.request(uid, 'PATCH', 'chatPrefs/$uid/$cid', {
      for (final message in messages) ...{
        'hidden/${message.id}': true,
        'marked/${message.id}': null,
      },
    });
  }

  Future<void> forwardMessages(
    String source,
    List<ChatMessage> selected,
    Set<String> destinations,
  ) async {
    _check(network: true);
    if (selected.isEmpty ||
        selected.length > 10 ||
        destinations.isEmpty ||
        destinations.length > 5 ||
        destinations.contains(source)) {
      throw const ChatFailure('Chọn tối đa 10 tin và 5 hội thoại khác.');
    }
    final prefs = fields(
      await rest.request(uid, 'GET', 'chatPrefs/$uid/$source'),
    );
    final updates = <String, Object>{};
    var attachmentBytes = 0;
    for (final item in selected.toList()..sort(ChatMessage.compare)) {
      final message = ChatMessage.decode(
        item.id,
        await rest.request(uid, 'GET', 'messages/$source/${item.id}'),
      );
      if (message == null ||
          message.recalled ||
          visible([message], prefs).isEmpty) {
        throw const ChatFailure('Một tin đã chọn không còn hiển thị.');
      }
      final hasAttachment = message.kind == 'image' || message.kind == 'file';
      final attachment = hasAttachment
          ? await rest.request(uid, 'GET', 'attachments/$source/${item.id}')
          : null;
      if (hasAttachment && attachment is! String) {
        throw const ChatFailure('Tệp đính kèm không còn tải được.');
      }
      if (attachment is String) {
        attachmentBytes += attachment.length * destinations.length;
        if (attachmentBytes > 8 * 1024 * 1024) {
          throw const ChatFailure(
            'Tệp chuyển tiếp quá lớn. Hãy chọn ít tin hoặc hội thoại hơn.',
          );
        }
      }
      for (final destination in destinations) {
        final id = newMessageId(destination);
        updates['messages/$destination/$id'] = {
          'senderId': uid,
          'content': message.content,
          'createdAt': ServerValue.timestamp,
          if (hasAttachment || message.kind == 'sticker') 'kind': message.kind,
        };
        if (attachment is String) {
          updates['attachments/$destination/$id'] = attachment;
        }
      }
    }
    if (utf8.encode(jsonEncode(updates)).length > 8 * 1024 * 1024) {
      throw const ChatFailure(
        'Tệp chuyển tiếp quá lớn. Hãy chọn ít tin hoặc hội thoại hơn.',
      );
    }
    _check(network: true);
    await rest.request(uid, 'PATCH', '', updates);
  }

  Stream<ChatReadPoint?> watchReadPoint(String cid) =>
      value('chatRead/$uid/$cid').map(ChatReadPoint.decode);

  Stream<Map<String, dynamic>> watchChatActivity(String cid) => _watch(
    'chatActivity/$cid?recent=20',
    () => db.ref('chatActivity/$cid').orderByKey().limitToLast(20),
  ).map((event) => fields(event.snapshot.value));

  Future<void> markRead(String cid, ChatReadPoint point) async {
    _check(network: true);
    // A second device can advance the cursor while this request is in flight.
    try {
      await write('chatRead/$uid/$cid', {'time': point.time, 'id': point.id});
    } on ChatFailure {
      final current = ChatReadPoint.decode(
        await rest.request(uid, 'GET', 'chatRead/$uid/$cid'),
      );
      if (current == null || current.isBefore(point)) rethrow;
    }
  }

  Future<ChatCatchUp> catchUp(String cid, ChatReadPoint point) async {
    _check(network: true);
    final pref = fields(await rest.request(uid, 'GET', 'chatPrefs/$uid/$cid'));
    final collected = <ChatMessage>[];
    ChatMessage? cursor;
    for (var page = 0; page <= 4; page++) {
      _check(network: true);
      Query query = db.ref('messages/$cid').orderByChild('createdAt');
      if (point.id.isNotEmpty) {
        query = query.startAfter(point.time, key: point.id);
      }
      if (cursor != null) {
        query = query.endBefore(cursor.createdAt, key: cursor.id);
      }
      final snapshot = await query.limitToLast(page == 4 ? 1 : 30).get();
      if (page == 4) {
        return ChatCatchUp(collected, limited: snapshot.exists);
      }
      final rows =
          snapshot.children
              .map((item) => ChatMessage.decode(item.key!, item.value))
              .nonNulls
              .toList()
            ..sort(ChatMessage.compare);
      collected.insertAll(
        0,
        visible(rows, pref).where((m) => !m.recalled && m.senderId != uid),
      );
      if (rows.length < 30) break;
      cursor = rows.first;
    }
    return ChatCatchUp(collected, limited: false);
  }

  Future<void> recall(String cid, ChatMessage m) async {
    _check(network: true);
    await rest.request(uid, 'PATCH', '', {
      'messages/$cid/${m.id}': {
        'senderId': uid,
        'createdAt': m.createdAt,
        'content': 'Tin nhắn đã thu hồi',
        'recalled': true,
      },
      if (m.kind == 'file' || m.kind == 'image')
        'attachments/$cid/${m.id}': null,
      if (m.anchor != null)
        'interactions/$cid/${m.replyTo}/anchors/${m.id}': null,
    });
  }

  Future<List<ChatMessage>> search(
    String cid,
    String text, {
    String? kind,
    bool Function()? cancelled,
  }) async {
    _check(network: true);
    final prefs = fields(await rest.request(uid, 'GET', 'chatPrefs/$uid/$cid'));
    final results = <ChatMessage>[];
    ChatMessage? cursor;
    while (results.length < 100) {
      if (cancelled?.call() == true) return [];
      _check(network: true);
      Query query = db.ref('messages/$cid').orderByChild('createdAt');
      if (cursor != null) {
        query = query.endBefore(cursor.createdAt, key: cursor.id);
      }
      final snap = await query.limitToLast(30).get();
      final rows =
          snap.children
              .map((e) => ChatMessage.decode(e.key!, e.value))
              .nonNulls
              .toList()
            ..sort(ChatMessage.compare);
      results.addAll(
        visible(rows, prefs).reversed.where(
          (m) =>
              !m.recalled &&
              (kind == null || m.kind == kind) &&
              m.content.toLowerCase().contains(text.toLowerCase()),
        ),
      );
      if (rows.length < 30 ||
          rows.first.createdAt <= (prefs['clearedAt'] as int? ?? 0)) {
        break;
      }
      cursor = rows.first;
    }
    return results.take(100).toList();
  }

  Future<List<ChatMessage>> historyAround(
    String cid,
    ChatMessage target,
  ) async {
    _check(network: true);
    final timeline = db.ref('messages/$cid').orderByChild('createdAt');
    final results = await Future.wait([
      timeline.endAt(target.createdAt, key: target.id).limitToLast(9).get(),
      timeline
          .startAfter(target.createdAt, key: target.id)
          .limitToFirst(8)
          .get(),
    ]);
    return [
      for (final snapshot in results)
        for (final row in snapshot.children)
          ?ChatMessage.decode(row.key!, row.value),
    ]..sort(ChatMessage.compare);
  }

  Future<ChatPageData> historyBefore(String cid, ChatMessage cursor) async {
    _check(network: true);
    final snapshot = await db
        .ref('messages/$cid')
        .orderByChild('createdAt')
        .endBefore(cursor.createdAt, key: cursor.id)
        .limitToLast(30)
        .get();
    final rows =
        snapshot.children
            .map((entry) => ChatMessage.decode(entry.key!, entry.value))
            .nonNulls
            .toList()
          ..sort(ChatMessage.compare);
    return ChatPageData(rows, cached: false, mayHaveOlder: rows.length == 30);
  }

  Future<void> followQuestion(String cid, String mid, bool follow) async {
    _check(network: true);
    final path = 'questionFollows/$uid/$cid/$mid';
    await rest.request(uid, 'PATCH', '', {
      'interactions/$cid/$mid/followers/$uid': follow ? true : null,
      (follow ? '$path/active' : path): follow ? true : null,
    });
  }

  Future<void> updateContact(String peer, String? mine, String? theirs) async {
    _check(network: true);
    await rest.request(uid, 'PATCH', '', {
      'contacts/$uid/$peer': mine,
      'contacts/$peer/$uid': theirs,
    });
  }

  Future<List<ChatMessage>> studyQuestions(
    String cid,
    Map<String, dynamic> prefs,
  ) async {
    final List<ChatMessage> messages;
    if (online) {
      final snapshot = await db
          .ref('messages/$cid')
          .orderByChild('kind')
          .equalTo('question')
          .limitToLast(100)
          .get();
      messages = [
        for (final row in snapshot.children)
          ?ChatMessage.decode(row.key!, row.value),
      ];
    } else {
      messages = (await getCachedMessages(cid))
          .where((m) => m.kind == 'question')
          .toList();
    }
    return visible(messages, prefs).where((m) => !m.recalled).toList()
      ..sort((a, b) => ChatMessage.compare(b, a));
  }

  Stream<List<T>> _combine<T>(List<Stream<T>> streams) =>
      streams.isEmpty ? Stream.value(<T>[]) : Rx.combineLatestList(streams);

  Stream<ChatSummary> _summary(
    String id,
    String title,
    String? peer,
    String avatar,
  ) {
    final presence = peer == null
        ? Stream.value(const ChatPresence(false, null))
        : watchPresence(peer);
    final timeline =
        Rx.combineLatest2(_recent(id, 30), value('chatPrefs/$uid/$id'), (
          rows,
          raw,
        ) {
          final pref = fields(raw);
          return (visible(rows, pref), pref);
        }).asyncMap((page) async {
          _check();
          await cache.saveMessages(uid, id, page.$1, snapshot: true);
          return page;
        });
    return Rx.combineLatest3(timeline, presence, watchReadPoint(id), (
      page,
      p,
      readPoint,
    ) {
      final pref = page.$2;
      final last = page.$1.lastOrNull;
      return ChatSummary(
        id: id,
        title: pref['nickname'] as String? ?? title,
        archived: pref['archived'] == true,
        pinned: pref['pinned'] == true,
        lastSender: last?.senderId,
        unreadCount: page.$1
            .where(
              (message) =>
                  message.senderId != uid &&
                  (readPoint?.isBefore(ChatReadPoint.message(message)) ?? true),
            )
            .length,
        peerUid: peer,
        avatar: avatar,
        last: last?.content ?? '',
        time: last?.createdAt ?? (pref.containsKey('clearedAt') ? -1 : 0),
        online: p.online,
      );
    });
  }

  Stream<ChatSummary> _direct(String id) =>
      value('directChats/$id').switchMap((raw) {
        final d = fields(raw);
        final peer = (d['first'] == uid ? d['second'] : d['first']) as String;
        return value(profileReadPath(uid, peer)).switchMap((raw) {
          final p = fields(raw);
          return _summary(
            id,
            p['displayName'] as String? ?? peer,
            peer,
            p['avatarId'] as String? ?? '',
          );
        });
      });

  /// Indexes supply candidate IDs only; canonical records authorize metadata.
  Stream<Map<String, Map<String, dynamic>>> watchVisibleRooms() {
    _check();
    return Rx.combineLatest2(
      value('userRoomMemberships/$uid'),
      value('userRoomInvitations/$uid'),
      (memberships, invitations) => visibleRoomIds(memberships, invitations),
    ).switchMap(
      (ids) =>
          _combine<MapEntry<String, Map<String, dynamic>>?>([
            for (final id in ids)
              Rx.combineLatest2(
                value('roomMembers/$id/$uid'),
                value('roomInvitations/$id/$uid'),
                (member, invitation) => member != null || invitation != null,
              ).switchMap(
                (authorized) => authorized
                    ? value('rooms/$id')
                          .map((raw) {
                            final room = fields(raw);
                            return room.isEmpty ? null : MapEntry(id, room);
                          })
                          .onErrorReturn(null)
                    : Stream<MapEntry<String, Map<String, dynamic>>?>.value(
                        null,
                      ),
              ),
          ]).map((rows) {
            _check();
            return {for (final row in rows.nonNulls) row.key: row.value};
          }),
    );
  }

  final _observedRoomIds = <String>{};
  Stream<List<ChatSummary>> _rooms() =>
      value('userRoomMemberships/$uid')
          .asyncMap((raw) async {
            _check();
            final ids = visibleRoomIds(raw, null);
            for (final removed in _observedRoomIds.difference(ids)) {
              await cache.forget(uid, removed);
            }
            _observedRoomIds
              ..clear()
              ..addAll(ids);
            return ids;
          })
          .switchMap((ids) {
            return _combine<ChatSummary?>([
              for (final id in ids)
                value('roomMembers/$id/$uid')
                    .asyncMap((member) async {
                      _check();
                      if (member == null) await cache.forget(uid, id);
                      return member;
                    })
                    .switchMap(
                      (member) => member == null
                          ? Stream<ChatSummary?>.value(null)
                          : value('rooms/$id')
                                .switchMap((room) {
                                  final metadata = fields(room);
                                  if (metadata.isEmpty) {
                                    return Stream<ChatSummary?>.value(null);
                                  }
                                  return _summary(
                                    id,
                                    metadata['roomName'] as String? ?? id,
                                    null,
                                    '',
                                  );
                                })
                                .onErrorReturn(null),
                    ),
            ]).map((rows) => rows.nonNulls.toList());
          });

  @override
  Stream<List<ChatSummary>> watchConversations(String uid) {
    _check();
    if (uid != this.uid) {
      throw const ChatFailure('Chỉ xem được hội thoại của chính mình.');
    }
    return _conversations;
  }

  late final Stream<List<ChatSummary>> _conversations = _watchInbox()
      .shareReplay(maxSize: 1);
  late final Stream<List<ChatSummary>> _roomConversations = _rooms()
      .shareReplay(maxSize: 1);
  Stream<List<ChatSummary>> _watchInbox() {
    return connection.switchMap((connected) {
      if (!connected) {
        // Offline authorization cannot be rechecked. Remove old room previews
        // and their messages instead of replaying potentially revoked access.
        return Stream.fromFuture(() async {
          final rows = await cache.summaries(uid);
          for (final room in rows.where((row) => row.id.startsWith('room_'))) {
            await cache.forget(uid, room.id);
          }
          _check();
          return rows.where((row) => !row.id.startsWith('room_')).toList();
        }());
      }
      final direct = value('userDirectChats/$uid').switchMap(
        (raw) => _combine([for (final id in fields(raw).keys) _direct(id)]),
      );
      return Rx.combineLatest2(
        direct,
        _roomConversations,
        (d, g) => ([...d, ...g]..removeWhere((r) => r.time < 0))
          ..sort((a, b) {
            if (a.pinned != b.pinned) return a.pinned ? -1 : 1;
            final t = b.time.compareTo(a.time);
            return t == 0 ? a.id.compareTo(b.id) : t;
          }),
      ).asyncMap((rows) async {
        _check();
        await cache.saveSummaries(uid, rows);
        return rows;
      });
    });
  }
}

import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import '../domain/chat.dart';

class ChatCache {
  ChatCache(this.factory);
  final DatabaseFactory factory;
  Future<Database>? _database;
  Future<Database> get _db => _database ??= factory.openDatabase(
    'study_chat_tv2.db',
    options: OpenDatabaseOptions(
      version: 3,
      onUpgrade: (db, old, _) async {
        if (old < 2) {
          await db.execute('ALTER TABLE messages ADD COLUMN kind TEXT');
          await db.execute('ALTER TABLE messages ADD COLUMN reply_to TEXT');
          await db.execute(
            'ALTER TABLE messages ADD COLUMN recalled INTEGER DEFAULT 0',
          );
          await db.execute(
            'ALTER TABLE conversations ADD COLUMN archived INTEGER DEFAULT 0',
          );
          await db.execute(
            'ALTER TABLE conversations ADD COLUMN pinned INTEGER DEFAULT 0',
          );
        }
        await db.execute('ALTER TABLE messages ADD COLUMN anchor TEXT');
      },
      onCreate: (db, _) async {
        await db.execute(
          'CREATE TABLE messages(owner_uid TEXT NOT NULL, conversation_id TEXT NOT NULL, message_id TEXT NOT NULL, kind TEXT, reply_to TEXT, anchor TEXT, recalled INTEGER DEFAULT 0,sender_id TEXT NOT NULL, content TEXT NOT NULL, created_at INTEGER NOT NULL, PRIMARY KEY(owner_uid, message_id))',
        );
        await db.execute(
          'CREATE INDEX recent ON messages(owner_uid, conversation_id, created_at DESC, message_id DESC)',
        );
        await db.execute(
          'CREATE TABLE conversations(owner_uid TEXT NOT NULL, conversation_id TEXT NOT NULL, archived INTEGER DEFAULT 0,pinned INTEGER DEFAULT 0,title TEXT NOT NULL, peer_uid TEXT, avatar TEXT NOT NULL, last TEXT NOT NULL, time INTEGER NOT NULL, PRIMARY KEY(owner_uid, conversation_id))',
        );
      },
    ),
  );

  Future<void> saveMessages(
    String uid,
    String cid,
    List<ChatMessage> messages, {
    bool snapshot = false,
  }) async {
    final db = await _db;
    await db.transaction((tx) async {
      final batch = tx.batch();
      if (snapshot) {
        batch.delete(
          'messages',
          where: 'owner_uid=? AND conversation_id=?',
          whereArgs: [uid, cid],
        );
      }
      for (final m in messages) {
        batch.insert('messages', {
          'owner_uid': uid,
          'conversation_id': cid,
          'message_id': m.id,
          'sender_id': m.senderId,
          'kind': m.kind,
          'reply_to': m.replyTo,
          'anchor': m.anchor == null ? null : jsonEncode(m.anchor!.toJson()),
          'recalled': m.recalled ? 1 : 0,
          'content': m.content,
          'created_at': m.createdAt,
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }
      batch.rawDelete(
        'DELETE FROM messages WHERE owner_uid=? AND conversation_id=? AND message_id NOT IN (SELECT message_id FROM messages WHERE owner_uid=? AND conversation_id=? ORDER BY created_at DESC,message_id DESC LIMIT 30)',
        [uid, cid, uid, cid],
      );
      await batch.commit(noResult: true);
    });
  }

  Future<List<ChatMessage>> read(String uid, String cid) async {
    final rows = await (await _db).query(
      'messages',
      where: 'owner_uid=? AND conversation_id=?',
      whereArgs: [uid, cid],
      orderBy: 'created_at ASC,message_id ASC',
    );
    return [
      for (final r in rows)
        ChatMessage(
          r['message_id'] as String,
          r['sender_id'] as String,
          r['content'] as String,
          r['created_at'] as int,
          kind: r['kind'] as String?,
          replyTo: r['reply_to'] as String?,
          anchor: r['anchor'] is String
              ? QuestionAnchor.decode(jsonDecode(r['anchor'] as String))
              : null,
          recalled: r['recalled'] == 1,
        ),
    ];
  }

  Future<void> saveSummaries(String uid, List<ChatSummary> rows) async {
    final db = await _db;
    await db.transaction((tx) async {
      final ids = rows.map((r) => r.id).toSet();
      final old = await tx.query(
        'conversations',
        columns: ['conversation_id'],
        where: 'owner_uid=?',
        whereArgs: [uid],
      );
      for (final r in old) {
        final id = r['conversation_id'] as String;
        if (!ids.contains(id)) await _forget(tx, uid, id);
      }
      final batch = tx.batch();
      for (final r in rows) {
        batch.insert('conversations', {
          'owner_uid': uid,
          'conversation_id': r.id,
          'title': r.title,
          'archived': r.archived ? 1 : 0,
          'pinned': r.pinned ? 1 : 0,
          'peer_uid': r.peerUid,
          'avatar': r.avatar,
          'last': r.last,
          'time': r.time,
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }
      await batch.commit(noResult: true);
    });
  }

  Future<List<ChatSummary>> summaries(String uid) async {
    final rows = await (await _db).query(
      'conversations',
      where: 'owner_uid=?',
      whereArgs: [uid],
      orderBy: 'time DESC,conversation_id',
    );
    return [
      for (final r in rows)
        ChatSummary(
          id: r['conversation_id'] as String,
          title: r['title'] as String,
          archived: r['archived'] == 1,
          pinned: r['pinned'] == 1,
          peerUid: r['peer_uid'] as String?,
          avatar: r['avatar'] as String,
          last: r['last'] as String,
          time: r['time'] as int,
        ),
    ];
  }

  Future<void> _forget(DatabaseExecutor db, String uid, String cid) async {
    for (final table in ['messages', 'conversations']) {
      await db.delete(
        table,
        where: 'owner_uid=? AND conversation_id=?',
        whereArgs: [uid, cid],
      );
    }
  }

  Future<void> forget(String uid, String cid) async =>
      (await _db).transaction((tx) => _forget(tx, uid, cid));
}

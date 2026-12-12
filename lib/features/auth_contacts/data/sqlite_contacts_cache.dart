import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import '../domain/contracts.dart';
import '../domain/models.dart';
import '../domain/enhancements.dart';

/// A separate DB owned solely by TV1; no shared migrations or chat tables.
class SqliteContactsCache
    implements ContactsCache, ContactPreferenceStore, PasswordAttemptStore {
  SqliteContactsCache({DatabaseFactory? factory, String? databasePath})
    : _factory = factory ?? databaseFactory,
      _path = databasePath;
  final DatabaseFactory _factory;
  final String? _path;
  Future<Database>? _opening;

  Future<Database> _database() => _opening ??= _open();

  Future<String> _resolveDbPath() async {
    if (_path != null) return _path;
    if (!kIsWeb) {
      try {
        final dir = await getApplicationDocumentsDirectory();
        return p.join(dir.path, 'auth_contacts_v1.db');
      } catch (_) {
        // Fallback when platform channels are unavailable (e.g. unit tests).
      }
    }
    return p.join(await _factory.getDatabasesPath(), 'auth_contacts_v1.db');
  }

  Future<Database> _open() async {
    final path = await _resolveDbPath();
    return _factory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 3,
        onCreate: (db, version) async {
          await db.execute('''CREATE TABLE contacts (
          owner_uid TEXT NOT NULL,
          contact_uid TEXT NOT NULL,
          display_name TEXT NOT NULL,
          avatar_id TEXT NOT NULL,
          class_name TEXT NOT NULL,
          updated_at INTEGER NOT NULL,
          PRIMARY KEY (owner_uid, contact_uid)
        )''');
          await _createPreferences(db);
          await _createPasswordAttempts(db);
        },
        onUpgrade: (db, oldVersion, newVersion) async {
          if (oldVersion < 2) await _createPreferences(db);
          if (oldVersion < 3) await _createPasswordAttempts(db);
        },
      ),
    );
  }

  Future<void> _createPasswordAttempts(DatabaseExecutor db) => db.execute('''
    CREATE TABLE password_login_attempts (
      email TEXT NOT NULL PRIMARY KEY,
      failures INTEGER NOT NULL,
      locked_until INTEGER
    )''');

  @override
  Future<PasswordAttempts?> readPasswordAttempts(String email) async {
    final db = await _database();
    final rows = await db.query(
      'password_login_attempts',
      where: 'email = ?',
      whereArgs: [email],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    final row = rows.single;
    final lockedUntil = row['locked_until'] as int?;
    return (
      failures: row['failures'] as int,
      lockedUntil: lockedUntil == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(lockedUntil),
    );
  }

  @override
  Future<void> writePasswordAttempts(
    String email,
    PasswordAttempts? state,
  ) async {
    final db = await _database();
    if (state == null) {
      await db.delete(
        'password_login_attempts',
        where: 'email = ?',
        whereArgs: [email],
      );
      return;
    }
    await db.insert('password_login_attempts', {
      'email': email,
      'failures': state.failures,
      'locked_until': state.lockedUntil?.millisecondsSinceEpoch,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> _createPreferences(DatabaseExecutor db) => db.execute('''
    CREATE TABLE contact_preferences (
      owner_uid TEXT NOT NULL, contact_uid TEXT NOT NULL,
      favorite INTEGER NOT NULL DEFAULT 0 CHECK(favorite IN (0,1)),
      note TEXT NOT NULL DEFAULT '' CHECK(length(note) <= 300),
      PRIMARY KEY(owner_uid, contact_uid)
    )''');

  @override
  Future<Map<String, ContactPreference>> readPreferences(
    String ownerUid,
  ) async {
    final db = await _database();
    final rows = await db.query(
      'contact_preferences',
      where: 'owner_uid = ?',
      whereArgs: [ownerUid],
    );
    return {
      for (final row in rows)
        row['contact_uid'] as String: ContactPreference(
          favorite: row['favorite'] == 1,
          note: row['note'] as String,
        ),
    };
  }

  @override
  Future<void> savePreference(
    String ownerUid,
    String contactUid, {
    bool? favorite,
    String? note,
  }) async {
    final db = await _database();
    await db.transaction((txn) async {
      final existing = await txn.query(
        'contact_preferences',
        where: 'owner_uid = ? AND contact_uid = ?',
        whereArgs: [ownerUid, contactUid],
      );
      final old = existing.isEmpty ? <String, Object?>{} : existing.single;
      final nextFavorite = favorite == null
          ? (old['favorite'] ?? 0)
          : (favorite ? 1 : 0);
      final nextNote = note ?? old['note'] ?? '';
      if (existing.isEmpty) {
        await txn.insert('contact_preferences', {
          'owner_uid': ownerUid,
          'contact_uid': contactUid,
          'favorite': nextFavorite,
          'note': nextNote,
        });
      } else {
        await txn.update(
          'contact_preferences',
          {'favorite': nextFavorite, 'note': nextNote},
          where: 'owner_uid = ? AND contact_uid = ?',
          whereArgs: [ownerUid, contactUid],
        );
      }
    });
  }

  @override
  Future<void> deletePreference(String ownerUid, String contactUid) async {
    final db = await _database();
    await db.delete(
      'contact_preferences',
      where: 'owner_uid = ? AND contact_uid = ?',
      whereArgs: [ownerUid, contactUid],
    );
  }

  @override
  Future<List<Contact>> read(String ownerUid) async {
    final db = await _database();
    final rows = await db.query(
      'contacts',
      where: 'owner_uid = ?',
      whereArgs: [ownerUid],
      orderBy: 'display_name COLLATE NOCASE, contact_uid',
    );
    return rows
        .map(
          (row) => Contact(
            profile: StudentProfile(
              uid: row['contact_uid'] as String,
              displayName: row['display_name'] as String,
              email: '',
              avatarId: row['avatar_id'] as String,
              className: row['class_name'] as String,
            ),
            updatedAt: row['updated_at'] as int,
          ),
        )
        .toList();
  }

  @override
  Future<void> replace(String ownerUid, List<Contact> contacts) async {
    final db = await _database();
    await db.transaction((txn) async {
      await txn.delete(
        'contacts',
        where: 'owner_uid = ?',
        whereArgs: [ownerUid],
      );
      for (final contact in contacts) {
        final profile = contact.profile;
        await txn.insert('contacts', {
          'owner_uid': ownerUid,
          'contact_uid': profile.uid,
          'display_name': profile.displayName,
          'avatar_id': profile.avatarId,
          'class_name': profile.className,
          'updated_at': contact.updatedAt,
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }
    });
  }

  @override
  Future<void> close() async {
    if (_opening != null) await (await _opening!).close();
    _opening = null;
  }
}

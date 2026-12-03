// Tests remain portable when the group chooses a different package name.
// ignore_for_file: avoid_relative_lib_imports

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../../lib/features/auth_contacts/auth_contacts.dart';

import 'support/fakes.dart';

void main() {
  sqfliteFfiInit();
  late Directory directory;
  late SqliteContactsCache cache;
  setUp(() async {
    directory = await Directory.systemTemp.createTemp('tv1_sqlite_');
    cache = SqliteContactsCache(
      factory: databaseFactoryFfi,
      databasePath: '${directory.path}/contacts.db',
    );
  });
  tearDown(() async {
    await cache.close();
    await directory.delete(recursive: true);
  });
  test('real SQLite composite key prevents duplicate contacts', () async {
    await cache.replace('A', [
      const Contact(profile: bobProfile, updatedAt: 1),
      const Contact(profile: bobProfile, updatedAt: 2),
    ]);
    final records = await cache.read('A');
    expect(records.length, 1);
    expect(records.single.updatedAt, 2);
  });
  test('real SQLite isolates owners and replacement never clears B', () async {
    await cache.replace('A', [
      const Contact(profile: bobProfile, updatedAt: 1),
    ]);
    await cache.replace('B', [
      const Contact(profile: aliceProfile, updatedAt: 2),
    ]);
    await cache.replace('A', []);
    expect(await cache.read('A'), isEmpty);
    expect((await cache.read('B')).single.profile.uid, 'A');
  });
  test(
    'real SQLite survives close and reopen without storing credentials',
    () async {
      await cache.replace('A', [
        const Contact(profile: bobProfile, updatedAt: 1),
      ]);
      await cache.close();
      cache = SqliteContactsCache(
        factory: databaseFactoryFfi,
        databasePath: '${directory.path}/contacts.db',
      );
      expect(
        (await cache.read('A')).single.profile.displayName,
        bobProfile.displayName,
      );
      final db = await databaseFactoryFfi.openDatabase(
        '${directory.path}/contacts.db',
      );
      final schema = await db.rawQuery('PRAGMA table_info(contacts)');
      expect(schema.map((c) => c['name']), [
        'owner_uid',
        'contact_uid',
        'display_name',
        'avatar_id',
        'class_name',
        'updated_at',
      ]);
      await db.close();
    },
  );

  test(
    'version 1 migrates to version 3 without losing existing contacts',
    () async {
      final path = '${directory.path}/contacts.db';
      final legacy = await databaseFactoryFfi.openDatabase(
        path,
        options: OpenDatabaseOptions(
          version: 1,
          onCreate: (db, version) async {
            await db.execute(
              'CREATE TABLE contacts(owner_uid TEXT NOT NULL,contact_uid TEXT NOT NULL,display_name TEXT NOT NULL,avatar_id TEXT NOT NULL,class_name TEXT NOT NULL,updated_at INTEGER NOT NULL,PRIMARY KEY(owner_uid,contact_uid))',
            );
            await db.insert('contacts', {
              'owner_uid': 'A',
              'contact_uid': 'B',
              'display_name': 'Bình Trần',
              'avatar_id': 'avatar_02',
              'class_name': 'CNTT',
              'updated_at': 1,
            });
          },
        ),
      );
      await legacy.close();
      expect((await cache.read('A')).single.profile.uid, 'B');
      await cache.savePreference(
        'A',
        'B',
        favorite: true,
        note: 'Ghi chú sau nâng cấp',
      );
      expect((await cache.readPreferences('A'))['B']!.favorite, isTrue);
      expect((await cache.read('A')).single.profile.displayName, 'Bình Trần');
      final unlock = DateTime(2026, 1, 1, 12, 5);
      await cache.writePasswordAttempts(alice.email, (
        failures: 4,
        lockedUntil: unlock,
      ));
      await cache.close();
      expect(await cache.readPasswordAttempts(alice.email), (
        failures: 4,
        lockedUntil: unlock,
      ));
      expect(await cache.readPasswordAttempts(bob.email), isNull);
      expect((await cache.readPreferences('A'))['B']!.favorite, isTrue);
    },
  );

  test(
    'real SQLite preferences merge updates, persist and isolate owners',
    () async {
      await cache.savePreference('A', 'B', favorite: true, note: 'Ghi chú A');
      await cache.savePreference('A', 'B', favorite: false);
      await cache.savePreference('B', 'A', note: 'Ghi chú B');
      await cache.close();
      cache = SqliteContactsCache(
        factory: databaseFactoryFfi,
        databasePath: '${directory.path}/contacts.db',
      );
      expect((await cache.readPreferences('A'))['B']!.note, 'Ghi chú A');
      expect((await cache.readPreferences('A'))['B']!.favorite, isFalse);
      await cache.deletePreference('A', 'B');
      expect(await cache.readPreferences('A'), isEmpty);
      expect((await cache.readPreferences('B'))['A']!.note, 'Ghi chú B');
    },
  );
}

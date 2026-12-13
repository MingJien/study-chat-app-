import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:study_chat_app/features/auth_contacts/auth_contacts.dart';

import 'support/fakes.dart';

void main() {
  late FakeIdentity auth;
  late FakeStore store;
  late MemoryCache cache;
  late AuthContactsRepository repo;
  late DateTime now;
  setUp(() async {
    auth = FakeIdentity(alice);
    store = FakeStore();
    cache = MemoryCache();
    now = DateTime.utc(2026, 1, 1);
    repo = AuthContactsRepository(auth, store, cache, now: () => now);
    await tick();
  });
  tearDown(() async {
    await repo.dispose();
    await auth.events.close();
    await store.connected.close();
    await store.changed.close();
    await store.profileEvents.close();
  });

  test(
    'registration uses Firebase-generated UID and keeps exact password',
    () async {
      auth.switchTo(null);
      await tick();
      await repo.register('  Nguyễn An  ', ' AN@TEST.EDU ', '  abc123 ');
      final profile = store.profiles['generated-uid']!;
      expect(profile.displayName, 'Nguyễn An');
      expect(profile.email, 'an@test.edu');
      expect(profile.uid, auth.current!.uid);
      expect(auth.passwords.single, '  abc123 ');
    },
  );
  test(
    'missing profile is repaired after a partially failed registration',
    () async {
      store.failProfile = true;
      await expectLater(
        repo.register('An mới', 'new@test.edu', 'abc123'),
        throwsA(isA<AuthContactsException>()),
      );
      expect(auth.current, isNotNull);
      store.failProfile = false;
      final result = await repo.ensureOwnProfile();
      expect(result.displayName, 'An mới');
      await repo.ensureOwnProfile();
      expect(
        store.profiles.keys.where((uid) => uid == result.uid),
        hasLength(1),
      );
    },
  );
  test(
    'AuthGate profile preparation waits for registration name update',
    () async {
      late Future<StudentProfile> prepared;
      final sub = auth.events.stream.listen((user) {
        if (user != null) prepared = repo.ensureOwnProfile();
      });
      await repo.register('Đúng họ tên', 'new@test.edu', 'abc123');
      expect((await prepared).displayName, 'Đúng họ tên');
      await sub.cancel();
    },
  );
  test('legacy avatar remains unchanged when editing a profile', () async {
    store.profiles['A'] = const StudentProfile(
      uid: 'A',
      email: 'alice@test.edu',
      displayName: 'An Nguyễn',
      avatarId: 'avatar_default',
    );
    await repo.updateOwnProfile(
      const ProfileDraft(
        displayName: 'Tên mới',
        avatarId: 'avatar_default',
        bio: 'Đã cập nhật',
      ),
    );
    expect(store.profiles['A']!.avatarId, 'avatar_default');
    expect(store.profiles['A']!.bio, 'Đã cập nhật');
    await expectLater(
      repo.updateOwnProfile(
        const ProfileDraft(
          displayName: 'Tên khác',
          avatarId: 'unknown_new_avatar',
        ),
      ),
      throwsA(
        isA<AuthContactsException>().having(
          (error) => error.code,
          'code',
          'invalid-profile',
        ),
      ),
    );
  });

  test('existing profile is never overwritten when logging in', () async {
    final result = await repo.ensureOwnProfile();
    expect(identical(result, aliceProfile), isTrue);
    expect(store.profiles.length, 2);
    expect(store.publicProfiles['A']?.displayName, aliceProfile.displayName);
    expect(store.publicProfiles['A']?.email, isEmpty);
  });
  test(
    'public projection preserves missing optional fields and strips secrets',
    () {
      expect(
        publicProfileProjection({
          'uid': 'B',
          'displayName': 'Bạn B',
          'email': 'private@example.com',
          'bio': 'private',
          'description': 'private',
        }),
        {'uid': 'B', 'displayName': 'Bạn B'},
      );
    },
  );
  test('add contact works with private peer profile reads denied', () async {
    store.denyPrivatePeer = true;
    await repo.addContact('B');
    expect(store.links['A'], contains('B'));
    expect(
      (await repo.getContacts('A')).contacts.single.profile.email,
      isEmpty,
    );
  });
  test(
    'missing public projection stays hidden until owner repairs it',
    () async {
      store.publicProfiles.remove('B');
      expect(await repo.getUserProfile('B'), isNull);
      await repo.signOut();
      auth.switchTo(bob);
      await tick();
      await repo.ensureOwnProfile();
      expect(store.publicProfiles['B']?.displayName, bobProfile.displayName);
      expect(store.publicProfiles['B']?.email, isEmpty);
    },
  );
  test('missing profile never derives a public name from email', () async {
    await repo.signOut();
    auth.switchTo(
      const AuthIdentity(uid: 'C', email: 'sensitive.personal@example.com'),
    );
    await tick();
    final created = await repo.ensureOwnProfile();
    expect(created.displayName, 'Người dùng');
    expect(created.email, 'sensitive.personal@example.com');
    expect(store.publicProfiles['C']?.displayName, 'Người dùng');
    expect(store.publicProfiles['C']?.email, isEmpty);
  });
  test('other users expose only public profile fields', () async {
    final own = await repo.getUserProfile('A');
    final other = await repo.getUserProfile('B');
    expect(own?.email, aliceProfile.email);
    expect(other?.displayName, bobProfile.displayName);
    expect(other?.email, isEmpty);
    expect(other?.bio, isEmpty);
    expect((await repo.watchUserProfile('B').first)?.email, isEmpty);
  });
  test('invalid registration fails before Auth call', () async {
    await expectLater(
      repo.register(' ', 'wrong', '1'),
      throwsA(isA<AuthContactsException>()),
    );
    expect(auth.passwords, isEmpty);
  });
  test(
    'duplicate email and invalid credentials propagate typed errors',
    () async {
      auth.failure = const AuthContactsException(
        'email-already-in-use',
        'Email trùng',
      );
      await expectLater(
        repo.register('An', 'an@test.edu', 'abc123'),
        throwsA(
          predicate(
            (e) =>
                e is AuthContactsException && e.code == 'email-already-in-use',
          ),
        ),
      );
      auth.failure = const AuthContactsException(
        'invalid-credential',
        'Sai mật khẩu',
      );
      await expectLater(
        repo.signIn('an@test.edu', 'abc123'),
        throwsA(isA<AuthContactsException>()),
      );
    },
  );
  test('four wrong passwords lock only that email for five minutes', () async {
    await repo.signOut();
    const wrong = AuthContactsException('invalid-credential', 'Thông tin sai.');
    final denied = throwsA(same(wrong));
    final locked = throwsA(
      isA<AuthContactsException>().having(
        (error) => error.code,
        'code',
        'password-login-locked',
      ),
    );
    auth.failure = wrong;
    for (var i = 0; i < 3; i++) {
      await expectLater(repo.signIn(alice.email, 'Wrong1'), denied);
    }
    await expectLater(
      repo.signIn(' ALICE@TEST.EDU ', 'Wrong1'),
      throwsA(
        isA<AuthContactsException>().having(
          (error) => error.message,
          'message',
          'Vui lòng thử lại sau 5 phút.',
        ),
      ),
    );
    auth.failure = null;
    await expectLater(repo.signIn(alice.email, 'Right1'), locked);
    expect(auth.current, isNull);
    await repo.signIn(bob.email, 'Right1');
    expect(auth.current?.uid, bob.uid);
    await repo.signOut();
    now = now.add(const Duration(minutes: 4, seconds: 59));
    await expectLater(repo.signIn(alice.email, 'Right1'), locked);
    now = now.add(const Duration(seconds: 1));
    auth.failure = wrong;
    await expectLater(repo.signIn(alice.email, 'Wrong1'), denied);
    auth.failure = null;
    await repo.signIn(alice.email, 'Right1');
    await repo.signOut();
    auth.failure = wrong;
    for (var i = 0; i < 3; i++) {
      await expectLater(repo.signIn(alice.email, 'Wrong1'), denied);
    }
  });
  test(
    'invalid input and network errors do not count as wrong passwords',
    () async {
      const offline = AuthContactsException(
        'network-request-failed',
        'Offline',
      );
      auth.failure = offline;
      for (var i = 0; i < 4; i++) {
        await expectLater(
          repo.signIn(alice.email, 'letters'),
          throwsA(
            isA<AuthContactsException>().having(
              (error) => error.code,
              'code',
              'invalid-input',
            ),
          ),
        );
        await expectLater(
          repo.signIn(alice.email, 'Right1'),
          throwsA(same(offline)),
        );
      }
      auth.failure = null;
      await repo.signIn(alice.email, 'Right1');
    },
  );
  test(
    'password counts Unicode characters and requires a letter and digit',
    () {
      expect(ProfileValidation.password('á1'), 'Cần điền thêm 4 ký tự.');
      expect(ProfileValidation.password('abc😀1'), 'Cần điền thêm 1 ký tự.');
      expect(
        ProfileValidation.password('123456'),
        'Mật khẩu phải có cả chữ và số.',
      );
      expect(ProfileValidation.password('Đabc12'), isNull);
    },
  );
  test('profile update changes both Firebase profile and Auth name', () async {
    await repo.updateOwnProfile(
      const ProfileDraft(
        displayName: 'Tên mới',
        avatarId: 'avatar_03',
        className: 'CTK',
        bio: 'Xin chào',
      ),
    );
    expect(auth.current!.displayName, 'Tên mới');
    expect(store.profiles['A']!.avatarId, 'avatar_03');
    expect(store.profiles['B'], bobProfile);
  });
  test(
    'partial Auth name failure is recoverable from canonical profile',
    () async {
      auth.failName = true;
      await expectLater(
        repo.updateOwnProfile(
          const ProfileDraft(displayName: 'Đã lưu', avatarId: 'avatar_01'),
        ),
        throwsA(
          predicate(
            (e) =>
                e is AuthContactsException && e.code == 'profile-sync-pending',
          ),
        ),
      );
      auth.failName = false;
      await repo.ensureOwnProfile();
      expect(auth.current!.displayName, 'Đã lưu');
    },
  );
  test('invalid avatar and overlength bio are rejected', () async {
    await expectLater(
      repo.updateOwnProfile(
        const ProfileDraft(displayName: 'An', avatarId: 'other'),
      ),
      throwsA(isA<AuthContactsException>()),
    );
    await expectLater(
      repo.updateOwnProfile(
        ProfileDraft(displayName: 'An', avatarId: 'avatar_01', bio: 'x' * 151),
      ),
      throwsA(isA<AuthContactsException>()),
    );
  });
  test('add is one-way, idempotent, and caches confirmed records', () async {
    await Future.wait([repo.addContact('B'), repo.addContact('B')]);
    await repo.addContact('B');
    expect(store.links['A'], {'B'});
    expect(store.links['B'], isNull);
    expect((await cache.read('A')).single.profile.uid, 'B');
  });
  test('self and nonexistent contact are rejected', () async {
    await expectLater(
      repo.addContact('A'),
      throwsA(isA<AuthContactsException>()),
    );
    await expectLater(
      repo.addContact('missing'),
      throwsA(isA<AuthContactsException>()),
    );
    expect(store.links, isEmpty);
  });
  test('remove touches only the owner contact relationship', () async {
    store.links['A'] = {'B'};
    store.links['B'] = {'A'};
    await repo.removeContact('B');
    expect(store.links['A'], isEmpty);
    expect(store.links['B'], {'A'});
    expect(store.profiles.length, 2);
  });
  test(
    'offline add/remove are blocked without changing server or cache',
    () async {
      store.setOnline(false);
      await tick();
      await expectLater(
        repo.addContact('B'),
        throwsA(
          predicate((e) => e is AuthContactsException && e.code == 'offline'),
        ),
      );
      await expectLater(
        repo.removeContact('B'),
        throwsA(isA<AuthContactsException>()),
      );
      expect(store.links, isEmpty);
      expect(cache.rows, isEmpty);
      expect(repo.currentUser!.uid, 'A');
    },
  );
  test('offline contacts come from SQLite port for current UID only', () async {
    cache.rows['A'] = [const Contact(profile: bobProfile, updatedAt: 1)];
    store.setOnline(false);
    await tick();
    final result = await repo.getContacts('A');
    expect(result.isCached, isTrue);
    expect(result.contacts.length, 1);
    await expectLater(
      repo.getContacts('B'),
      throwsA(isA<AuthContactsException>()),
    );
  });
  test('switching A to B cannot read cache of A', () async {
    cache.rows['A'] = [const Contact(profile: bobProfile, updatedAt: 1)];
    await repo.signOut();
    auth.switchTo(bob);
    await tick();
    store.setOnline(false);
    await tick();
    expect((await repo.getContacts('B')).contacts, isEmpty);
    await expectLater(
      repo.getContacts('A'),
      throwsA(isA<AuthContactsException>()),
    );
  });
  test('search excludes self and never matches private email', () async {
    expect(await repo.searchStudents('a'), isEmpty);
    expect(await repo.searchStudents('test.edu'), isEmpty);
    expect((await repo.searchStudents('Bình')).map((p) => p.uid), ['B']);
    expect((await repo.searchStudents('Bình')).single.email, isEmpty);
  });
  test('in-flight search result from A is rejected after B signs in', () async {
    store.pendingSearch = Completer<List<StudentProfile>>();
    final future = repo.searchStudents('test');
    final expectation = expectLater(
      future,
      throwsA(
        predicate(
          (e) => e is AuthContactsException && e.code == 'session-changed',
        ),
      ),
    );
    auth.switchTo(bob);
    await tick();
    store.pendingSearch!.complete([aliceProfile]);
    await expectation;
  });
  test(
    'old profile listener closes on signout and emits no peer changes',
    () async {
      final received = <StudentProfile?>[];
      var done = false;
      final sub = repo
          .watchUserProfile('B')
          .listen(received.add, onDone: () => done = true);
      await tick();
      await repo.signOut();
      await tick();
      store.profiles['B'] = const StudentProfile(
        uid: 'B',
        displayName: 'Changed',
        email: 'b@test.edu',
      );
      store.profileEvents.add(null);
      await tick();
      expect(done, isTrue);
      expect(received.length, 1);
      await sub.cancel();
    },
  );
  test('cache is emitted before remote refresh', () async {
    cache.rows['A'] = [const Contact(profile: bobProfile, updatedAt: 1)];
    store.links['A'] = {};
    final values = await repo.watchContacts('A').take(2).toList();
    expect(values.first.isCached, isTrue);
    expect(values.first.contacts.length, 1);
    expect(values.last.isCached, isFalse);
    expect(values.last.contacts, isEmpty);
  });
  test('watch errors surface without clearing valid cache', () async {
    cache.rows['A'] = [const Contact(profile: bobProfile, updatedAt: 1)];
    store.failContacts = true;
    final values = <ContactsSnapshot>[];
    final errors = <Object>[];
    final sub = repo.watchContacts('A').listen(values.add, onError: errors.add);
    await tick();
    await tick();
    expect(values.first.contacts.length, 1);
    expect(errors.single, isA<AuthContactsException>());
    expect(cache.rows['A']!.length, 1);
    await sub.cancel();
  });
  test(
    'connection stream does not lose a change immediately after subscribe',
    () async {
      store.setOnline(false);
      await tick();
      final states = <bool>[];
      final subscription = repo.watchConnection().listen(states.add);
      store.setOnline(true);
      await tick();
      expect(states, [false, true]);
      await subscription.cancel();
    },
  );

  test('unauthenticated data access is rejected', () async {
    await repo.signOut();
    await expectLater(
      repo.getUserProfile('B'),
      throwsA(isA<AuthContactsException>()),
    );
    expect(
      () => repo.watchContacts('A'),
      throwsA(isA<AuthContactsException>()),
    );
  });
}

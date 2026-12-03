// Tests stay portable when the group chooses a different package name.
// ignore_for_file: avoid_relative_lib_imports
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import '../../lib/features/auth_contacts/auth_contacts.dart';
import 'support/fakes.dart';

class SecurityIdentity extends FakeIdentity implements AccountSecurityGateway {
  SecurityIdentity([super.current]);
  String password = 'Initial1-password';
  @override
  Future<void> signInWithCustomToken(String token) async {
    if (token != 'valid-token') {
      throw const AuthContactsException(
        'invalid-credential',
        'Mã đăng nhập không hợp lệ.',
      );
    }
    switchTo(
      const AuthIdentity(
        uid: 'A',
        email: 'alice@test.edu',
        displayName: 'An Nguyễn',
        emailVerified: true,
      ),
    );
  }

  @override
  Future<void> reloadCurrentUser() async {
    current = AuthIdentity(
      uid: current!.uid,
      email: current!.email,
      displayName: current!.displayName,
      emailVerified: true,
    );
  }

  @override
  Future<void> changePassword(String old, String next) async {
    if (old != password) {
      throw const AuthContactsException(
        'invalid-credential',
        'Mật khẩu hiện tại chưa đúng.',
      );
    }
    password = next;
  }
}

class FakeEmail implements AccountEmailGateway {
  String? requestedEmail;
  int verificationRequests = 0;
  Completer<String>? pending;
  final challenge = EmailOtpChallenge(
    id: 'challenge',
    email: 'alice@test.edu',
    expiresAt: DateTime.now().add(const Duration(minutes: 5)),
    resendAt: DateTime.now().add(const Duration(minutes: 1)),
  );
  @override
  Future<EmailOtpChallenge> requestOtp(String email) async {
    requestedEmail = email;
    return challenge;
  }

  @override
  Future<String> verifyOtp(EmailOtpChallenge challenge, String code) async {
    if (pending != null) return pending!.future;
    if (code != '012345') {
      throw const AuthContactsException('invalid-otp', 'Mã sai hoặc hết hạn.');
    }
    return 'valid-token';
  }

  @override
  Future<void> requestPasswordReset(String email) async {
    requestedEmail = email;
  }

  @override
  Future<void> requestVerification() async {
    verificationRequests++;
  }

  @override
  void close() {}
}

class PreferenceCache extends MemoryCache implements ContactPreferenceStore {
  final preferences = <String, Map<String, ContactPreference>>{};
  @override
  Future<Map<String, ContactPreference>> readPreferences(String uid) async =>
      Map.of(preferences[uid] ?? {});
  @override
  Future<void> savePreference(
    String uid,
    String peer, {
    bool? favorite,
    String? note,
  }) async {
    final owner = preferences.putIfAbsent(uid, () => {});
    final old = owner[peer] ?? const ContactPreference();
    owner[peer] = ContactPreference(
      favorite: favorite ?? old.favorite,
      note: note ?? old.note,
    );
  }

  @override
  Future<void> deletePreference(String uid, String peer) async {
    preferences[uid]?.remove(peer);
  }
}

void main() {
  late SecurityIdentity auth;
  late FakeStore store;
  late PreferenceCache cache;
  late FakeEmail mail;
  late AuthContactsRepository repo;
  setUp(() async {
    auth = SecurityIdentity(alice);
    store = FakeStore();
    cache = PreferenceCache();
    mail = FakeEmail();
    repo = AuthContactsRepository(auth, store, cache, emailGateway: mail);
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
    'OTP normalizes email and existing Firebase UID/profile is reused',
    () async {
      await repo.signOut();
      final challenge = await repo.requestEmailOtp(' ALICE@Test.edu ');
      expect(mail.requestedEmail, 'alice@test.edu');
      await repo.signInWithEmailOtp(challenge, '012345');
      expect(repo.currentUser!.uid, 'A');
      expect(repo.currentUser!.emailVerified, isTrue);
      expect(store.profiles.length, 2);
    },
  );
  test('malformed and incorrect OTP never authenticate', () async {
    await repo.signOut();
    await expectLater(
      repo.signInWithEmailOtp(mail.challenge, '12a345'),
      throwsA(isA<AuthContactsException>()),
    );
    await expectLater(
      repo.signInWithEmailOtp(mail.challenge, '999999'),
      throwsA(isA<AuthContactsException>()),
    );
    expect(repo.currentUser, isNull);
  });
  test(
    'pending OTP cannot override an account/session changed in the meantime',
    () async {
      await repo.signOut();
      mail.pending = Completer<String>();
      final pending = repo.signInWithEmailOtp(mail.challenge, '012345');
      final assertion = expectLater(
        pending,
        throwsA(
          predicate(
            (e) => e is AuthContactsException && e.code == 'session-changed',
          ),
        ),
      );
      await repo.signOut();
      mail.pending!.complete('valid-token');
      await assertion;
      expect(repo.currentUser, isNull);
    },
  );
  test('reset request validates email and uses the link service', () async {
    await expectLater(
      repo.requestPasswordReset('invalid'),
      throwsA(isA<AuthContactsException>()),
    );
    await repo.requestPasswordReset(' ALICE@Test.edu ');
    expect(mail.requestedEmail, 'alice@test.edu');
  });
  test(
    'verification is authenticated and account refresh updates verification state',
    () async {
      await repo.requestEmailVerification();
      expect(mail.verificationRequests, 1);
      expect((await repo.refreshAccount()).emailVerified, isTrue);
      await repo.signOut();
      await expectLater(
        repo.requestEmailVerification(),
        throwsA(isA<AuthContactsException>()),
      );
    },
  );
  test(
    'change password requires current secret and a valid different new password',
    () async {
      await expectLater(
        repo.changePassword('wrong-password', 'New1-password'),
        throwsA(isA<AuthContactsException>()),
      );
      await expectLater(
        repo.changePassword('Initial1-password', '123'),
        throwsA(isA<AuthContactsException>()),
      );
      await expectLater(
        repo.changePassword('Initial1-password', 'Initial1-password'),
        throwsA(isA<AuthContactsException>()),
      );
      await repo.changePassword('Initial1-password', 'New1-password');
      expect(auth.password, 'New1-password');
      expect(repo.currentUser!.uid, 'A');
    },
  );
  test(
    'favorites and notes can be edited offline without changing Firebase contacts',
    () async {
      cache.rows['A'] = [const Contact(profile: bobProfile, updatedAt: 1)];
      store.setOnline(false);
      await tick();
      await repo.saveContactPreference(
        'B',
        favorite: true,
        note: '  Bạn cùng nhóm Mobile  ',
      );
      final value = (await repo.getContactPreferences())['B']!;
      expect(value.favorite, isTrue);
      expect(value.note, 'Bạn cùng nhóm Mobile');
      expect(store.links, isEmpty);
    },
  );
  test(
    'notes and favorites remain private to the owner when A changes to B',
    () async {
      cache.rows['A'] = [const Contact(profile: bobProfile, updatedAt: 1)];
      await repo.saveContactPreference(
        'B',
        favorite: true,
        note: 'Riêng của A',
      );
      await repo.signOut();
      auth.switchTo(bob);
      await tick();
      expect(await repo.getContactPreferences(), isEmpty);
    },
  );
  test(
    'preferences require a saved contact and validate note length',
    () async {
      await expectLater(
        repo.saveContactPreference('B', favorite: true),
        throwsA(isA<AuthContactsException>()),
      );
      cache.rows['A'] = [const Contact(profile: bobProfile, updatedAt: 1)];
      await expectLater(
        repo.saveContactPreference('B', note: 'x' * 301),
        throwsA(isA<AuthContactsException>()),
      );
      expect(cache.preferences, isEmpty);
    },
  );
  test(
    'removing a contact clears only its private metadata, never peer metadata',
    () async {
      store.links['A'] = {'B'};
      await repo.getContacts('A');
      await repo.saveContactPreference('B', note: 'A note');
      cache.preferences['B'] = {'A': const ContactPreference(note: 'B note')};
      await repo.removeContact('B');
      expect(await repo.getContactPreferences(), isEmpty);
      expect(cache.preferences['B']!['A']!.note, 'B note');
    },
  );
  test(
    'Vietnamese search handles precomposed and decomposed accents and Đ',
    () {
      expect(foldStudentText('  Đặng Thị Hồng Ánh  '), 'dang thi hong anh');
      expect(foldStudentText('Nguye\u0302\u0303n'), 'nguyen');
      expect(foldStudentText('CNTT K23'), 'cntt k23');
    },
  );
  test(
    'QR roundtrip preserves Firebase UID and rejects arbitrary URL/path injection',
    () {
      const uid = 'firebase_UID-123';
      expect(ProfileQrCodec.decode(ProfileQrCodec.encode(uid)), uid);
      for (final value in [
        'https://evil.test',
        'classroomchat://student/A?v=2',
        'classroomchat://student/A/B?v=1',
        'classroomchat://student/%2F?v=1',
        'classroomchat://student/A?v=1&redirect=evil',
        'classroomchat://student/A?v=2&v=1',
      ]) {
        expect(
          () => ProfileQrCodec.decode(value),
          throwsA(isA<AuthContactsException>()),
        );
      }
    },
  );
}

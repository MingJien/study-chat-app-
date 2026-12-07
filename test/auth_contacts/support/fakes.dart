import 'dart:async';

import 'package:study_chat_app/features/auth_contacts/domain/contracts.dart';
import 'package:study_chat_app/features/auth_contacts/domain/models.dart';

const alice = AuthIdentity(
  uid: 'A',
  email: 'alice@test.edu',
  displayName: 'An Nguyễn',
);
const bob = AuthIdentity(
  uid: 'B',
  email: 'bob@test.edu',
  displayName: 'Bình Trần',
);
const aliceProfile = StudentProfile(
  uid: 'A',
  email: 'alice@test.edu',
  displayName: 'An Nguyễn',
  className: 'CNTT K23',
  bio: 'Cùng học Flutter mỗi ngày.',
);
const bobProfile = StudentProfile(
  uid: 'B',
  email: 'bob@test.edu',
  displayName: 'Bình Trần',
  className: 'CNTT K23',
  avatarId: 'avatar_02',
);

class FakeIdentity implements IdentityGateway {
  FakeIdentity([this.current]);
  @override
  AuthIdentity? current;
  final events = StreamController<AuthIdentity?>.broadcast(sync: true);
  Object? failure;
  bool failName = false;
  final passwords = <String>[];
  void switchTo(AuthIdentity? user) {
    current = user;
    events.add(user);
  }

  @override
  Stream<AuthIdentity?> changes() async* {
    yield current;
    yield* events.stream;
  }

  @override
  Future<void> create(String email, String password) async {
    if (failure != null) throw failure!;
    passwords.add(password);
    switchTo(AuthIdentity(uid: 'generated-uid', email: email));
  }

  @override
  Future<void> signIn(String email, String password) async {
    if (failure != null) throw failure!;
    switchTo(email == bob.email ? bob : alice);
  }

  @override
  Future<void> updateDisplayName(String name) async {
    if (failName) {
      throw const AuthContactsException(
        'network-request-failed',
        'Mất kết nối',
      );
    }
    current = AuthIdentity(
      uid: current!.uid,
      email: current!.email,
      displayName: name,
    );
  }

  @override
  Future<void> signOut() async {
    switchTo(null);
  }
}

class FakeStore implements StudentStore {
  FakeStore() {
    publicProfiles['A'] = _public(aliceProfile)!;
    publicProfiles['B'] = _public(bobProfile)!;
  }
  final profiles = <String, StudentProfile>{'A': aliceProfile, 'B': bobProfile};
  final publicProfiles = <String, StudentProfile>{};
  final links = <String, Set<String>>{};
  final connected = StreamController<bool>.broadcast(sync: true);
  final changed = StreamController<void>.broadcast(sync: true);
  final profileEvents = StreamController<void>.broadcast(sync: true);
  bool online = true;
  bool failProfile = false;
  bool denyPrivatePeer = false;
  bool failContacts = false;
  Completer<List<StudentProfile>>? pendingSearch;
  Completer<StudentProfile?>? pendingProfile;
  void setOnline(bool value) {
    online = value;
    connected.add(value);
  }

  @override
  Stream<bool> connection() async* {
    yield online;
    yield* connected.stream;
  }

  @override
  Future<StudentProfile?> getProfile(String uid) async {
    if (denyPrivatePeer && uid != 'A') {
      throw const AuthContactsException('permission-denied', 'Hồ sơ riêng tư');
    }
    if (failProfile) {
      throw const AuthContactsException(
        'permission-denied',
        'Không có quyền ghi hồ sơ',
      );
    }
    return pendingProfile != null ? pendingProfile!.future : profiles[uid];
  }

  @override
  Stream<StudentProfile?> watchProfile(String uid) =>
      Stream.multi((controller) {
        if (failProfile) {
          controller.addError(
            const AuthContactsException('permission-denied', 'Không có quyền'),
          );
          controller.close();
          return;
        }
        controller.add(profiles[uid]);
        final sub = profileEvents.stream.listen(
          (_) => controller.add(profiles[uid]),
        );
        controller.onCancel = sub.cancel;
      });

  @override
  Future<StudentProfile?> getPublicProfile(String uid) async =>
      publicProfiles[uid];

  @override
  Stream<StudentProfile?> watchPublicProfile(String uid) =>
      Stream.multi((controller) {
        controller.add(publicProfiles[uid]);
        final sub = profileEvents.stream.listen(
          (_) => controller.add(publicProfiles[uid]),
        );
        controller.onCancel = sub.cancel;
      });

  StudentProfile? _public(StudentProfile? profile) => profile == null
      ? null
      : StudentProfile(
          uid: profile.uid,
          displayName: profile.displayName,
          email: '',
          avatarId: profile.avatarId,
          className: profile.className,
        );

  @override
  Future<void> ensurePublicProfile(String uid) async {
    if (failProfile) {
      throw const AuthContactsException('permission-denied', 'Không có quyền');
    }
    final profile = profiles[uid];
    if (profile != null) publicProfiles[uid] = _public(profile)!;
  }

  @override
  Future<StudentProfile> createProfileIfMissing(StudentProfile profile) async {
    if (failProfile) {
      throw const AuthContactsException('permission-denied', 'Không có quyền');
    }
    final saved = profiles.putIfAbsent(profile.uid, () => profile);
    await ensurePublicProfile(profile.uid);
    return saved;
  }

  @override
  Future<void> updateProfile(StudentProfile profile) async {
    if (failProfile) {
      throw const AuthContactsException('permission-denied', 'Không có quyền');
    }
    profiles[profile.uid] = profile;
    publicProfiles[profile.uid] = _public(profile)!;
    profileEvents.add(null);
  }

  @override
  Future<List<StudentProfile>> search(String keyword) async {
    if (pendingSearch != null) return pendingSearch!.future;
    return publicProfiles.values
        .where(
          (p) => p.displayName.toLowerCase().contains(keyword.toLowerCase()),
        )
        .toList();
  }

  @override
  Future<List<Contact>> contacts(String ownerUid) async {
    if (failContacts) {
      throw const AuthContactsException('permission-denied', 'Không có quyền');
    }
    return (links[ownerUid] ?? {})
        .where((uid) => publicProfiles.containsKey(uid))
        .map((uid) => Contact(profile: publicProfiles[uid]!, updatedAt: 1234))
        .toList();
  }

  @override
  Stream<List<Contact>> watchContacts(String ownerUid) =>
      Stream<void>.multi((controller) {
        controller.add(null);
        final sub = changed.stream.listen(controller.add);
        controller.onCancel = sub.cancel;
      }).asyncMap((_) => contacts(ownerUid));

  @override
  Future<void> addContact(String ownerUid, String contactUid) async {
    links.putIfAbsent(ownerUid, () => {}).add(contactUid);
    changed.add(null);
  }

  @override
  Future<void> removeContact(String ownerUid, String contactUid) async {
    links[ownerUid]?.remove(contactUid);
    changed.add(null);
  }
}

class MemoryCache implements ContactsCache {
  final rows = <String, List<Contact>>{};
  @override
  Future<List<Contact>> read(String ownerUid) async => rows[ownerUid] ?? [];
  @override
  Future<void> replace(String ownerUid, List<Contact> contacts) async {
    rows[ownerUid] = List.of(contacts);
  }

  @override
  Future<void> close() async {}
}

Future<void> tick() => Future<void>.delayed(Duration.zero);

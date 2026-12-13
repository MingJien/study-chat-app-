import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';

import 'profile_identity.dart';

import '../domain/contracts.dart';
import '../domain/models.dart';
import '../domain/enhancements.dart';

AuthContactsException firebaseError(Object error) {
  if (error is AuthContactsException) return error;
  final code = error is FirebaseException ? error.code : 'unknown';
  final message = switch (code) {
    'email-already-in-use' => 'Email này đã được đăng ký. Hãy đăng nhập.',
    'invalid-email' => 'Email không hợp lệ.',
    'weak-password' => 'Mật khẩu cần ít nhất 6 ký tự.',
    'invalid-credential' ||
    'invalid-login-credentials' ||
    'wrong-password' ||
    'user-not-found' => 'Email hoặc mật khẩu chưa đúng.',
    'user-disabled' => 'Tài khoản đã bị vô hiệu hóa.',
    'too-many-requests' => 'Bạn thao tác quá nhiều. Vui lòng thử lại sau.',
    'network-request-failed' || 'disconnected' || 'unavailable' =>
      'Không thể kết nối. Vui lòng kiểm tra Internet và thử lại.',
    'permission-denied' => 'Bạn không có quyền thực hiện thao tác này.',
    'operation-not-allowed' => 'Đăng nhập email chưa được bật trong Firebase.',
    'requires-recent-login' => 'Vui lòng đăng nhập lại để tiếp tục.',
    _ => 'Không thể hoàn tất thao tác. Vui lòng thử lại.',
  };
  return AuthContactsException(code, message);
}

Future<T> _guard<T>(Future<T> Function() operation) async {
  try {
    return await operation();
  } catch (error) {
    throw firebaseError(error);
  }
}

class FirebaseIdentityGateway
    implements IdentityGateway, AccountSecurityGateway {
  FirebaseIdentityGateway(this.auth);
  final FirebaseAuth auth;
  AuthIdentity? _identity(User? user) => user == null
      ? null
      : AuthIdentity(
          uid: user.uid,
          email: user.email ?? '',
          displayName: user.displayName,
          emailVerified: user.emailVerified,
        );
  @override
  AuthIdentity? get current => _identity(auth.currentUser);
  @override
  Stream<AuthIdentity?> changes() => auth.authStateChanges().map(_identity);
  @override
  Future<void> create(String email, String password) async =>
      throw const AuthContactsException(
        'registration-code-required',
        'Cần xác nhận mã email trước khi tạo tài khoản.',
      );
  @override
  Future<void> signIn(String email, String password) => _guard(() async {
    await auth.signInWithEmailAndPassword(email: email, password: password);
  });
  @override
  Future<void> updateDisplayName(String name) => _guard(() async {
    final user = auth.currentUser;
    if (user == null) {
      throw const AuthContactsException(
        'unauthenticated',
        'Vui lòng đăng nhập lại.',
      );
    }
    await user.updateDisplayName(name);
  });
  @override
  Future<void> signOut() => _guard(auth.signOut);
  @override
  Future<void> signInWithCustomToken(String token) => _guard(() async {
    await auth.signInWithCustomToken(token);
  });
  @override
  Future<void> reloadCurrentUser() => _guard(() async {
    await auth.currentUser?.reload();
    await auth.currentUser?.getIdToken(true);
  });
  @override
  Future<void> changePassword(
    String currentPassword,
    String newPassword,
  ) => _guard(() async {
    final user = auth.currentUser;
    if (user == null || user.email == null) {
      throw const AuthContactsException(
        'unauthenticated',
        'Vui lòng đăng nhập lại.',
      );
    }
    await user.reauthenticateWithCredential(
      EmailAuthProvider.credential(
        email: user.email!,
        password: currentPassword,
      ),
    );
    // Do not update a different account if the session changed during reauth.
    if (auth.currentUser?.uid != user.uid) {
      throw const AuthContactsException(
        'session-changed',
        'Phiên đăng nhập đã thay đổi.',
      );
    }
    await user.updatePassword(newPassword);
  });
}

/// Only these fields may ever leave the owner-only canonical profile.
/// Pass the raw snapshot to preserve absent optional legacy fields.
Map<String, Object> publicProfileProjection(Map<Object?, Object?> raw) => {
  'uid': raw['uid'] as String,
  'displayName': raw['displayName'] as String,
  if (raw['avatarId'] is String) 'avatarId': raw['avatarId'] as String,
  if (raw['className'] is String) 'className': raw['className'] as String,
  if (raw['publicId'] is String) 'publicId': raw['publicId'] as String,
};

/// Use child paths so legacy fields owned by TV2/TV3 survive TV1 edits.
Map<String, Object> tv1ProfileUpdatePaths(StudentProfile profile) => {
  for (final entry in profile.toMap().entries)
    'profiles/${profile.uid}/${entry.key}': entry.value,
  'publicProfiles/${profile.uid}': publicProfileProjection(profile.toMap()),
};

class FirebaseStudentStore implements StudentStore, AvatarPhotoStore {
  FirebaseStudentStore(this.database);
  final FirebaseDatabase database;
  final _connectionClients = <MultiStreamController<bool>>{};
  StreamSubscription<DatabaseEvent>? _connectionSource;
  bool _lastConnection = false;
  DatabaseReference _profile(String uid) => database.ref('profiles/$uid');
  DatabaseReference _publicProfile(String uid) =>
      database.ref('publicProfiles/$uid');

  StudentProfile? _decode(DataSnapshot snapshot) => snapshot.value is Map
      ? StudentProfile.fromMap(
          snapshot.key!,
          Map<Object?, Object?>.from(snapshot.value as Map),
        )
      : null;

  @override
  Stream<bool> connection() => Stream.multi((controller) {
    _connectionClients.add(controller);
    controller.add(_lastConnection);
    _connectionSource ??= database
        .ref('.info/connected')
        .onValue
        .listen(
          (event) {
            _lastConnection = event.snapshot.value == true;
            for (final client in List.of(_connectionClients)) {
              client.add(_lastConnection);
            }
          },
          onError: (Object error, StackTrace stack) {
            _lastConnection = false;
            for (final client in List.of(_connectionClients)) {
              client.add(false);
            }
          },
        );
    controller.onCancel = () async {
      _connectionClients.remove(controller);
      if (_connectionClients.isEmpty) {
        final source = _connectionSource;
        _connectionSource = null;
        _lastConnection = false;
        await source?.cancel();
      }
    };
  });
  @override
  Future<StudentProfile?> getProfile(String uid) =>
      _guard(() async => _decode(await _profile(uid).get()));
  @override
  Stream<StudentProfile?> watchProfile(String uid) =>
      _profile(uid).onValue.map((event) => _decode(event.snapshot));

  @override
  Future<StudentProfile?> getPublicProfile(String uid) =>
      _guard(() async => _decode(await _publicProfile(uid).get()));

  @override
  Stream<StudentProfile?> watchPublicProfile(String uid) =>
      _publicProfile(uid).onValue.map((event) => _decode(event.snapshot));

  @override
  Future<void> ensurePublicProfile(String uid) => _guard(() async {
    // A raced projection is rejected by the final-state Rules, never published
    // stale. Re-read once; a second failure remains visible to the caller.
    for (var attempt = 0; attempt < 2; attempt++) {
      final snapshot = await _profile(uid).get();
      if (snapshot.value is! Map) {
        throw const AuthContactsException(
          'profile-missing',
          'Chưa thể hoàn tất hồ sơ. Vui lòng thử lại.',
        );
      }
      final projection = publicProfileProjection(
        Map<Object?, Object?>.from(snapshot.value as Map),
      );
      try {
        await _publicProfile(uid).set(projection);
        return;
      } on FirebaseException catch (error) {
        if (error.code != 'permission-denied' || attempt == 1) rethrow;
      }
    }
  });

  @override
  Future<StudentProfile> createProfileIfMissing(StudentProfile profile) =>
      _guard(() async {
        final result = await _profile(profile.uid).runTransaction((value) {
          if (value != null) return Transaction.abort();
          return Transaction.success(profile.toMap());
        }, applyLocally: false);
        final saved =
            _decode(result.snapshot) ??
            (throw const AuthContactsException(
              'profile-missing',
              'Chưa thể hoàn tất hồ sơ. Vui lòng thử lại.',
            ));
        await ensurePublicProfile(profile.uid);
        return saved;
      });
  @override
  Future<void> updateProfile(StudentProfile profile) => _writeProfile(profile);

  @override
  Stream<String?> watchAvatarPhoto(String uid) =>
      database.ref('profilePhotos/$uid').onValue.map((event) {
        final photo = event.snapshot.value;
        return photo is String && ProfileValidation.isAvatarPhoto(photo)
            ? photo
            : null;
      }).distinct();

  @override
  Future<void> updateProfileWithPhoto(
    StudentProfile profile,
    AvatarPhotoChange change,
  ) => _writeProfile(profile, change);

  Future<void> _writeProfile(
    StudentProfile profile, [
    AvatarPhotoChange? photo,
  ]) => _guard(() async {
    final uid = profile.uid;
    final edits = profile.toMap();
    final requestedId = profile.publicId;
    for (var attempt = 0; ; attempt++) {
      final value = (await _profile(uid).get()).value;
      final previous = value is Map ? Map<Object?, Object?>.of(value) : {};
      final proposed = {...previous, ...edits};
      final updates = <String, Object?>{
        ...tv1ProfileUpdatePaths(profile),
        'publicProfiles/$uid': publicProfileProjection(proposed),
        ...profileIdentityUpdates(uid, previous, proposed),
        if (photo != null) 'profilePhotos/$uid': photo.pngBase64,
      };
      try {
        await database.ref().update(updates);
        return;
      } on FirebaseException catch (error) {
        if (error.code.replaceAll('_', '-') != 'permission-denied') rethrow;
        if (requestedId != null) {
          final claim =
              (await database.ref('profileIds/$requestedId').get()).value;
          if (claim != null && claim != uid) {
            throw const AuthContactsException(
              'id-taken',
              'ID này đã được sử dụng.',
            );
          }
        }
        final limit = profileChangeLimitMessage(
          previous,
          profile.displayName,
          requestedId,
        );
        if (limit != null) {
          throw AuthContactsException('profile-change-limit', limit);
        }
        if (attempt > 0) rethrow;
      }
    }
  });

  @override
  Future<List<StudentProfile>> search(String keyword) => _guard(() async {
    final variants = <String>{
      keyword,
      keyword.toLowerCase(),
      keyword
          .split(' ')
          .map(
            (word) => word.isEmpty
                ? word
                : '${word[0].toUpperCase()}${word.substring(1).toLowerCase()}',
          )
          .join(' '),
    };
    final exact = keyword.trim().replaceFirst(RegExp(r'^@'), '');
    final id = normalizeProfileId(exact);
    final directUid = exact.startsWith('id_') ? exact.substring(3) : exact;
    final queries = <Future<DataSnapshot>>[
      for (final value in variants)
        database
            .ref('publicProfiles')
            .orderByChild('displayName')
            .startAt(value)
            .endAt('$value\uf8ff')
            .limitToFirst(30)
            .get(),
      if (ProfileValidation.publicId(id) == null)
        database
            .ref('publicProfiles')
            .orderByChild('publicId')
            .equalTo(id)
            .get(),
    ];
    final results = <String, StudentProfile>{};
    if (RegExp(r'^[A-Za-z0-9_-]{1,128}$').hasMatch(directUid)) {
      final profile = await getPublicProfile(directUid);
      if (profile != null &&
          (!exact.startsWith('id_') || profile.handle == exact)) {
        results[profile.uid] = profile;
      }
    }
    for (final snapshot in await Future.wait(queries)) {
      for (final child in snapshot.children) {
        final profile = _decode(child);
        if (profile != null) results[profile.uid] = profile;
      }
    }
    return results.values.toList()
      ..sort((a, b) => a.displayName.compareTo(b.displayName));
  });

  Future<List<Contact>> _decodeContacts(DataSnapshot snapshot) async {
    final records = await Future.wait(
      snapshot.children.map((child) async {
        final profile = await getPublicProfile(child.key!);
        final value = child.value;
        final updated = value is Map ? value['updatedAt'] : null;
        return profile == null
            ? null
            : Contact(
                profile: profile,
                updatedAt: updated is num ? updated.toInt() : 0,
              );
      }),
    );
    return records.whereType<Contact>().toList()
      ..sort((a, b) => a.profile.displayName.compareTo(b.profile.displayName));
  }

  @override
  Future<List<Contact>> contacts(String ownerUid) => _guard(
    () async =>
        _decodeContacts(await database.ref('userContacts/$ownerUid').get()),
  );
  @override
  Stream<List<Contact>> watchContacts(String ownerUid) {
    late StreamController<List<Contact>> controller;
    StreamSubscription<DatabaseEvent>? links;
    StreamSubscription<bool>? connected;
    final profiles = <String, StudentProfile?>{};
    final subscriptions = <String, StreamSubscription<StudentProfile?>>{};
    Map<String, int>? timestamps;
    Timer? emission;
    bool canceled = false;

    void report(Object error, StackTrace stack) {
      if (!canceled && !controller.isClosed) {
        controller.addError(firebaseError(error), stack);
      }
    }

    void publish() {
      if (canceled || !_lastConnection || emission != null) return;
      // Firebase delivers the initial profile events separately. Publish one
      // complete snapshot instead of re-reading all profiles for every event.
      emission = Timer(const Duration(milliseconds: 16), () {
        emission = null;
        final saved = timestamps;
        if (canceled ||
            !_lastConnection ||
            saved == null ||
            !saved.keys.every(profiles.containsKey)) {
          return;
        }
        controller.add(
          [
            for (final entry in saved.entries)
              if (profiles[entry.key] case final profile?)
                Contact(profile: profile, updatedAt: entry.value),
          ]..sort(
            (a, b) => a.profile.displayName.compareTo(b.profile.displayName),
          ),
        );
      });
    }

    void updateLinks(DatabaseEvent event) {
      if (canceled) return;
      final next = <String, int>{};
      for (final child in event.snapshot.children) {
        final value = child.child('updatedAt').value;
        next[child.key!] = value is num ? value.toInt() : 0;
      }
      timestamps = next;
      for (final uid in subscriptions.keys.toList()) {
        if (next.containsKey(uid)) continue;
        profiles.remove(uid);
        unawaited(subscriptions.remove(uid)!.cancel());
      }
      for (final uid in next.keys) {
        if (subscriptions.containsKey(uid)) continue;
        subscriptions[uid] = watchPublicProfile(uid).listen((profile) {
          if (canceled || timestamps?.containsKey(uid) != true) return;
          profiles[uid] = profile;
          publish();
        }, onError: report);
      }
      publish();
    }

    controller = StreamController<List<Contact>>(
      onListen: () {
        links = database
            .ref('userContacts/$ownerUid')
            .onValue
            .listen(updateLinks, onError: report);
        connected = connection().listen((online) {
          if (online) publish();
        }, onError: report);
      },
      onCancel: () async {
        canceled = true;
        emission?.cancel();
        await connected?.cancel();
        await links?.cancel();
        await Future.wait(
          subscriptions.values.map((subscription) => subscription.cancel()),
        );
      },
    );
    return controller.stream;
  }

  @override
  Future<void> addContact(String ownerUid, String contactUid) =>
      _guard(() async {
        await database
            .ref('userContacts/$ownerUid/$contactUid')
            .runTransaction(
              (value) => value != null
                  ? Transaction.abort()
                  : Transaction.success({'updatedAt': ServerValue.timestamp}),
              applyLocally: false,
            );
      });
  @override
  Future<void> removeContact(String ownerUid, String contactUid) =>
      _guard(() => database.ref('userContacts/$ownerUid/$contactUid').remove());
}

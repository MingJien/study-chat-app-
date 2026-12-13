import 'dart:async';

import '../domain/contracts.dart';
import '../domain/models.dart';
import '../domain/enhancements.dart';

class AuthContactsRepository
    implements
        AuthContactsApi,
        AuthContactsEnhancements,
        StudentAvatarPhotos,
        VerifiedRegistrationApi {
  AuthContactsRepository(
    this._auth,
    this._store,
    this._cache, {
    AccountEmailGateway? emailGateway,
    DateTime Function()? now,
  }) : _emailGateway = emailGateway, // ignore: prefer_initializing_formals
       _now = now ?? DateTime.now {
    // Keep the public emailGateway parameter while storing it privately.
    _authSubscription = _auth.changes().listen((user) {
      if (_uid != user?.uid) {
        _uid = user?.uid;
        _epoch++;
      }
    });
    _connectionSubscription = _store.connection().listen(
      (value) {
        _online = value;
        _connection.add(value);
      },
      onError: (Object error) {
        _online = false;
        _connection.add(false);
      },
    );
    _uid = _auth.current?.uid;
  }
  final IdentityGateway _auth;
  final StudentStore _store;
  final ContactsCache _cache;
  final AccountEmailGateway? _emailGateway;
  final DateTime Function() _now;
  final _passwordAttempts = <String, PasswordAttempts>{};
  static const _passwordLockTime = Duration(minutes: 5);
  static const _credentialErrors = {
    'wrong-password',
    'invalid-credential',
    'invalid-login-credentials',
    'user-not-found',
  };
  final _preferenceChanges = StreamController<String>.broadcast();
  @override
  bool get supportsAccountSecurity => _auth is AccountSecurityGateway;
  @override
  bool get supportsContactPreferences => _cache is ContactPreferenceStore;
  @override
  bool get supportsAvatarPhotos => _store is AvatarPhotoStore;

  @override
  Stream<String?> watchAvatarPhoto(String uid) {
    final store = _store;
    if (store is! AvatarPhotoStore || !ProfileQrCodec.validUid(uid)) {
      return Stream.value(null);
    }
    return _sessionStream(
      () => (store as AvatarPhotoStore).watchAvatarPhoto(uid),
    );
  }

  AccountEmailGateway get _mail =>
      _emailGateway ??
      (throw const AuthContactsException(
        'email-not-configured',
        'Dịch vụ email chưa được cấu hình. Xem hướng dẫn chạy backend TV1.',
      ));
  RegistrationEmailGateway get _registrationMail {
    final gateway = _emailGateway;
    if (gateway is RegistrationEmailGateway) {
      return gateway as RegistrationEmailGateway;
    }
    throw const AuthContactsException(
      'registration-email-not-configured',
      'Dịch vụ gửi mã đăng ký chưa được cấu hình.',
    );
  }

  AccountSecurityGateway get _security => _auth is AccountSecurityGateway
      ? _auth as AccountSecurityGateway
      : (throw const AuthContactsException(
          'unavailable',
          'Chức năng tài khoản chưa sẵn sàng.',
        ));
  late final StreamSubscription<AuthIdentity?> _authSubscription;
  late final StreamSubscription<bool> _connectionSubscription;
  final _connection = StreamController<bool>.broadcast();
  final _activeStreams = <Future<void> Function()>[];
  String? _uid;
  int _epoch = 0;
  bool _online = false;
  bool _disposed = false;
  bool _authBusy = false;
  Completer<void>? _authIdle;
  final _contactWrites = <String>{};
  final _pendingNames = <String, String>{};

  @override
  AuthIdentity? get currentUser => _auth.current;
  @override
  bool get isOnline => _online;
  @override
  Stream<AuthIdentity?> watchAuthState() => _auth.changes();
  @override
  Stream<bool> watchConnection() => Stream.multi((controller) {
    final subscription = _connection.stream.listen(
      controller.add,
      onError: controller.addError,
      onDone: controller.close,
    );
    controller.onCancel = subscription.cancel;
    controller.add(_online);
  });

  AuthIdentity _owner([String? uid]) {
    final user = currentUser;
    if (_disposed || user == null) {
      throw const AuthContactsException(
        'unauthenticated',
        'Vui lòng đăng nhập lại.',
      );
    }
    if (uid != null && user.uid != uid) {
      throw const AuthContactsException(
        'permission-denied',
        'Không thể truy cập danh bạ tài khoản khác.',
      );
    }
    return user;
  }

  void _checkSession(String uid, int epoch) {
    if (_disposed || currentUser?.uid != uid || epoch != _epoch) {
      throw const AuthContactsException(
        'session-changed',
        'Phiên đăng nhập đã thay đổi.',
      );
    }
  }

  void _requireOnline() {
    if (!_online) {
      throw const AuthContactsException(
        'offline',
        'Bạn đang ngoại tuyến. Hãy kết nối mạng để thực hiện thao tác này.',
      );
    }
  }

  @override
  Future<void> register(String name, String email, String password) async {
    final error =
        ProfileValidation.name(name) ??
        ProfileValidation.email(email) ??
        ProfileValidation.password(password);
    if (error != null) throw AuthContactsException('invalid-input', error);
    if (_authBusy) return;
    _authBusy = true;
    _authIdle = Completer<void>();
    try {
      await _auth.create(email.trim().toLowerCase(), password);
      final uid = _owner().uid;
      _pendingNames[uid] = name.trim();
      await _auth.updateDisplayName(name.trim());
      await _ensureOwnProfile();
    } finally {
      _authBusy = false;
      _authIdle?.complete();
    }
  }

  @override
  Future<void> signIn(String email, String password) async {
    final normalizedEmail = _email(email);
    final error = ProfileValidation.password(password);
    if (error != null) throw AuthContactsException('invalid-input', error);
    if (_authBusy) return;
    _authBusy = true;
    _authIdle = Completer<void>();
    try {
      var attempts = await _readPasswordAttempts(normalizedEmail);
      final lockedUntil = attempts?.lockedUntil;
      if (lockedUntil != null) {
        if (_now().isBefore(lockedUntil)) throw _passwordLocked(lockedUntil);
        await _writePasswordAttempts(normalizedEmail, null);
        attempts = null;
      }
      try {
        await _auth.signIn(normalizedEmail, password);
      } on AuthContactsException catch (error) {
        if (_credentialErrors.contains(error.code)) {
          final failures = (attempts?.failures ?? 0) + 1;
          final lock = failures > 3 ? _now().add(_passwordLockTime) : null;
          await _writePasswordAttempts(normalizedEmail, (
            failures: failures,
            lockedUntil: lock,
          ));
          if (lock != null) throw _passwordLocked(lock);
        }
        rethrow;
      }
      if (attempts != null) await _writePasswordAttempts(normalizedEmail, null);
      // Offline sessions are preserved. AuthGate offers profile repair on reconnect.
      await _ensureOwnProfile();
    } finally {
      _authBusy = false;
      _authIdle?.complete();
    }
  }

  Future<PasswordAttempts?> _readPasswordAttempts(String email) async {
    final cache = _cache;
    if (cache is PasswordAttemptStore) {
      return (cache as PasswordAttemptStore).readPasswordAttempts(email);
    }
    return _passwordAttempts[email];
  }

  Future<void> _writePasswordAttempts(
    String email,
    PasswordAttempts? state,
  ) async {
    final cache = _cache;
    if (cache is PasswordAttemptStore) {
      await (cache as PasswordAttemptStore).writePasswordAttempts(email, state);
    } else if (state == null) {
      _passwordAttempts.remove(email);
    } else {
      _passwordAttempts[email] = state;
    }
  }

  AuthContactsException _passwordLocked(DateTime until) {
    final seconds = (until.difference(_now()).inMilliseconds / 1000).ceil();
    final wait = seconds >= 60
        ? '${(seconds / 60).ceil()} phút'
        : '${seconds.clamp(1, 59)} giây';
    return AuthContactsException(
      'password-login-locked',
      'Vui lòng thử lại sau $wait.',
    );
  }

  @override
  Future<void> signOut() async {
    _epoch++;
    // Cancel TV1 user listeners before auth switches. TV2/3 use watchAuthState().
    for (final stop in List.of(_activeStreams)) {
      await stop();
    }
    await _auth.signOut();
  }

  String _email(String value) {
    final error = ProfileValidation.email(value);
    if (error != null) throw AuthContactsException('invalid-input', error);
    return value.trim().toLowerCase();
  }

  @override
  Future<EmailOtpChallenge> requestEmailOtp(String email) async =>
      _mail.requestOtp(_email(email));

  @override
  Future<EmailOtpChallenge> requestRegistrationCode(String email) async =>
      _registrationMail.requestRegistrationCode(_email(email));

  @override
  Future<void> completeRegistration(
    EmailOtpChallenge challenge,
    String code,
    String name,
    String password,
  ) async {
    final error =
        ProfileValidation.name(name) ?? ProfileValidation.password(password);
    if (error != null) throw AuthContactsException('invalid-input', error);
    await _signInWithVerifiedToken(
      code,
      () => _registrationMail.confirmRegistration(
        challenge,
        code.trim(),
        name.trim(),
        password,
      ),
    );
  }

  @override
  Future<void> signInWithEmailOtp(EmailOtpChallenge challenge, String code) =>
      _signInWithVerifiedToken(
        code,
        () => _mail.verifyOtp(challenge, code.trim()),
      );

  Future<void> _signInWithVerifiedToken(
    String code,
    Future<String> Function() requestToken,
  ) async {
    if (!RegExp(r'^\d{6}$').hasMatch(code.trim())) {
      throw const AuthContactsException(
        'invalid-otp',
        'Vui lòng nhập đủ 6 chữ số.',
      );
    }
    if (_authBusy) {
      throw const AuthContactsException('busy', 'Đang xử lý tài khoản.');
    }
    final security = _security;
    _authBusy = true;
    _authIdle = Completer<void>();
    final startingUid = currentUser?.uid;
    final startingEpoch = _epoch;
    try {
      final token = await requestToken();
      if (_disposed ||
          _epoch != startingEpoch ||
          currentUser?.uid != startingUid) {
        throw const AuthContactsException(
          'session-changed',
          'Phiên đăng nhập đã thay đổi.',
        );
      }
      await security.signInWithCustomToken(token);
      await _ensureOwnProfile();
    } finally {
      _authBusy = false;
      _authIdle?.complete();
    }
  }

  @override
  Future<void> requestPasswordReset(String email) async =>
      _mail.requestPasswordReset(_email(email));

  @override
  Future<void> requestEmailVerification() async {
    final owner = _owner().uid;
    final epoch = _epoch;
    await _mail.requestVerification();
    _checkSession(owner, epoch);
  }

  @override
  Future<AuthIdentity> refreshAccount() async {
    final owner = _owner().uid;
    final epoch = _epoch;
    await _security.reloadCurrentUser();
    _checkSession(owner, epoch);
    return _owner();
  }

  @override
  Future<void> changePassword(
    String currentPassword,
    String newPassword,
  ) async {
    final owner = _owner().uid;
    final epoch = _epoch;
    final error = ProfileValidation.password(newPassword);
    if (currentPassword.isEmpty || error != null) {
      throw AuthContactsException(
        'invalid-input',
        error ?? 'Nhập mật khẩu hiện tại.',
      );
    }
    if (currentPassword == newPassword) {
      throw const AuthContactsException(
        'invalid-input',
        'Mật khẩu mới cần khác mật khẩu hiện tại.',
      );
    }
    await _security.changePassword(currentPassword, newPassword);
    _checkSession(owner, epoch);
  }

  @override
  Future<Map<String, ContactPreference>> getContactPreferences() async {
    final owner = _owner().uid;
    final epoch = _epoch;
    if (!supportsContactPreferences) return {};
    final result = await (_cache as ContactPreferenceStore).readPreferences(
      owner,
    );
    _checkSession(owner, epoch);
    return result;
  }

  @override
  Stream<Map<String, ContactPreference>> watchContactPreferences() {
    final owner = _owner().uid;
    if (!supportsContactPreferences) return Stream.value({});
    return _sessionStream(
      () => Stream<void>.multi((controller) {
        final sub = _preferenceChanges.stream
            .where((uid) => uid == owner)
            .listen((_) => controller.add(null));
        controller.onCancel = sub.cancel;
        controller.add(null);
      }).asyncMap((_) => getContactPreferences()),
    );
  }

  @override
  Future<void> saveContactPreference(
    String contactUid, {
    bool? favorite,
    String? note,
  }) async {
    final owner = _owner().uid;
    final epoch = _epoch;
    if (!supportsContactPreferences) {
      throw const AuthContactsException(
        'unavailable',
        'Bộ lưu danh bạ chưa hỗ trợ ghi chú.',
      );
    }
    if ((note?.trim().runes.length ?? 0) > 300) {
      throw const AuthContactsException(
        'invalid-note',
        'Ghi chú tối đa 300 ký tự.',
      );
    }
    final contacts = await _cache.read(owner);
    _checkSession(owner, epoch);
    if (!contacts.any((contact) => contact.profile.uid == contactUid)) {
      throw const AuthContactsException(
        'not-contact',
        'Hãy thêm bạn học vào danh bạ trước.',
      );
    }
    await (_cache as ContactPreferenceStore).savePreference(
      owner,
      contactUid,
      favorite: favorite,
      note: note?.trim(),
    );
    _checkSession(owner, epoch);
    _preferenceChanges.add(owner);
  }

  @override
  Future<StudentProfile> ensureOwnProfile() async {
    if (_authBusy) await _authIdle!.future;
    return _ensureOwnProfile();
  }

  Future<StudentProfile> _ensureOwnProfile() async {
    final user = _owner();
    final epoch = _epoch;
    var profile = await _store.getProfile(user.uid);
    _checkSession(user.uid, epoch);
    if (profile == null) {
      final pending = _pendingNames[user.uid]?.trim();
      final authName = user.displayName?.trim();
      final suggested = (pending != null && pending.isNotEmpty)
          ? pending
          : (authName != null && authName.isNotEmpty)
          ? authName
          : 'Người dùng';
      profile = await _store.createProfileIfMissing(
        StudentProfile(
          uid: user.uid,
          displayName: suggested.runes.take(50).map(String.fromCharCode).join(),
          email: user.email,
        ),
      );
      _checkSession(user.uid, epoch);
    } else {
      await _store.ensurePublicProfile(user.uid);
      _checkSession(user.uid, epoch);
    }
    // Database profile is canonical after a partial display-name update.
    if (currentUser?.displayName != profile.displayName) {
      await _auth.updateDisplayName(profile.displayName);
      _checkSession(user.uid, epoch);
    }
    _pendingNames.remove(user.uid);
    return profile;
  }

  @override
  Future<StudentProfile?> getUserProfile(String uid) async {
    final owner = _owner().uid;
    final epoch = _epoch;
    final result = uid == owner
        ? await _store.getProfile(uid)
        : await _store.getPublicProfile(uid);
    _checkSession(owner, epoch);
    return result;
  }

  /// Every UI data stream is canceled and closed on account change.
  Stream<T> _sessionStream<T>(Stream<T> Function() source) {
    final owner = _owner().uid;
    final epoch = _epoch;
    late StreamController<T> controller;
    StreamSubscription<T>? data;
    StreamSubscription<AuthIdentity?>? auth;
    bool stopping = false;
    Future<void> stop() async {
      if (stopping) return;
      stopping = true;
      _activeStreams.remove(stop);
      if (!controller.isClosed) unawaited(controller.close());
      await data?.cancel();
      await auth?.cancel();
    }

    controller = StreamController<T>(
      onListen: () {
        _activeStreams.add(stop);
        auth = _auth.changes().listen((user) {
          if (user?.uid != owner) unawaited(stop());
        });
        data = source().listen(
          (value) {
            if (!stopping &&
                !controller.isClosed &&
                !_disposed &&
                currentUser?.uid == owner &&
                _epoch == epoch) {
              controller.add(value);
            }
          },
          onError: (Object error, StackTrace stack) {
            if (!controller.isClosed &&
                currentUser?.uid == owner &&
                _epoch == epoch) {
              controller.addError(error, stack);
            }
          },
          onDone: () {
            unawaited(stop());
          },
        );
      },
      onCancel: stop,
    );
    return controller.stream;
  }

  @override
  Stream<StudentProfile?> watchUserProfile(String uid) => _sessionStream(() {
    final user = _owner();
    final remoteSource = uid == user.uid
        ? _store.watchProfile(uid)
        : _store.watchPublicProfile(uid);
    if (_online) return remoteSource;
    late StreamSubscription<StudentProfile?> remote;
    var receivedRemote = false;
    return Stream<StudentProfile?>.multi((controller) {
      remote = remoteSource.listen(
        (value) {
          receivedRemote = true;
          if (!controller.isClosed) controller.add(value);
        },
        onError: (Object error, StackTrace stack) {
          if (!controller.isClosed) controller.addError(error, stack);
        },
        onDone: () {
          if (!controller.isClosed) unawaited(controller.close());
        },
      );
      unawaited(() async {
        try {
          StudentProfile? fallback;
          if (uid == user.uid) {
            final name = user.displayName?.trim();
            fallback = StudentProfile(
              uid: user.uid,
              email: user.email,
              displayName: (name != null && name.isNotEmpty)
                  ? name
                  : 'Người dùng',
            );
          } else {
            final cached = await _cache.read(user.uid);
            for (final contact in cached) {
              if (contact.profile.uid == uid) {
                fallback = contact.profile;
                break;
              }
            }
          }
          if (!receivedRemote && !controller.isClosed && fallback != null) {
            controller.add(fallback);
          }
        } catch (_) {
          // Ignore cache fallback errors; remote stream stays active.
        }
      }());
      controller.onCancel = () => remote.cancel();
    });
  });

  @override
  Future<void> updateOwnProfile(ProfileDraft draft) async {
    _requireOnline();
    final user = _owner();
    final epoch = _epoch;
    final existing = await _store.getProfile(user.uid);
    _checkSession(user.uid, epoch);
    ProfileValidation.validateDraft(
      draft,
      preservedAvatarId: existing?.avatarId,
    );
    final profile = StudentProfile(
      uid: user.uid,
      email: user.email,
      displayName: draft.displayName.trim(),
      avatarId: draft.avatarId,
      className: draft.className.trim(),
      bio: draft.bio.trim(),
      publicId: draft.publicId == null
          ? null
          : normalizeProfileId(draft.publicId!),
    );
    final photoChange = draft.photoChange;
    if (photoChange == null) {
      await _store.updateProfile(profile);
    } else {
      final store = _store;
      if (store is! AvatarPhotoStore) {
        throw const AuthContactsException(
          'avatar-unavailable',
          'Chưa thể lưu ảnh từ thiết bị.',
        );
      }
      await (store as AvatarPhotoStore).updateProfileWithPhoto(
        profile,
        photoChange,
      );
    }
    _checkSession(user.uid, epoch);
    if (user.displayName == profile.displayName) return;
    try {
      await _auth.updateDisplayName(draft.displayName.trim());
    } catch (_) {
      throw const AuthContactsException(
        'profile-sync-pending',
        'Hồ sơ đã lưu. Tên tài khoản sẽ được đồng bộ khi bạn thử lại hoặc đăng nhập lại.',
      );
    }
    _checkSession(user.uid, epoch);
  }

  @override
  Future<List<StudentProfile>> searchStudents(String keyword) async {
    final owner = _owner().uid;
    final epoch = _epoch;
    _requireOnline();
    if (keyword.trim().length < 2) return [];
    final results = await _store.search(keyword.trim());
    _checkSession(owner, epoch);
    return results.where((profile) => profile.uid != owner).toList();
  }

  @override
  Future<ContactsSnapshot> getContacts(String uid) async {
    _owner(uid);
    final epoch = _epoch;
    if (!_online) {
      final local = await _cache.read(uid);
      _checkSession(uid, epoch);
      return ContactsSnapshot(local, isCached: true);
    }
    final remote = await _store.contacts(uid);
    _checkSession(uid, epoch);
    await _cache.replace(uid, remote);
    _checkSession(uid, epoch);
    return ContactsSnapshot(remote, isCached: false);
  }

  @override
  Stream<ContactsSnapshot> watchContacts(String uid) {
    _owner(uid);
    final epoch = _epoch;
    return _sessionStream(() {
      late StreamController<ContactsSnapshot> output;
      StreamSubscription<ContactsSnapshot?>? remote;
      bool canceled = false;
      output = StreamController<ContactsSnapshot>(
        onListen: () async {
          try {
            final local = await _cache.read(uid);
            if (canceled) return;
            _checkSession(uid, epoch);
            output.add(ContactsSnapshot(local, isCached: true));
            remote = _store
                .watchContacts(uid)
                .asyncMap<ContactsSnapshot?>((contacts) async {
                  _checkSession(uid, epoch);
                  if (!_online) return null;
                  await _cache.replace(uid, contacts);
                  _checkSession(uid, epoch);
                  return ContactsSnapshot(contacts, isCached: false);
                })
                .listen(
                  (value) {
                    if (!canceled && value != null) output.add(value);
                  },
                  onError: (Object error, StackTrace stack) {
                    if (!canceled) output.addError(error, stack);
                  },
                  onDone: () {
                    if (!canceled) unawaited(output.close());
                  },
                );
          } catch (error, stack) {
            if (!canceled) output.addError(error, stack);
          }
        },
        onCancel: () async {
          canceled = true;
          await remote?.cancel();
        },
      );
      return output.stream;
    });
  }

  @override
  Future<void> addContact(String contactUid) => _writeContact(contactUid, true);
  @override
  Future<void> removeContact(String contactUid) =>
      _writeContact(contactUid, false);

  Future<void> _writeContact(String uid, bool add) async {
    final owner = _owner().uid;
    final epoch = _epoch;
    _requireOnline();
    if (owner == uid) {
      throw const AuthContactsException(
        'self-contact',
        'Không thể thêm chính mình vào danh bạ.',
      );
    }
    final key = '$owner/$uid';
    if (!_contactWrites.add(key)) return;
    try {
      if (add) {
        if (await _store.getPublicProfile(uid) == null) {
          throw const AuthContactsException(
            'not-found',
            'Không tìm thấy hồ sơ cá nhân.',
          );
        }
        _checkSession(owner, epoch);
        _requireOnline();
        await _store.addContact(owner, uid);
      } else {
        await _store.removeContact(owner, uid);
        _checkSession(owner, epoch);
        if (supportsContactPreferences) {
          await (_cache as ContactPreferenceStore).deletePreference(owner, uid);
          _preferenceChanges.add(owner);
        }
      }
      _checkSession(owner, epoch);
      await getContacts(owner);
    } finally {
      _contactWrites.remove(key);
    }
  }

  @override
  Future<void> dispose() async {
    _disposed = true;
    _epoch++;
    for (final stop in List.of(_activeStreams)) {
      await stop();
    }
    await _authSubscription.cancel();
    await _connectionSubscription.cancel();
    await _connection.close();
    await _preferenceChanges.close();
    _emailGateway?.close();
    await _cache.close();
  }
}

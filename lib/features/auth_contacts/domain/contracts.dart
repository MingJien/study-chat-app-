import 'models.dart';

/// TV1 public contract. All IDs are Firebase UID strings.
abstract interface class AuthContactsApi {
  AuthIdentity? get currentUser;
  bool get isOnline;
  Stream<AuthIdentity?> watchAuthState();
  Stream<bool> watchConnection();
  Future<void> register(String name, String email, String password);
  Future<void> signIn(String email, String password);
  Future<void> signOut();
  Future<StudentProfile> ensureOwnProfile();
  Future<StudentProfile?> getUserProfile(String uid);
  Stream<StudentProfile?> watchUserProfile(String uid);
  Future<void> updateOwnProfile(ProfileDraft draft);
  Future<List<StudentProfile>> searchStudents(String keyword);
  Future<ContactsSnapshot> getContacts(String uid);
  Stream<ContactsSnapshot> watchContacts(String uid);
  Future<void> addContact(String contactUid);
  Future<void> removeContact(String contactUid);
  Future<void> dispose();
}

abstract interface class IdentityGateway {
  AuthIdentity? get current;
  Stream<AuthIdentity?> changes();
  Future<void> create(String email, String password);
  Future<void> signIn(String email, String password);
  Future<void> updateDisplayName(String name);
  Future<void> signOut();
}

abstract interface class StudentStore {
  Stream<bool> connection();
  Future<StudentProfile?> getProfile(String uid);
  Stream<StudentProfile?> watchProfile(String uid);

  /// Only the owner may read the canonical profile. Others use the allowlisted projection.
  Future<StudentProfile?> getPublicProfile(String uid);
  Stream<StudentProfile?> watchPublicProfile(String uid);

  /// Publish/repair the signed-in user's projection from their canonical record.
  Future<void> ensurePublicProfile(String uid);

  /// Atomic create-if-missing, never overwrites an existing profile.
  Future<StudentProfile> createProfileIfMissing(StudentProfile profile);
  Future<void> updateProfile(StudentProfile profile);
  Future<List<StudentProfile>> search(String keyword);
  Future<List<Contact>> contacts(String ownerUid);
  Stream<List<Contact>> watchContacts(String ownerUid);
  Future<void> addContact(String ownerUid, String contactUid);
  Future<void> removeContact(String ownerUid, String contactUid);
}

abstract interface class ContactsCache {
  Future<List<Contact>> read(String ownerUid);
  Future<void> replace(String ownerUid, List<Contact> contacts);
  Future<void> close();
}

typedef PasswordAttempts = ({int failures, DateTime? lockedUntil});

abstract interface class PasswordAttemptStore {
  Future<PasswordAttempts?> readPasswordAttempts(String email);
  Future<void> writePasswordAttempts(String email, PasswordAttempts? state);
}

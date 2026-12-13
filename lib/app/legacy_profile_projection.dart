import '../features/auth_contacts/data/profile_identity.dart';

/// An atomic root PATCH for the legacy profile editors. Canonical profile
/// updates target only intended child fields, preserving unrelated private data;
/// the public node contains only allowlisted fields from the proposed final raw
/// canonical profile (never model defaults or private email/bio/description).
Map<String, Object?> legacyProfileUpdatePaths(
  String uid,
  Map<String, Object?> canonicalRaw,
  Map<String, Object?> intendedEdits,
) {
  if (uid.isEmpty ||
      uid.contains('/') ||
      canonicalRaw['uid'] != null && canonicalRaw['uid'] != uid) {
    throw ArgumentError('Invalid profile identity.');
  }
  const shared = {'uid', 'displayName', 'avatarId', 'className', 'publicId'};
  const editable = {
    'uid',
    'displayName',
    'avatarId',
    'className',
    'email',
    'bio',
    'description',
    'publicId',
  };
  if (intendedEdits.keys.any((key) => !editable.contains(key))) {
    throw ArgumentError('Unsupported profile field.');
  }
  if (intendedEdits['uid'] != null && intendedEdits['uid'] != uid) {
    throw ArgumentError('Profile identity cannot change.');
  }
  final proposed = <String, Object?>{
    ...canonicalRaw,
    ...intendedEdits,
    'uid': uid,
  };
  final name = proposed['displayName'];
  if (name is! String || name.trim().isEmpty || name.length > 50) {
    throw ArgumentError('A display name is required.');
  }
  final projection = <String, Object?>{
    for (final key in shared)
      if (proposed[key] != null) key: proposed[key],
  };
  return {
    for (final entry in intendedEdits.entries)
      'profiles/$uid/${entry.key}': entry.value,
    'publicProfiles/$uid': projection,
    ...profileIdentityUpdates(uid, canonicalRaw, proposed),
  };
}

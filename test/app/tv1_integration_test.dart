import 'package:flutter_test/flutter_test.dart';
import 'package:study_chat_app/app/app_router.dart';
import 'package:study_chat_app/features/auth_contacts/auth_contacts.dart';

void main() {
  test('legacy profile fields remain readable by TV1', () {
    final profile = StudentProfile.fromMap('alice', {
      'uid': 'alice',
      'displayName': 'Alice',
      'avatarId': 'avatar_default',
      'description': 'Legacy bio',
    });
    expect(profile.avatarId, 'avatar_default');
    expect(profile.className, isEmpty);
    expect(profile.bio, isEmpty);
    expect(profile.email, isEmpty);
  });
  test('profile patch keeps unrelated legacy data', () {
    final patch = tv1ProfileUpdatePaths(
      const StudentProfile(
        uid: 'alice',
        displayName: 'Alice Updated',
        email: 'alice@example.com',
        avatarId: 'avatar_default',
      ),
    );
    expect(patch, containsPair('profiles/alice/displayName', 'Alice Updated'));
    expect(patch, isNot(contains('profiles/alice')));
    expect(patch['publicProfiles/alice'], {
      'uid': 'alice',
      'displayName': 'Alice Updated',
      'avatarId': 'avatar_default',
      'className': '',
    });
    expect(
      (patch['publicProfiles/alice'] as Map).containsKey('email'),
      isFalse,
    );
    final profile = <String, Object>{'description': 'Legacy bio'};
    for (final entry in patch.entries.where(
      (e) => e.key.startsWith('profiles/alice/'),
    )) {
      profile[entry.key.split('/').last] = entry.value;
    }
    expect(profile['description'], 'Legacy bio');
  });

  test('saved TV1 contact does not grant TV2 chat friendship', () {
    expect(canOpenTv1DirectChat(null), isFalse);
    expect(canOpenTv1DirectChat('sent'), isFalse);
    expect(canOpenTv1DirectChat('received'), isFalse);
    expect(canOpenTv1DirectChat('friends'), isTrue);
  });
}

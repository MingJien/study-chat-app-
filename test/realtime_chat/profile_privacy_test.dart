import 'package:flutter_test/flutter_test.dart';
import 'package:study_chat_app/app/chat_directory.dart';
import 'package:study_chat_app/features/realtime_chat/data/chat_repository.dart';

void main() {
  test(
    'peer profile detail never exposes canonical private bio or description',
    () {
      final fields = {
        'uid': 'bob',
        'displayName': 'Bob',
        'className': 'Mobile A',
        'email': 'bob@example.invalid',
        'bio': 'private bio',
        'description': 'private description',
      };
      expect(visibleProfileDetails(fields, owner: false), ['Mobile A']);
      expect(visibleProfileDetails(fields, owner: true), [
        'Mobile A',
        'private description',
        'private bio',
      ]);
    },
  );
  test(
    'owner profile reads canonical data while peer uses public projection',
    () {
      expect(profileReadPath('alice', 'alice'), 'profiles/alice');
      expect(profileReadPath('alice', 'bob'), 'publicProfiles/bob');
      expect(profileReadPath('bob', 'alice'), 'publicProfiles/alice');
    },
  );

  test('peer display-name lookup never reads canonical profile child', () {
    expect(
      profileReadPath('alice', 'bob', field: 'displayName'),
      'publicProfiles/bob/displayName',
    );
    expect(
      profileReadPath('alice', 'alice', field: 'displayName'),
      'profiles/alice/displayName',
    );
  });
}

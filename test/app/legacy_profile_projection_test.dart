import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:study_chat_app/app/legacy_profile_projection.dart';

void main() {
  test(
    'legacy editor and session form use root multi-path shared projection',
    () {
      final session = File('lib/app/session_form.dart').readAsStringSync();
      final editor = File('lib/app/profile_editor.dart').readAsStringSync();
      expect(session, contains('widget.db.ref().update('));
      expect(
        session,
        contains('legacyProfileUpdatePaths(user.uid, raw, edits)'),
      );
      expect(editor, contains('legacyProfileUpdatePaths(uid, raw, edits)'));
      expect(editor, contains("repo.rest.request(uid, 'PATCH', '', updates)"));
      expect(editor, contains('encoded.length > 140000'));
      expect(editor, isNot(contains('encoded.length > 150000')));
      expect(session, isNot(contains("ref('profiles/\${user.uid}').update")));
    },
  );
  test(
    'mirrors safe final shared fields and preserves private legacy fields',
    () {
      final paths = legacyProfileUpdatePaths(
        'user_1',
        {
          'uid': 'user_1',
          'displayName': 'Old',
          'email': 'secret@example.test',
          'avatarId': 'avatar_01',
          'className': 'A1',
          'bio': 'private',
          'description': 'private',
          'futurePrivateField': 'keep',
        },
        {'displayName': 'New', 'className': 'B2', 'bio': 'still private'},
      );
      expect(paths['profiles/user_1/displayName'], 'New');
      expect(paths['profiles/user_1/className'], 'B2');
      expect(paths['profiles/user_1/bio'], 'still private');
      expect(paths, isNot(contains('profiles/user_1/futurePrivateField')));
      expect(paths['publicProfiles/user_1'], {
        'uid': 'user_1',
        'displayName': 'New',
        'avatarId': 'avatar_01',
        'className': 'B2',
      });
    },
  );

  test('does not invent absent optional fields or leak private fields', () {
    final paths = legacyProfileUpdatePaths(
      'user_2',
      {'uid': 'user_2', 'displayName': 'Old', 'email': 'private'},
      {'displayName': 'New'},
    );
    expect(paths['publicProfiles/user_2'], {
      'uid': 'user_2',
      'displayName': 'New',
    });
    expect(paths.containsKey('profiles/user_2/email'), isFalse);
  });

  test('deleting optional class removes only canonical class, not unrelated fields', () {
    final paths = legacyProfileUpdatePaths(
      'user_3',
      {'uid': 'user_3', 'displayName': 'Old', 'className': 'A1'},
      {'displayName': 'New', 'className': null},
    );
    expect(paths['profiles/user_3/className'], isNull);
    expect(paths['publicProfiles/user_3'], {
      'uid': 'user_3',
      'displayName': 'New',
    });
  });
}

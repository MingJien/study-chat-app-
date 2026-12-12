import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:study_chat_app/features/study_community/integration/firebase_database_room_gateway.dart';

void main() {
  test(
    'profile directory is the public projection, never private profiles',
    () {
      expect(kRoomProfileDirectoryPath, 'publicProfiles');
      final source = File(
        'lib/features/study_community/integration/firebase_database_room_gateway.dart',
      ).readAsStringSync();
      expect(source, contains('.ref(kRoomProfileDirectoryPath)'));
      expect(source, isNot(contains(".ref('profiles')")));
    },
  );
}

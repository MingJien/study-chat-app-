import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('message stream uses an async generator to forward live updates', () {
    final source = File('lib/features/realtime_chat/data/chat_repository.dart')
        .readAsStringSync();
    expect(
      source,
      matches(
        RegExp(
          r'Stream<ChatPageData>\s+watchMessages\(\s*String conversationId,\s*ChatType type,?\s*\)\s*async\*',
        ),
      ),
    );
    expect(source, contains('yield* connection.switchMap((connected)'));
  });
}

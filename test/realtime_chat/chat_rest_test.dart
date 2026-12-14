import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:study_chat_app/features/realtime_chat/data/chat_rest.dart';
import 'package:study_chat_app/features/realtime_chat/domain/chat.dart';

class _User extends Fake implements User {
  @override
  String get uid => 'a';
  @override
  Future<String?> getIdToken([bool forceRefresh = false]) async =>
      forceRefresh ? 'fresh' : 'cached';
}

class _Auth extends Fake implements FirebaseAuth {
  @override
  User? currentUser = _User();
}

void main() {
  final db = Uri.parse('https://example.test');
  const changes = {'roomVotes/room_x/p1/a': 1};
  const activity = {'chatActivity/room_x/event': 'event'};

  test(
    'only omit optional activity after a confirmed Rules rejection',
    () async {
      final sent = <Object?>[];
      final rest = ChatRest(
        _Auth(),
        db,
        MockClient((request) async {
          sent.add(jsonDecode(request.body));
          return sent.length == 1
              ? http.Response('{"error":"Permission denied"}', 401)
              : http.Response('{}', 200);
        }),
      );
      await rest.updateWithActivity('a', changes, activity);
      expect(sent, [
        {...changes, ...activity},
        changes,
      ]);
    },
  );

  for (final status in [403, 503]) {
    test(
      'do not report success on $status or replay uncertain writes',
      () async {
        var count = 0;
        final rest = ChatRest(
          _Auth(),
          db,
          MockClient((request) async {
            count++;
            return http.Response('{"error":"Permission denied"}', status);
          }),
        );
        await expectLater(
          rest.updateWithActivity('a', changes, activity),
          throwsA(isA<ChatFailure>()),
        );
        expect(count, status == 403 ? 2 : 1);
      },
    );
  }

  test(
    'refresh expired credentials once without changing the mutation',
    () async {
      final tokens = <String?>[];
      final rest = ChatRest(
        _Auth(),
        db,
        MockClient((request) async {
          tokens.add(request.url.queryParameters['auth']);
          expect(request.body, 'true');
          return tokens.length == 1
              ? http.Response('{"error":"Auth token is expired"}', 401)
              : http.Response('true', 200);
        }),
      );
      await rest.request('a', 'PUT', 'interactions/room_x/m1/pinned', true);
      expect(tokens, ['cached', 'fresh']);
    },
  );
}

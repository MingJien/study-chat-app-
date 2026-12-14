import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rxdart/rxdart.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:study_chat_app/features/realtime_chat/data/chat_repository.dart';
import 'package:study_chat_app/features/realtime_chat/data/chat_rest.dart';
import 'package:study_chat_app/features/realtime_chat/domain/chat.dart';
import 'package:study_chat_app/features/realtime_chat/domain/speech_input.dart';
import 'package:study_chat_app/features/realtime_chat/presentation/chat_screen.dart';
import 'package:study_chat_app/features/realtime_chat/presentation/followed_questions.dart';

class _NoSpeech implements SpeechInputGateway {
  @override
  Future<void> cancel() async {}
  @override
  Future<void> dispose() async {}
  @override
  Future<bool> initialize({
    required void Function(String status) onStatus,
    required void Function(String errorCode) onError,
  }) async => false;
  @override
  Future<List<SpeechLocaleInfo>> locales() async => const [];
  @override
  Future<void> listen({
    required void Function(SpeechInputUpdate update) onResult,
    String? localeId,
  }) async {}
  @override
  Future<void> stop() async {}
  @override
  Future<String?> systemLocaleId() async => null;
}

class _FakeRest implements ChatRest {
  final requests = <(String method, String path, Object? body)>[];

  @override
  Future<Object?> request(
    String uid,
    String method,
    String path, [
    Object? body,
  ]) async {
    requests.add((method, path, body));
    return null;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _StudyTestRepo implements ChatRepository {
  _StudyTestRepo({
    this.messages = const [],
    this.values = const {},
    Stream<List<FollowedQuestion>>? followedStream,
  }) : _followed = (followedStream ?? Stream.value(const [])).shareReplay(
         maxSize: 1,
       );

  final List<ChatMessage> messages;
  final Map<String, Object?> values;
  final ReplayStream<List<FollowedQuestion>> _followed;
  final writes = <(String path, Object? value)>[];
  final fakeRest = _FakeRest();
  final _connection = StreamController<bool>.broadcast();

  @override
  ChatRest get rest => fakeRest;

  @override
  String get uid => 'uid_me';

  @override
  bool get online => true;

  @override
  bool get active => true;

  @override
  Stream<bool> get connection => _connection.stream;

  @override
  ReplayStream<List<FollowedQuestion>> get followedQuestions => _followed;

  @override
  Stream<Object?> value(String path) => Stream<Object?>.value(
    values.containsKey(path)
        ? values[path]
        : (path == 'contacts/uid_me/uid_peer' ? 'friends' : null),
  );

  @override
  Stream<Map<String, dynamic>> watchChatActivity(String cid) =>
      Stream.value(const {});

  @override
  Stream<ChatReadPoint?> watchReadPoint(String conversationId) =>
      Stream<ChatReadPoint?>.value(
        messages.isEmpty ? null : ChatReadPoint.message(messages.last),
      );

  @override
  Stream<ChatPageData> watchMessages(String conversationId, ChatType type) =>
      Stream<ChatPageData>.value(ChatPageData(messages, cached: false));

  @override
  Stream<ChatPresence> watchPresence(String uid) =>
      Stream<ChatPresence>.value(const ChatPresence(true, null));

  @override
  List<ChatMessage> visible(
    List<ChatMessage> rows,
    Map<String, dynamic> prefs,
  ) => rows;

  @override
  Future<void> write(String path, Object? value) async {
    writes.add((path, value));
  }

  @override
  Future<void> markRead(String conversationId, ChatReadPoint point) async {}

  @override
  Future<void> close() async {
    await _connection.close();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const _dmSummary = ChatSummary(
  id: 'dm_uid_me|uid_peer',
  title: 'Minh An',
  peerUid: 'uid_peer',
);

const _groupSummary = ChatSummary(id: 'room_study', title: 'Nhóm Toán');

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets(
    'study question shows direct reply button and reply to own question shows mark-answer button',
    (tester) async {
      final now = DateTime.now().millisecondsSinceEpoch;
      final q = ChatMessage(
        'q1',
        'uid_me',
        'Đạo hàm của sin(x) là gì?',
        now - 2000,
        kind: 'question',
      );
      final r = ChatMessage(
        'r1',
        'uid_peer',
        'Là cos(x)',
        now - 1000,
        replyTo: 'q1',
      );
      final repo = _StudyTestRepo(messages: [q, r]);
      addTearDown(repo.close);

      await tester.pumpWidget(
        MaterialApp(
          home: ChatScreen(repo, _dmSummary, speechInput: _NoSpeech()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Trả lời câu hỏi'), findsOneWidget);
      expect(find.text('Chốt làm đáp án'), findsOneWidget);

      await tester.tap(find.text('Trả lời câu hỏi'));
      await tester.pump();
      expect(find.text('Trả lời tin nhắn'), findsOneWidget);

      await tester.tap(find.text('Chốt làm đáp án'));
      await tester.pump();
      expect(repo.writes, [('interactions/${_dmSummary.id}/q1/answer', 'r1')]);
    },
  );

  testWidgets(
    'FollowedQuestionsPage displays followed question in waiting section',
    (tester) async {
      final q = ChatMessage(
        'q1',
        'uid_peer',
        'Giải tích phân từng phần như thế nào?',
        1700000000000,
        kind: 'question',
      );
      final repo = _StudyTestRepo(
        followedStream: Stream.value([
          FollowedQuestion(_groupSummary, q, null, null, null),
        ]),
      );
      addTearDown(repo.close);

      await tester.pumpWidget(MaterialApp(home: FollowedQuestionsPage(repo)));
      await tester.pump();

      expect(find.text('Chờ lời giải'), findsOneWidget);
      expect(
        find.text('Giải tích phân từng phần như thế nào?'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'pinned bar collapses 3 pinned items (including pinned reminder) to 1 line showing newest pin and expands on tap',
    (tester) async {
      final now = DateTime.now().millisecondsSinceEpoch;
      final oldMsg = ChatMessage('m_old', 'uid_me', 'Ghim cũ nhất', now - 9000);
      final repo = _StudyTestRepo(
        messages: [oldMsg],
        values: {
          'interactions/${_dmSummary.id}': {
            'm_old': {'pinned': true},
          },
          'roomNotes/${_dmSummary.id}': {
            'n1': {
              'text': 'Ghi chú ghim giữa',
              'author': 'uid_me',
              'createdAt': now - 5000,
              'pinned': true,
            },
          },
          'directReminders/${_dmSummary.id}': {
            'rem1': {
              'text': 'Nhắc hẹn ghim mới nhất',
              'author': 'uid_me',
              'createdAt': now - 1000,
              'at': now + 600000,
              'repeat': 'none',
              'days': 0,
              'offset': 420,
              'pinned': true,
            },
          },
        },
      );
      addTearDown(repo.close);

      await tester.pumpWidget(
        MaterialApp(
          home: ChatScreen(repo, _dmSummary, speechInput: _NoSpeech()),
        ),
      );
      await tester.pumpAndSettle();

      // Collapsed by default: newest pin is shown in the 1-line bar, older pins are hidden.
      final pinBar = find.byKey(const ValueKey('chat_attention_bar'));
      expect(
        find.descendant(
          of: pinBar,
          matching: find.text('Nhắc hẹn ghim mới nhất'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(of: pinBar, matching: find.text('Ghi chú ghim giữa')),
        findsNothing,
      );
      expect(find.byTooltip('Mở rộng danh sách ghim'), findsOneWidget);

      await tester.tap(find.byTooltip('Mở rộng danh sách ghim'));
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: pinBar,
          matching: find.text('Nhắc hẹn ghim mới nhất'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(of: pinBar, matching: find.text('Ghi chú ghim giữa')),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'unfriended direct chat disables composer and shows re-friend banner',
    (tester) async {
      final repo = _StudyTestRepo(values: {'contacts/uid_me/uid_peer': null});
      addTearDown(repo.close);

      await tester.pumpWidget(
        MaterialApp(
          home: ChatScreen(repo, _dmSummary, speechInput: _NoSpeech()),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text(
          'Hai bạn không còn là bạn bè. Kết bạn lại để tiếp tục nhắn tin.',
        ),
        findsOneWidget,
      );
      expect(find.text('Kết bạn'), findsOneWidget);
      expect(find.byTooltip('Gửi tin nhắn'), findsNothing);

      await tester.tap(find.text('Kết bạn'));
      await tester.pump();
      expect(repo.fakeRest.requests, [
        (
          'PATCH',
          '',
          {
            'contacts/uid_me/uid_peer': 'sent',
            'contacts/uid_peer/uid_me': 'received',
          },
        ),
      ]);
    },
  );
}

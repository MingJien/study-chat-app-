import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:study_chat_app/features/realtime_chat/data/chat_repository.dart';
import 'package:study_chat_app/features/realtime_chat/domain/chat.dart';
import 'package:study_chat_app/features/realtime_chat/domain/speech_input.dart';
import 'package:study_chat_app/features/realtime_chat/presentation/chat_screen.dart';

class _ChatRepo implements ChatRepository {
  _ChatRepo(this.messages, {this.isOnline = true});
  List<ChatMessage> messages;
  bool isOnline;
  StreamController<ChatPageData>? feedUpdates;
  int markReadCalls = 0;
  final _connection = StreamController<bool>.broadcast();
  @override
  String get uid => 'uid_me';
  @override
  bool get online => isOnline;
  @override
  Stream<bool> get connection => _connection.stream;
  @override
  Stream<Object?> value(String path) => Stream<Object?>.value(
    path == 'contacts/uid_me/uid_peer' ? 'friends' : null,
  );
  @override
  Stream<Map<String, dynamic>> watchChatActivity(String cid) =>
      Stream<Map<String, dynamic>>.value(const {});
  @override
  Stream<ChatReadPoint?> watchReadPoint(String conversationId) =>
      Stream<ChatReadPoint?>.value(ChatReadPoint.message(messages.first));
  @override
  Stream<ChatPageData> watchMessages(String conversationId, ChatType type) =>
      feedUpdates?.stream ??
      Stream<ChatPageData>.value(ChatPageData(messages, cached: !isOnline));
  @override
  Stream<ChatPresence> watchPresence(String uid) =>
      Stream<ChatPresence>.value(const ChatPresence(true, null));
  @override
  List<ChatMessage> visible(
    List<ChatMessage> rows,
    Map<String, dynamic> prefs,
  ) => rows;
  @override
  Future<void> markRead(String conversationId, ChatReadPoint point) async {
    markReadCalls++;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
  @override
  Future<void> close() async {
    await feedUpdates?.close();
    await _connection.close();
  }
}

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

Finder timelineRow(String id) => find.byWidgetPredicate(
  (widget) => widget is Semantics && widget.key == ValueKey<String>(id),
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets(
    'short focused conversation fills viewport without centering message',
    (tester) async {
      tester.view.physicalSize = const Size(360, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      final repo = _ChatRepo([
        ChatMessage(
          'only',
          'uid_peer',
          'onl này hr',
          DateTime.now().millisecondsSinceEpoch,
        ),
      ]);
      addTearDown(repo.close);
      await tester.pumpWidget(
        MaterialApp(
          home: ChatScreen(
            repo,
            const ChatSummary(
              id: 'dm_uid_me|uid_peer',
              title: 'Bạn học',
              peerUid: 'uid_peer',
            ),
            speechInput: _NoSpeech(),
            initialMessageId: 'only',
          ),
        ),
      );
      await tester.pumpAndSettle();
      final timeline = find.descendant(
        of: find.byType(ChatScreen),
        matching: find.byType(SingleChildScrollView),
      );
      expect(timeline, findsOneWidget);
      final viewport = tester.getRect(timeline);
      expect(viewport.left, closeTo(0, 1));
      expect(viewport.width, closeTo(360, 1));
      expect(viewport.height, greaterThan(350));
      final row = tester.getRect(timelineRow('only'));
      expect(row.left, closeTo(16, 2));
      expect(row.width, closeTo(328, 2));
      expect(tester.getRect(find.text('onl này hr')).left, lessThan(80));
      expect(tester.getRect(find.text('Về cuối chat')).right, greaterThan(250));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'unread-focused chat keeps received rows at left and sent rows at right',
    (tester) async {
      tester.view.physicalSize = const Size(360, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      final today = DateTime.now();
      final yesterday = today.subtract(const Duration(days: 1));
      final base = DateTime(
        today.year,
        today.month,
        today.day,
        12,
      ).millisecondsSinceEpoch;
      final messages = <ChatMessage>[
        ChatMessage(
          'read',
          'uid_me',
          'Đã đọc hôm trước',
          DateTime(
            yesterday.year,
            yesterday.month,
            yesterday.day,
            12,
          ).millisecondsSinceEpoch,
        ),
        ChatMessage('first_today', 'uid_peer', 'tin ngắn', base),
        ChatMessage(
          'second_today',
          'uid_peer',
          'đây là nội dung dài hơn một chút',
          base + 1000,
        ),
        ChatMessage('sent_today', 'uid_me', 'tin gửi', base + 2000),
        for (var i = 4; i < 22; i++)
          ChatMessage(
            'later_$i',
            i.isEven ? 'uid_peer' : 'uid_me',
            'tin tiếp $i',
            base + i * 1000,
          ),
      ];
      final repo = _ChatRepo(messages);
      addTearDown(repo.close);
      await tester.pumpWidget(
        MaterialApp(
          home: ChatScreen(
            repo,
            const ChatSummary(
              id: 'dm_uid_me|uid_peer',
              title: 'Tiểu Chiến',
              peerUid: 'uid_peer',
            ),
            speechInput: _NoSpeech(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // The automatic unread jump must be exercised, not just the ordinary list.
      expect(
        find.descendant(
          of: find.byType(ChatScreen),
          matching: find.byType(SingleChildScrollView),
        ),
        findsWidgets,
      );
      expect(find.text('tin ngắn'), findsOneWidget);
      final highlighted = tester
          .widgetList<MessageBubble>(find.byType(MessageBubble))
          .where((bubble) => bubble.highlighted)
          .map((bubble) => bubble.message.id)
          .toList();
      expect(highlighted, ['first_today']);
      expect(timelineRow('first_today'), findsOneWidget);
      expect(timelineRow('second_today'), findsOneWidget);
      expect(timelineRow('sent_today'), findsOneWidget);
      final first = tester.getRect(timelineRow('first_today'));
      final second = tester.getRect(timelineRow('second_today'));
      final sent = tester.getRect(timelineRow('sent_today'));
      expect(first.width, greaterThan(300));
      expect(second.width, greaterThan(300));
      expect(first.left, closeTo(16, 2));
      expect(second.left, closeTo(16, 2));
      expect(sent.right, closeTo(344, 2));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'notification targets its message even when another message is unread',
    (tester) async {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      const messages = <ChatMessage>[
        ChatMessage('read', 'uid_me', 'Đã đọc', 1000),
        ChatMessage('unread', 'uid_peer', 'Tin chưa đọc trước', 2000),
        ChatMessage('notified', 'uid_peer', 'Tin vừa thông báo', 3000),
      ];
      final repo = _ChatRepo(messages);
      addTearDown(repo.close);
      await tester.pumpWidget(
        MaterialApp(
          home: ChatScreen(
            repo,
            const ChatSummary(
              id: 'dm_uid_me|uid_peer',
              title: 'Tiểu Chiến',
              peerUid: 'uid_peer',
            ),
            speechInput: _NoSpeech(),
            initialMessageId: 'notified',
          ),
        ),
      );
      await tester.pumpAndSettle();
      final highlighted = tester
          .widgetList<MessageBubble>(find.byType(MessageBubble))
          .where((bubble) => bubble.highlighted)
          .map((bubble) => bubble.message.id)
          .toList();
      expect(highlighted, ['notified']);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'offline cached notification focuses visible target without marking read',
    (tester) async {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      final messages = <ChatMessage>[
        const ChatMessage('read', 'uid_me', 'Đã đọc', 1000),
        const ChatMessage(
          'notified',
          'uid_peer',
          'Tin thông báo offline',
          2000,
        ),
        for (var i = 0; i < 25; i++)
          ChatMessage('cached_$i', 'uid_peer', 'Tin đã lưu $i', 3000 + i),
      ];
      final repo = _ChatRepo(messages, isOnline: false);
      addTearDown(repo.close);
      await tester.pumpWidget(
        MaterialApp(
          home: ChatScreen(
            repo,
            const ChatSummary(
              id: 'dm_uid_me|uid_peer',
              title: 'Tiểu Chiến',
              peerUid: 'uid_peer',
            ),
            speechInput: _NoSpeech(),
            initialMessageId: 'notified',
          ),
        ),
      );
      await tester.pumpAndSettle();
      final highlighted = tester
          .widgetList<MessageBubble>(find.byType(MessageBubble))
          .where((bubble) => bubble.highlighted)
          .map((bubble) => bubble.message.id)
          .toList();
      expect(highlighted, ['notified']);
      expect(timelineRow('notified'), findsOneWidget);
      final target = tester.getRect(timelineRow('notified'));
      final viewport = tester.getRect(find.byType(SingleChildScrollView).first);
      expect(target.overlaps(viewport), isTrue);
      expect(repo.markReadCalls, 0);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'uncached offline notification retries when live messages arrive',
    (tester) async {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      final cached = <ChatMessage>[
        const ChatMessage('read', 'uid_me', 'Đã đọc', 1000),
        for (var i = 0; i < 25; i++)
          ChatMessage('cached_$i', 'uid_peer', 'Tin đã lưu $i', 3000 + i),
      ];
      final repo = _ChatRepo(cached, isOnline: false);
      repo.feedUpdates = StreamController<ChatPageData>.broadcast();
      addTearDown(repo.close);
      await tester.pumpWidget(
        MaterialApp(
          home: ChatScreen(
            repo,
            const ChatSummary(
              id: 'dm_uid_me|uid_peer',
              title: 'Tiểu Chiến',
              peerUid: 'uid_peer',
            ),
            speechInput: _NoSpeech(),
            initialMessageId: 'notified',
          ),
        ),
      );
      repo.feedUpdates!.add(ChatPageData(cached, cached: true));
      await tester.pumpAndSettle();
      expect(
        tester
            .widgetList<MessageBubble>(find.byType(MessageBubble))
            .where((bubble) => bubble.highlighted),
        isEmpty,
      );
      expect(repo.markReadCalls, 0);

      repo.isOnline = true;
      repo._connection.add(true);
      await tester.pumpAndSettle();
      expect(
        tester
            .widgetList<MessageBubble>(find.byType(MessageBubble))
            .where((bubble) => bubble.highlighted),
        isEmpty,
      );
      repo.messages = [
        cached.first,
        const ChatMessage(
          'notified',
          'uid_peer',
          'Tin thông báo sau khi kết nối',
          2000,
        ),
        ...cached.skip(1),
      ];
      repo.feedUpdates!.add(ChatPageData(repo.messages, cached: false));
      await tester.pumpAndSettle();
      final highlighted = tester
          .widgetList<MessageBubble>(find.byType(MessageBubble))
          .where((bubble) => bubble.highlighted)
          .map((bubble) => bubble.message.id)
          .toList();
      expect(highlighted, ['notified']);
      expect(timelineRow('notified'), findsOneWidget);
      final target = tester.getRect(timelineRow('notified'));
      final viewport = tester.getRect(find.byType(SingleChildScrollView).first);
      expect(target.overlaps(viewport), isTrue);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('missing notification message falls back to first unread', (
    tester,
  ) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    const messages = <ChatMessage>[
      ChatMessage('read', 'uid_me', 'Đã đọc', 1000),
      ChatMessage('unread', 'uid_peer', 'Tin chưa đọc trước', 2000),
      ChatMessage('later', 'uid_peer', 'Tin sau', 3000),
    ];
    final repo = _ChatRepo(messages);
    addTearDown(repo.close);
    await tester.pumpWidget(
      MaterialApp(
        home: ChatScreen(
          repo,
          const ChatSummary(
            id: 'dm_uid_me|uid_peer',
            title: 'Tiểu Chiến',
            peerUid: 'uid_peer',
          ),
          speechInput: _NoSpeech(),
          initialMessageId: 'missing',
        ),
      ),
    );
    await tester.pumpAndSettle();
    final highlighted = tester
        .widgetList<MessageBubble>(find.byType(MessageBubble))
        .where((bubble) => bubble.highlighted)
        .map((bubble) => bubble.message.id)
        .toList();
    expect(highlighted, ['unread']);
    expect(tester.takeException(), isNull);
  });
}

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:study_chat_app/features/realtime_chat/data/chat_repository.dart';
import 'package:study_chat_app/features/realtime_chat/domain/chat.dart';
import 'package:study_chat_app/features/realtime_chat/domain/speech_input.dart';
import 'package:study_chat_app/features/realtime_chat/presentation/chat_screen.dart';

class _FakeChatRepository implements ChatRepository {
  _FakeChatRepository(this.messages, {this.isOnline = true});

  final List<ChatMessage> messages;
  final bool isOnline;
  final writes = <String, Object?>{};
  final recalledMessages = <ChatMessage>[];
  final hiddenMessages = <ChatMessage>[];

  @override
  Future<void> recall(String cid, ChatMessage message) async {
    recalledMessages.add(message);
  }

  @override
  Future<void> hideMessages(String cid, Iterable<ChatMessage> messages) async {
    hiddenMessages.addAll(messages);
  }

  @override
  Future<void> write(String path, Object? data) async {
    writes[path] = data;
  }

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
      Stream<ChatReadPoint?>.value(null);

  @override
  Stream<ChatPageData> watchMessages(String conversationId, ChatType type) =>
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
  String newMessageId(String id) => 'msg_new';

  @override
  Future<void> markRead(String conversationId, ChatReadPoint point) async {}

  @override
  Future<void> close() async {
    await _connection.close();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _NoopSpeechInput implements SpeechInputGateway {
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

Widget _buildApp(_FakeChatRepository repo, {TextScaler? textScaler}) {
  const summary = ChatSummary(
    id: 'dm_uid_me|uid_peer',
    title: 'Tiểu Chiến',
    peerUid: 'uid_peer',
  );
  return MaterialApp(
    builder: textScaler == null
        ? null
        : (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: textScaler),
            child: child!,
          ),
    home: ChatScreen(repo, summary, speechInput: _NoopSpeechInput()),
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets(
    'select-text immediately selects message, shows Copy without auto-asking, and tap outside exits',
    (tester) async {
      String? copiedText;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
            if (call.method == 'Clipboard.setData') {
              copiedText = (call.arguments as Map)['text'] as String?;
            }
            return null;
          });
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, null),
      );

      const messageText = 'Đoạn văn bản để sao chép';
      final repo = _FakeChatRepository([
        const ChatMessage('m1', 'uid_peer', messageText, 1000),
      ]);
      addTearDown(repo.close);

      await tester.pumpWidget(_buildApp(repo));
      await tester.pumpAndSettle();

      expect(find.byType(SelectionArea), findsNothing);

      // Long press opens the full action sheet.
      await tester.longPress(find.text(messageText));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Thả cảm xúc'), findsOneWidget);
      expect(find.byTooltip('Trả lời'), findsOneWidget);
      expect(find.byTooltip('Chọn đoạn chữ'), findsOneWidget);
      expect(find.byType(SelectionArea), findsNothing);

      // Tapping 'Chọn đoạn chữ' immediately selects text and shows toolbar without a second long press.
      await tester.tap(find.byTooltip('Chọn đoạn chữ'));
      await tester.pumpAndSettle();
      expect(find.byType(SelectionArea), findsOneWidget);
      final listener = tester.widget<SelectionListener>(
        find.byType(SelectionListener),
      );
      final range = listener.selectionNotifier.selection.range;
      expect(range, isNotNull);
      expect(range!.startOffset, 0);
      expect(range.endOffset, messageText.length);
      expect(find.text('Copy'), findsOneWidget);
      expect(find.text('Hỏi về đoạn này'), findsOneWidget);
      expect(find.textContaining('Hỏi về đoạn · '), findsNothing);

      // Copy immediately works and exits text-selection mode cleanly.
      await tester.tap(find.text('Copy'));
      await tester.pumpAndSettle();
      expect(copiedText, messageText);
      expect(find.byType(SelectionArea), findsNothing);
      expect(find.text('Copy'), findsNothing);

      // Re-enter selection, tap outside to exit cleanly.
      await tester.longPress(find.text(messageText));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Chọn đoạn chữ'));
      await tester.pumpAndSettle();
      expect(find.byType(SelectionArea), findsOneWidget);

      await tester.tapAt(const Offset(10, 100));
      await tester.pumpAndSettle();
      expect(find.byType(SelectionArea), findsNothing);

      // Re-enter selection and explicitly tap 'Hỏi về đoạn này'.
      await tester.longPress(find.text(messageText));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Chọn đoạn chữ'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Hỏi về đoạn này'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Hỏi về đoạn · '), findsOneWidget);
      expect(find.byType(SelectionArea), findsNothing);
    },
  );

  testWidgets('own message actions remain tappable on a narrow phone', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 640);
    addTearDown(tester.view.reset);
    final repo = _FakeChatRepository([
      const ChatMessage('m1', 'uid_me', 'Bài của mình', 1000),
    ]);
    addTearDown(repo.close);
    await tester.pumpWidget(_buildApp(repo));
    await tester.pumpAndSettle();
    await tester.longPress(find.text('Bài của mình'));
    await tester.pumpAndSettle();
    for (final label in [
      'Thu hồi với mọi người',
      'Xóa ở phía tôi',
      'Sao chép',
      'Ghim tin nhắn',
    ]) {
      expect(find.text(label).hitTestable(), findsOneWidget);
    }
    await tester.tap(find.text('Ghim tin nhắn'));
    await tester.pumpAndSettle();
    expect(repo.writes['interactions/dm_uid_me|uid_peer/m1/pinned'], true);
    expect(find.text('Đã ghim tin nhắn'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('own actions work in a scrollable 320px sheet at 2x text', (
    tester,
  ) async {
    String? copiedText;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'Clipboard.setData') {
            copiedText = (call.arguments as Map)['text'] as String?;
          }
          return null;
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null),
    );
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 640);
    addTearDown(tester.view.reset);
    const message = ChatMessage('m1', 'uid_me', 'Tin nhắn phóng to', 1000);
    final repo = _FakeChatRepository([message]);
    addTearDown(repo.close);
    await tester.pumpWidget(
      _buildApp(repo, textScaler: const TextScaler.linear(2)),
    );
    await tester.pumpAndSettle();

    Future<void> openAction(String label) async {
      await tester.longPress(find.text(message.content));
      await tester.pumpAndSettle();
      final action = find.text(label);
      expect(action, findsOneWidget);
      await tester.ensureVisible(action);
      await tester.pumpAndSettle();
      expect(action.hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    }

    await openAction('Sao chép');
    await tester.tap(find.text('Sao chép'));
    await tester.pumpAndSettle();
    expect(copiedText, message.content);
    expect(tester.takeException(), isNull);

    await openAction('Ghim tin nhắn');
    await tester.tap(find.text('Ghim tin nhắn'));
    await tester.pumpAndSettle();
    expect(repo.writes['interactions/dm_uid_me|uid_peer/m1/pinned'], true);
    expect(tester.takeException(), isNull);

    Future<void> tapSheetChoice(String label) async {
      final choice = find.text(label);
      final sheetScrollable = find
          .descendant(
            of: find.byType(BottomSheet),
            matching: find.byType(Scrollable),
          )
          .last;
      await tester.scrollUntilVisible(choice, 120, scrollable: sheetScrollable);
      await tester.ensureVisible(choice);
      await tester.pumpAndSettle();
      await tester.tap(choice);
      await tester.pumpAndSettle();
    }

    await openAction('Thu hồi với mọi người');
    await tester.tap(find.text('Thu hồi với mọi người'));
    await tester.pumpAndSettle();
    expect(find.text('Thu hồi tin này cho tất cả thành viên?'), findsOneWidget);
    await tapSheetChoice('Thu hồi');
    expect(repo.recalledMessages, [message]);
    expect(tester.takeException(), isNull);

    await openAction('Xóa ở phía tôi');
    await tester.tap(find.text('Xóa ở phía tôi'));
    await tester.pumpAndSettle();
    expect(find.text('Xóa 1 tin ở phía bạn?'), findsOneWidget);
    await tapSheetChoice('Xóa');
    expect(repo.hiddenMessages, [message]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('text selection works on narrow 320px screen and when offline', (
    tester,
  ) async {
    String? copiedText;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'Clipboard.setData') {
            copiedText = (call.arguments as Map)['text'] as String?;
          }
          return null;
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null),
    );

    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final repo = _FakeChatRepository([
      const ChatMessage(
        'm1',
        'uid_me',
        'Tin nhắn của mình khi ngoại tuyến',
        1000,
      ),
      const ChatMessage(
        'm2',
        'uid_peer',
        'Tin đã thu hồi',
        2000,
        recalled: true,
      ),
    ], isOnline: false);
    addTearDown(repo.close);

    await tester.pumpWidget(_buildApp(repo));
    await tester.pumpAndSettle();

    const offlineText = 'Tin nhắn của mình khi ngoại tuyến';
    await tester.longPress(find.text(offlineText));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Chọn đoạn chữ'), findsOneWidget);
    expect(find.byTooltip('Trả lời'), findsNothing);
    expect(find.byTooltip('Chuyển tiếp'), findsNothing);

    await tester.tap(find.byTooltip('Chọn đoạn chữ'));
    await tester.pumpAndSettle();
    expect(find.byType(SelectionArea), findsOneWidget);
    expect(find.text('Copy'), findsOneWidget);
    expect(find.text('Hỏi về đoạn này'), findsNothing);
    await tester.tap(find.text('Copy'));
    await tester.pumpAndSettle();
    expect(copiedText, offlineText);
    expect(find.byType(SelectionArea), findsNothing);

    await tester.longPress(find.text('Tin đã thu hồi'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Chọn đoạn chữ'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'MessageBubble auto-selects on toggle and direct entry and cancels cleanly',
    (tester) async {
      String? copiedText;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
            if (call.method == 'Clipboard.setData') {
              copiedText = (call.arguments as Map)['text'] as String?;
            }
            return null;
          });
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, null),
      );

      const toggleText = 'Đoạn văn bản bật chọn';
      final enabled = ValueNotifier<bool>(false);
      addTearDown(enabled.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ValueListenableBuilder<bool>(
              valueListenable: enabled,
              builder: (context, isEnabled, _) => MessageBubble(
                message: const ChatMessage(
                  'm_toggle',
                  'uid_peer',
                  toggleText,
                  1000,
                ),
                own: false,
                showAuthor: false,
                profile: null,
                fallback: 'Peer',
                onProfile: () {},
                textSelectionEnabled: isEnabled,
                onExitTextSelection: () => enabled.value = false,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      enabled.value = true;
      await tester.pumpAndSettle();
      expect(find.byType(SelectionArea), findsOneWidget);
      final toggleListener = tester.widget<SelectionListener>(
        find.byType(SelectionListener),
      );
      final toggleRange = toggleListener.selectionNotifier.selection.range;
      expect(toggleRange, isNotNull);
      expect(toggleRange!.startOffset, 0);
      expect(toggleRange.endOffset, toggleText.length);
      expect(find.text('Copy'), findsOneWidget);

      await tester.tap(find.text('Copy'));
      await tester.pumpAndSettle();
      expect(copiedText, toggleText);

      // Cancel pending auto-select before queued callbacks finish.
      enabled.value = false;
      await tester.pump();
      enabled.value = true;
      await tester.pump();
      enabled.value = false;
      await tester.pumpAndSettle();
      expect(find.byType(SelectionArea), findsNothing);
      expect(find.text('Copy'), findsNothing);
      expect(tester.takeException(), isNull);

      // Direct entry with textSelectionEnabled initially true.
      const directText = 'Đoạn văn bản mở sẵn';
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MessageBubble(
              message: const ChatMessage(
                'm_direct',
                'uid_peer',
                directText,
                2000,
              ),
              own: false,
              showAuthor: false,
              profile: null,
              fallback: 'Peer',
              onProfile: () {},
              textSelectionEnabled: true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(SelectionArea), findsOneWidget);
      final directListener = tester.widget<SelectionListener>(
        find.byType(SelectionListener),
      );
      final directRange = directListener.selectionNotifier.selection.range;
      expect(directRange, isNotNull);
      expect(directRange!.startOffset, 0);
      expect(directRange.endOffset, directText.length);
      expect(find.text('Copy'), findsOneWidget);
      await tester.tap(find.text('Copy'));
      await tester.pumpAndSettle();
      expect(copiedText, directText);

      // Unmount while selection active without errors.
      await tester.pumpWidget(const MaterialApp(home: Scaffold()));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );
}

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
  final _connection = StreamController<bool>.broadcast();

  @override
  String get uid => 'uid_me';

  @override
  bool get online => isOnline;

  @override
  Stream<bool> get connection => _connection.stream;

  @override
  Stream<Object?> value(String path) => Stream<Object?>.value(null);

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

Widget _buildApp(_FakeChatRepository repo) {
  const summary = ChatSummary(
    id: 'dm_uid_me|uid_peer',
    title: 'Tiểu Chiến',
    peerUid: 'uid_peer',
  );
  return MaterialApp(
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

      // Normal long press opens floating message tools.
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

      // Copy immediately works.
      await tester.tap(find.text('Copy'));
      await tester.pumpAndSettle();
      expect(copiedText, messageText);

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

    await tester.longPress(find.text('Tin đã thu hồi'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Chọn đoạn chữ'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}

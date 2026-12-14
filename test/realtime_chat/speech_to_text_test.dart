import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:study_chat_app/features/realtime_chat/data/chat_repository.dart';
import 'package:study_chat_app/features/realtime_chat/data/chat_rest.dart';
import 'package:study_chat_app/features/realtime_chat/domain/chat.dart';
import 'package:study_chat_app/features/realtime_chat/domain/speech_input.dart';
import 'package:study_chat_app/features/realtime_chat/presentation/chat_screen.dart';
import 'package:study_chat_app/features/realtime_chat/presentation/chat_widgets.dart';

class _FakeChatRepository implements ChatRepository {
  _FakeChatRepository({
    this.messages = const [],
    this.values = const {},
    this.studyData = const {},
  });

  final List<ChatMessage> messages;
  final Map<String, Object?> values;
  final sentMessages =
      <({String conversationId, String content, String? id})>[];
  final Map<String, Object?> studyData;

  @override
  ChatRest get rest => _StudyRest(studyData);

  @override
  Future<List<ChatMessage>> studyQuestions(
    String cid,
    Map<String, dynamic> prefs,
  ) async => messages.where((m) => m.kind == 'question').toList();

  final followWrites = <(String, String, bool)>[];
  final _connection = StreamController<bool>.broadcast();
  var _nextId = 1;

  @override
  String get uid => 'uid_me';

  @override
  bool get online => true;

  @override
  Stream<bool> get connection => _connection.stream;

  @override
  Stream<Object?> value(String path) => Stream<Object?>.value(
    values.containsKey(path)
        ? values[path]
        : (path == 'contacts/uid_me/uid_peer' ? 'friends' : null),
  );

  @override
  Stream<ChatReadPoint?> watchReadPoint(String conversationId) =>
      Stream<ChatReadPoint?>.value(
        messages.isEmpty ? null : ChatReadPoint.message(messages.last),
      );

  @override
  Stream<Map<String, dynamic>> watchChatActivity(String cid) =>
      Stream.value(const {});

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
  String newMessageId(String id) => 'msg_${_nextId++}';

  @override
  Future<void> sendMessage(
    String conversationId,
    String content, {
    String? messageId,
    String? kind,
    String? replyTo,
    String? attachment,
    QuestionAnchor? anchor,
  }) async {
    sentMessages.add((
      conversationId: conversationId,
      content: content,
      id: messageId,
    ));
  }

  @override
  Future<void> followQuestion(String cid, String mid, bool follow) async {
    followWrites.add((cid, mid, follow));
  }

  @override
  Future<void> markRead(String conversationId, ChatReadPoint point) async {}

  @override
  Future<ChatCatchUp> catchUp(
    String conversationId,
    ChatReadPoint start,
  ) async => const ChatCatchUp([], limited: false);

  @override
  Future<void> close() async {
    await _connection.close();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _StudyRest implements ChatRest {
  const _StudyRest(this.data);

  final Map<String, Object?> data;

  @override
  Future<Object?> request(
    String uid,
    String method,
    String path, [
    Object? body,
  ]) async => data[path];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeSpeechInputGateway implements SpeechInputGateway {
  _FakeSpeechInputGateway({this.available = true});

  final bool available;
  final List<SpeechLocaleInfo> supportedLocales = const [
    SpeechLocaleInfo(localeId: 'en_US', name: 'English (US)'),
    SpeechLocaleInfo(localeId: 'vi_VN', name: 'Tiếng Việt (Việt Nam)'),
  ];
  final String? systemLocale = 'en_US';

  int initializeCalls = 0;
  int listenCalls = 0;
  int stopCalls = 0;
  int cancelCalls = 0;
  int disposeCalls = 0;
  String? lastLocaleId;
  bool emitDoneOnStop = true;
  Completer<void>? initializeGate;
  Completer<void>? cancelGate;
  void Function(SpeechInputUpdate update)? priorResult;
  void Function(String status)? priorStatus;
  void Function(String errorCode)? priorError;

  void Function(String status)? _onStatus;
  void Function(String errorCode)? _onError;
  void Function(SpeechInputUpdate update)? _onResult;

  @override
  Future<bool> initialize({
    required void Function(String status) onStatus,
    required void Function(String errorCode) onError,
  }) async {
    initializeCalls++;
    priorStatus = _onStatus;
    priorError = _onError;
    _onStatus = onStatus;
    _onError = onError;
    await initializeGate?.future;
    return available;
  }

  @override
  Future<List<SpeechLocaleInfo>> locales() async => supportedLocales;

  @override
  Future<String?> systemLocaleId() async => systemLocale;

  @override
  Future<void> listen({
    required void Function(SpeechInputUpdate update) onResult,
    String? localeId,
  }) async {
    listenCalls++;
    lastLocaleId = localeId;
    priorResult = _onResult;
    _onResult = onResult;
  }

  @override
  Future<void> stop() async {
    stopCalls++;
    if (emitDoneOnStop) _onStatus?.call('done');
  }

  @override
  Future<void> cancel() async {
    cancelCalls++;
    await cancelGate?.future;
  }

  @override
  Future<void> dispose() async {
    disposeCalls++;
  }

  void emitResult(String words, {bool isFinal = false}) {
    _onResult?.call(
      SpeechInputUpdate(recognizedWords: words, isFinal: isFinal),
    );
  }

  void emitStatus(String status) {
    _onStatus?.call(status);
  }

  void emitError(String errorCode) {
    _onError?.call(errorCode);
  }
}

const _summary = ChatSummary(
  id: 'dm_uid_me|uid_peer',
  title: 'Minh An',
  peerUid: 'uid_peer',
);

Widget _buildChatTestApp(
  _FakeChatRepository repo,
  SpeechInputGateway speech, {
  RouteFactory? onGenerateRoute,
}) => MaterialApp(
  home: ChatScreen(repo, _summary, speechInput: speech),
  onGenerateRoute: onGenerateRoute,
);

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('chat displays a shared reminder when it is due', (tester) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final repo = _FakeChatRepository(
      values: {
        'directReminders/${_summary.id}': {
          'review': {
            'author': 'uid_peer',
            'text': 'Ôn bài trước giờ thi',
            'createdAt': now - 60000,
            'at': now - 500,
            'repeat': 'none',
            'days': 0,
            'offset': 420,
          },
        },
      },
    );
    addTearDown(repo.close);
    await tester.pumpWidget(_buildChatTestApp(repo, _FakeSpeechInputGateway()));
    await tester.pumpAndSettle();
    expect(find.text('Đến giờ nhắc hẹn'), findsOneWidget);
    expect(find.text('Ôn bài trước giờ thi'), findsWidgets);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'polls stay in the timeline and only pinned items appear above it',
    (tester) async {
      final repo = _FakeChatRepository(
        values: {
          'roomPolls/${_summary.id}': {
            'first': {
              'createdAt': 10,
              'text': 'Lịch học thứ Hai',
              'pinned': false,
            },
            'second': {
              'createdAt': 20,
              'text': 'Lịch thi cuối kỳ',
              'pinned': true,
            },
          },
        },
      );
      addTearDown(repo.close);
      await tester.pumpWidget(
        _buildChatTestApp(repo, _FakeSpeechInputGateway()),
      );
      await tester.pumpAndSettle();
      expect(find.text('Lịch học thứ Hai'), findsOneWidget);
      expect(find.text('Lịch thi cuối kỳ'), findsNWidgets(2));
      expect(
        tester.getTopLeft(find.text('Lịch thi cuối kỳ').first).dy,
        lessThan(tester.getTopLeft(find.text('Lịch học thứ Hai')).dy),
      );
    },
  );

  testWidgets(
    'board tools live in the board and the conversation menu keeps starred messages',
    (tester) async {
      final repo = _FakeChatRepository();
      addTearDown(repo.close);
      await tester.pumpWidget(
        _buildChatTestApp(repo, _FakeSpeechInputGateway()),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Thêm vào tin nhắn'));
      await tester.pumpAndSettle();
      expect(find.text('Đặt câu hỏi học tập'), findsOneWidget);
      expect(find.text('Bộ sticker'), findsOneWidget);
      expect(find.text('Gửi tệp hoặc ảnh · tối đa 1 MiB'), findsOneWidget);
      expect(find.text('Tạo bình chọn'), findsNothing);
      tester.state<NavigatorState>(find.byType(Navigator)).pop();
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Công cụ hội thoại'));
      await tester.pumpAndSettle();
      expect(find.text('Thông tin hội thoại'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Tin nhắn đã đánh dấu'), 180);
      expect(find.text('Tin nhắn đã đánh dấu'), findsOneWidget);
      expect(find.text('Tạo bình chọn'), findsNothing);
      expect(find.text('Viết ghi chú'), findsNothing);
      expect(find.text('Tạo nhắc hẹn'), findsNothing);
      expect(find.text('Ghim hội thoại'), findsNothing);
      expect(find.text('Lưu trữ hội thoại'), findsNothing);
    },
  );

  testWidgets('reminder presets fit one row on a narrow phone', (tester) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repo = _FakeChatRepository();
    addTearDown(repo.close);
    await tester.pumpWidget(_buildChatTestApp(repo, _FakeSpeechInputGateway()));
    await tester.pumpAndSettle();
    final chatError = tester.takeException();
    if (chatError != null) throw chatError;
    await tester.tap(find.byTooltip('Bảng tin hội thoại'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Thêm vào bảng tin'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tạo nhắc hẹn'));
    await tester.pumpAndSettle();

    final presets = ['15 phút nữa', '30 phút nữa', '1 giờ nữa'];
    final centers = presets
        .map((label) => tester.getCenter(find.text(label)))
        .toList();
    expect(centers.map((point) => point.dy).toSet(), hasLength(1));
    expect(
      centers.map((point) => point.dx),
      orderedEquals(centers.map((point) => point.dx).toList()..sort()),
    );
    expect(find.text('Lặp lại'), findsOneWidget);
    expect(find.text('Không lặp lại'), findsOneWidget);
    expect(find.text('9:00 ngày mai'), findsNothing);
    final reminderError = tester.takeException();
    if (reminderError != null) throw reminderError;
  });

  testWidgets('default wallpaper takes effect in the open conversation', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 920);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final key =
        'chat-wallpaper:study-chat-draft/uid_me/${Uri.encodeComponent(_summary.id)}';
    SharedPreferences.setMockInitialValues({
      key: 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+a1Z8AAAAASUVORK5CYII=',
    });
    final repo = _FakeChatRepository(
      messages: const [ChatMessage('one', 'uid_peer', 'Tin nhắn mẫu', 1)],
    );
    addTearDown(repo.close);
    await tester.pumpWidget(_buildChatTestApp(repo, _FakeSpeechInputGateway()));
    await tester.pumpAndSettle();
    expect(find.byType(ChatWallpaperImage), findsOneWidget);
    expect(find.text('Tin nhắn mẫu'), findsOneWidget);
    await tester.tap(find.byTooltip('Công cụ hội thoại'));
    await tester.pumpAndSettle();
    final wallpaper = find.text('Ảnh nền cuộc trò chuyện');
    await tester.tap(wallpaper);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dùng ảnh nền mặc định'));
    await tester.pumpAndSettle();
    expect(find.byType(ChatWallpaperImage), findsNothing);
    expect(find.text('Tin nhắn mẫu'), findsOneWidget);
    expect((await SharedPreferences.getInstance()).containsKey(key), isFalse);
  });

  testWidgets('tapping a room code in a message opens the join route', (
    tester,
  ) async {
    final repo = _FakeChatRepository(
      messages: const [ChatMessage('link', 'uid_peer', 'room_mobile', 1)],
    );
    addTearDown(repo.close);
    await tester.pumpWidget(
      _buildChatTestApp(
        repo,
        _FakeSpeechInputGateway(),
        onGenerateRoute: (settings) {
          expect(settings.name, '/join-room');
          expect(settings.arguments, 'room_mobile');
          return MaterialPageRoute<void>(
            builder: (_) => const Scaffold(body: Text('Yêu cầu vào phòng')),
          );
        },
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('room_mobile', findRichText: true));
    await tester.pumpAndSettle();
    expect(find.text('Yêu cầu vào phòng'), findsOneWidget);
  });

  testWidgets('scrolling read history does not show a new-message badge', (
    tester,
  ) async {
    final repo = _FakeChatRepository(
      messages: [
        for (var i = 0; i < 24; i++)
          ChatMessage('read_$i', 'uid_peer', 'Tin đã đọc $i', i + 1),
      ],
    );
    addTearDown(repo.close);
    await tester.pumpWidget(_buildChatTestApp(repo, _FakeSpeechInputGateway()));
    await tester.pumpAndSettle();
    final list = find.byType(ListView);
    final scroll = tester.state<ScrollableState>(
      find.descendant(of: list, matching: find.byType(Scrollable)),
    );
    await tester.drag(list, const Offset(0, 300));
    await tester.pumpAndSettle();
    expect(scroll.position.pixels, greaterThan(0));
    expect(find.text('Tin mới'), findsNothing);
    expect(find.textContaining('tin chưa đọc'), findsNothing);
  });

  testWidgets(
    'quoted question in direct chat has a working follow button without the open caption',
    (tester) async {
      final repo = _FakeChatRepository(
        messages: const [
          ChatMessage('source', 'uid_me', 'Stack và queue', 1),
          ChatMessage(
            'question',
            'uid_peer',
            'Stack là gì?',
            2,
            kind: 'question',
            replyTo: 'source',
            anchor: QuestionAnchor.text(0, 5),
          ),
        ],
      );
      addTearDown(repo.close);
      await tester.pumpWidget(
        _buildChatTestApp(repo, _FakeSpeechInputGateway()),
      );
      await tester.pumpAndSettle();

      expect(find.text('Câu hỏi đang mở'), findsNothing);
      final follow = find.text('Mình cũng thắc mắc');
      expect(follow, findsOneWidget);
      await tester.ensureVisible(follow);
      await tester.tap(follow);
      await tester.pumpAndSettle();
      expect(repo.followWrites, [(_summary.id, 'question', true)]);
      expect(find.text('Đã theo dõi câu hỏi'), findsOneWidget);
      expect(find.text('Xem câu theo dõi'), findsOneWidget);

      ScaffoldMessenger.of(tester.element(find.byType(ChatScreen)))
          .removeCurrentSnackBar();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Đang theo dõi'));
      await tester.pumpAndSettle();
      expect(repo.followWrites.last, (_summary.id, 'question', false));
      expect(follow, findsOneWidget);
    },
  );

  testWidgets(
    'review cards use the latest accepted answer and can be flipped',
    (tester) async {
      final repo = _FakeChatRepository(
        messages: const [
          ChatMessage(
            'q',
            'uid_me',
            'Stack dùng nguyên tắc gì?',
            1,
            kind: 'question',
          ),
        ],
        studyData: {
          'interactions/${_summary.id}': {
            'q': {'answer': 'a'},
          },
          'messages/${_summary.id}/a': {
            'senderId': 'uid_peer',
            'content': 'Vào sau, ra trước.',
            'createdAt': 2,
            'replyTo': 'q',
          },
        },
      );
      addTearDown(repo.close);
      await tester.pumpWidget(
        _buildChatTestApp(repo, _FakeSpeechInputGateway()),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Công cụ hội thoại'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Thẻ tự ôn'),
        140,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(find.text('Thẻ tự ôn'));
      await tester.pumpAndSettle();
      expect(find.text('Lật xem đáp án'), findsOneWidget);
      await tester.tap(find.text('Lật xem đáp án'));
      await tester.pumpAndSettle();
      expect(find.text('Vào sau, ra trước.'), findsOneWidget);
      await tester.tap(find.text('Đã nhớ'));
      await tester.pumpAndSettle();
      expect(find.text('Hoàn thành lượt ôn'), findsOneWidget);
    },
  );

  group('Speech input domain helpers', () {
    test(
      'selectPreferredSpeechLocale prioritizes vi_VN, then vi*, then system',
      () {
        expect(
          selectPreferredSpeechLocale(const [
            SpeechLocaleInfo(localeId: 'en_US', name: 'English'),
            SpeechLocaleInfo(localeId: 'vi-VN', name: 'Vietnamese'),
          ], systemLocaleId: 'en_US'),
          'vi-VN',
        );
        expect(
          selectPreferredSpeechLocale(const [
            SpeechLocaleInfo(localeId: 'en_US', name: 'English'),
            SpeechLocaleInfo(localeId: 'vi', name: 'Vietnamese'),
          ], systemLocaleId: 'en_US'),
          'vi',
        );
        expect(
          selectPreferredSpeechLocale(const [
            SpeechLocaleInfo(localeId: 'ja_JP', name: 'Japanese'),
          ], systemLocaleId: 'en_GB'),
          'en_GB',
        );
        expect(selectPreferredSpeechLocale(const []), isNull);
      },
    );

    test('mergeSpeechIntoDraft preserves draft spacing and clamps to 500 without splitting clusters', () {
      expect(mergeSpeechIntoDraft('', '  xin chào ').text, 'xin chào');
      expect(
        mergeSpeechIntoDraft('Chào bạn', 'học nhóm').text,
        'Chào bạn học nhóm',
      );
      expect(
        mergeSpeechIntoDraft('Chào bạn ', 'học nhóm').text,
        'Chào bạn học nhóm',
      );
      expect(
        mergeSpeechIntoDraft('Chào bạn\n', 'học nhóm').text,
        'Chào bạn\nhọc nhóm',
      );
      expect(mergeSpeechIntoDraft('Giữ nguyên', '   ').text, 'Giữ nguyên');

      final emojiBase = 'a' * 499;
      final emojiMerged = mergeSpeechIntoDraft(emojiBase, '😀');
      expect(emojiMerged.truncated, isTrue);
      expect(emojiMerged.text.length, 499);

      final nfdBase = 'a' * 498;
      final nfdMerged = mergeSpeechIntoDraft(nfdBase, 'a\u0301');
      expect(nfdMerged.truncated, isTrue);
      expect(nfdMerged.text.length, 498);
    });
  });

  group('ChatScreen speech-to-text composer', () {
    testWidgets('notListening retains late final recognition result', (
      tester,
    ) async {
      final repo = _FakeChatRepository();
      final speech = _FakeSpeechInputGateway();
      addTearDown(repo.close);
      await tester.pumpWidget(_buildChatTestApp(repo, speech));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('chat_composer_mic_button')));
      await tester.pump();
      speech.emitStatus('notListening');
      await tester.pump();
      expect(find.text('Đang xử lý giọng nói…'), findsOneWidget);
      speech.emitResult('xin chào', isFinal: true);
      speech.emitStatus('done');
      await tester.pump();
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'xin chào',
      );
      expect(
        find.byKey(const ValueKey('chat_speech_status_bar')),
        findsNothing,
      );
    });

    testWidgets('manual stop waits for late final and blocks duplicate start', (
      tester,
    ) async {
      final repo = _FakeChatRepository();
      final speech = _FakeSpeechInputGateway()..emitDoneOnStop = false;
      addTearDown(repo.close);
      await tester.pumpWidget(_buildChatTestApp(repo, speech));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('chat_composer_mic_button')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('chat_speech_stop_button')));
      await tester.pump();
      expect(speech.stopCalls, 1);
      expect(find.text('Đang xử lý giọng nói…'), findsOneWidget);
      expect(
        tester
            .widget<IconButton>(
              find.byKey(const ValueKey('chat_composer_mic_button')),
            )
            .onPressed,
        isNull,
      );
      speech.emitResult('văn bản cuối', isFinal: true);
      await tester.pump();
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'văn bản cuối',
      );
      expect(
        find.byKey(const ValueKey('chat_speech_status_bar')),
        findsNothing,
      );
    });

    testWidgets('cancel ignores late result and previous session callback', (
      tester,
    ) async {
      final repo = _FakeChatRepository();
      final speech = _FakeSpeechInputGateway()..emitDoneOnStop = false;
      addTearDown(repo.close);
      await tester.pumpWidget(_buildChatTestApp(repo, speech));
      await tester.pump();
      await tester.enterText(find.byType(TextField), 'Nháp');
      await tester.tap(find.byKey(const ValueKey('chat_composer_mic_button')));
      await tester.pump();
      speech.emitResult('tạm');
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('chat_speech_cancel_button')));
      await tester.pump();
      speech.emitResult('muộn', isFinal: true);
      await tester.pump();
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'Nháp',
      );
      await tester.tap(find.byKey(const ValueKey('chat_composer_mic_button')));
      await tester.pump();
      speech.priorResult?.call(
        const SpeechInputUpdate(recognizedWords: 'cũ', isFinal: true),
      );
      speech.priorStatus?.call('done');
      speech.priorError?.call('error_network');
      await tester.pump();
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'Nháp',
      );
      expect(
        find.byKey(const ValueKey('chat_speech_status_bar')),
        findsOneWidget,
      );
    });

    testWidgets('send waits for final result and sends only once', (
      tester,
    ) async {
      final repo = _FakeChatRepository();
      final speech = _FakeSpeechInputGateway()..emitDoneOnStop = false;
      addTearDown(repo.close);
      await tester.pumpWidget(_buildChatTestApp(repo, speech));
      await tester.pump();
      await tester.enterText(find.byType(TextField), 'Nháp');
      await tester.tap(find.byKey(const ValueKey('chat_composer_mic_button')));
      await tester.pump();
      await tester.tap(find.byTooltip('Gửi tin nhắn'));
      await tester.pump();
      expect(repo.sentMessages, isEmpty);
      speech.emitResult('đã nói', isFinal: true);
      speech.emitStatus('done');
      await tester.pump();
      expect(repo.sentMessages, hasLength(1));
      expect(repo.sentMessages.single.content, 'Nháp đã nói');
    });

    testWidgets('cancel during pending send does not send restored draft', (
      tester,
    ) async {
      final repo = _FakeChatRepository();
      final speech = _FakeSpeechInputGateway()..emitDoneOnStop = false;
      addTearDown(repo.close);
      await tester.pumpWidget(_buildChatTestApp(repo, speech));
      await tester.pump();
      await tester.enterText(find.byType(TextField), 'Nháp');
      await tester.tap(find.byKey(const ValueKey('chat_composer_mic_button')));
      await tester.pump();
      await tester.tap(find.byTooltip('Gửi tin nhắn'));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('chat_speech_cancel_button')));
      await tester.pump();
      speech.emitResult('muộn', isFinal: true);
      await tester.pump();
      expect(repo.sentMessages, isEmpty);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'Nháp',
      );
    });

    testWidgets('background during initialization prevents late mic start', (
      tester,
    ) async {
      final repo = _FakeChatRepository();
      final speech = _FakeSpeechInputGateway()
        ..initializeGate = Completer<void>();
      addTearDown(repo.close);
      addTearDown(
        () => tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        ),
      );
      await tester.pumpWidget(_buildChatTestApp(repo, speech));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('chat_composer_mic_button')));
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      speech.initializeGate!.complete();
      await tester.pump();
      expect(speech.listenCalls, 0);
      expect(speech.cancelCalls, 1);
    });

    testWidgets('late final timeout allows retry and keeps partial draft', (
      tester,
    ) async {
      final repo = _FakeChatRepository();
      final speech = _FakeSpeechInputGateway()..emitDoneOnStop = false;
      addTearDown(repo.close);
      await tester.pumpWidget(_buildChatTestApp(repo, speech));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('chat_composer_mic_button')));
      await tester.pump();
      speech.emitResult('bản nháp một phần');
      speech.emitStatus('notListening');
      await tester.pump();
      await tester.pump(const Duration(seconds: 4));
      expect(
        find.byKey(const ValueKey('chat_speech_status_bar')),
        findsNothing,
      );
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'bản nháp một phần',
      );
      await tester.tap(find.byKey(const ValueKey('chat_composer_mic_button')));
      await tester.pump();
      expect(speech.listenCalls, 2);
    });

    testWidgets(
      'starts listening with vi_VN and renders cleanly at 320px width',
      (tester) async {
        tester.view.physicalSize = const Size(320, 640);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final repo = _FakeChatRepository();
        final speech = _FakeSpeechInputGateway();
        addTearDown(repo.close);

        await tester.pumpWidget(_buildChatTestApp(repo, speech));
        await tester.pump();

        await tester.tap(
          find.byKey(const ValueKey('chat_composer_mic_button')),
        );
        await tester.pump();

        expect(speech.initializeCalls, 1);
        expect(speech.listenCalls, 1);
        expect(speech.lastLocaleId, 'vi_VN');
        expect(
          find.byKey(const ValueKey('chat_speech_status_bar')),
          findsOneWidget,
        );
        expect(find.text('Đang nghe tiếng Việt…'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('chat_speech_cancel_button')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('chat_speech_stop_button')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'merges partial and final results into draft, enforces 500-char cap, and never auto-sends',
      (tester) async {
        final repo = _FakeChatRepository();
        final speech = _FakeSpeechInputGateway();
        addTearDown(repo.close);

        await tester.pumpWidget(_buildChatTestApp(repo, speech));
        await tester.pump();

        await tester.enterText(find.byType(TextField), 'Xin chào');
        await tester.tap(
          find.byKey(const ValueKey('chat_composer_mic_button')),
        );
        await tester.pump();

        speech.emitResult('nhóm');
        await tester.pump();
        var field = tester.widget<TextField>(find.byType(TextField));
        expect(field.controller!.text, 'Xin chào nhóm');

        speech.emitResult('nhóm học tập', isFinal: true);
        await tester.pump();
        field = tester.widget<TextField>(find.byType(TextField));
        expect(field.controller!.text, 'Xin chào nhóm học tập');

        speech.emitStatus('done');
        await tester.pump();
        expect(
          find.byKey(const ValueKey('chat_speech_status_bar')),
          findsNothing,
        );
        expect(field.controller!.text, 'Xin chào nhóm học tập');
        expect(repo.sentMessages, isEmpty);

        await tester.tap(
          find.byKey(const ValueKey('chat_composer_mic_button')),
        );
        await tester.pump();
        speech.emitResult('x' * 520, isFinal: true);
        await tester.pump();

        field = tester.widget<TextField>(find.byType(TextField));
        expect(field.controller!.text.length, 500);
        expect(
          find.text('Đang nghe · Đã đạt giới hạn 500 ký tự'),
          findsOneWidget,
        );
        expect(repo.sentMessages, isEmpty);

        await tester.tap(find.byTooltip('Gửi tin nhắn'));
        await tester.pump();
        expect(speech.stopCalls, 1);
        expect(repo.sentMessages, hasLength(1));
        expect(repo.sentMessages.single.content.length, 500);
      },
    );

    testWidgets(
      'cancel restores original draft while stop keeps dictated text',
      (tester) async {
        final repo = _FakeChatRepository();
        final speech = _FakeSpeechInputGateway();
        addTearDown(repo.close);

        await tester.pumpWidget(_buildChatTestApp(repo, speech));
        await tester.pump();

        await tester.enterText(find.byType(TextField), 'Bản nháp gốc');
        await tester.tap(
          find.byKey(const ValueKey('chat_composer_mic_button')),
        );
        await tester.pump();

        speech.emitResult('phần nói nhầm');
        await tester.pump();
        expect(
          tester.widget<TextField>(find.byType(TextField)).controller!.text,
          'Bản nháp gốc phần nói nhầm',
        );

        await tester.tap(
          find.byKey(const ValueKey('chat_speech_cancel_button')),
        );
        await tester.pump();
        expect(speech.cancelCalls, 1);
        expect(
          find.byKey(const ValueKey('chat_speech_status_bar')),
          findsNothing,
        );
        expect(
          tester.widget<TextField>(find.byType(TextField)).controller!.text,
          'Bản nháp gốc',
        );

        await tester.tap(
          find.byKey(const ValueKey('chat_composer_mic_button')),
        );
        await tester.pump();
        speech.emitResult('phần giữ lại', isFinal: true);
        await tester.pump();

        await tester.tap(find.byKey(const ValueKey('chat_speech_stop_button')));
        await tester.pump();
        expect(speech.stopCalls, 1);
        expect(
          find.byKey(const ValueKey('chat_speech_status_bar')),
          findsNothing,
        );
        expect(
          tester.widget<TextField>(find.byType(TextField)).controller!.text,
          'Bản nháp gốc phần giữ lại',
        );
        expect(repo.sentMessages, isEmpty);
      },
    );

    testWidgets(
      'shows friendly error when unavailable and disposes speech gateway on exit',
      (tester) async {
        final repo = _FakeChatRepository();
        final unavailableSpeech = _FakeSpeechInputGateway(available: false);
        addTearDown(repo.close);

        await tester.pumpWidget(_buildChatTestApp(repo, unavailableSpeech));
        await tester.pump();

        await tester.enterText(find.byType(TextField), 'Nháp an toàn');
        await tester.tap(
          find.byKey(const ValueKey('chat_composer_mic_button')),
        );
        await tester.pump();

        expect(
          find.text(
            'Thiết bị không hỗ trợ nhập giọng nói hoặc chưa cấp quyền micro.',
          ),
          findsOneWidget,
        );
        expect(
          tester.widget<TextField>(find.byType(TextField)).controller!.text,
          'Nháp an toàn',
        );

        final activeSpeech = _FakeSpeechInputGateway();
        await tester.pumpWidget(_buildChatTestApp(repo, activeSpeech));
        await tester.pump();

        expect(unavailableSpeech.disposeCalls, 1);
        await tester.tap(
          find.byKey(const ValueKey('chat_composer_mic_button')),
        );
        await tester.pump();
        activeSpeech.emitError('error_permission');
        await tester.pump();
        expect(
          find.text('Chưa cấp quyền micro để nhập bằng giọng nói.'),
          findsOneWidget,
        );

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
        expect(activeSpeech.disposeCalls, 1);
        expect(tester.takeException(), isNull);
      },
    );

    test('mergeSpeechIntoDraft inserts at start, middle, and selection replacement with accurate cursor', () {
      final atStart = mergeSpeechIntoDraft(
        'nhóm học',
        'Chào',
        insertStart: 0,
        insertEnd: 0,
      );
      expect(atStart.text, 'Chào nhóm học');
      expect(atStart.cursorOffset, 4);

      final inMiddle = mergeSpeechIntoDraft(
        'Hôm nay kiểm tra',
        'chúng ta',
        insertStart: 8,
        insertEnd: 8,
      );
      expect(inMiddle.text, 'Hôm nay chúng ta kiểm tra');
      expect(inMiddle.cursorOffset, 16);

      final replaced = mergeSpeechIntoDraft(
        'Hôm nay học toán',
        'vật lý',
        insertStart: 12,
        insertEnd: 16,
      );
      expect(replaced.text, 'Hôm nay học vật lý');
      expect(replaced.cursorOffset, 18);
    });

    testWidgets(
      'dictates at arbitrary cursor position in composer instead of always appending at end',
      (tester) async {
        final repo = _FakeChatRepository();
        final speech = _FakeSpeechInputGateway();
        addTearDown(repo.close);

        await tester.pumpWidget(_buildChatTestApp(repo, speech));
        await tester.pump();

        await tester.enterText(find.byType(TextField), 'Hôm nay kiểm tra');
        final controller = tester
            .widget<TextField>(find.byType(TextField))
            .controller!;
        controller.selection = const TextSelection.collapsed(offset: 8);

        await tester.tap(
          find.byKey(const ValueKey('chat_composer_mic_button')),
        );
        await tester.pump();

        speech.emitResult('chúng ta', isFinal: true);
        await tester.pump();

        expect(controller.text, 'Hôm nay chúng ta kiểm tra');
        expect(controller.selection.baseOffset, 16);
      },
    );
  });
}

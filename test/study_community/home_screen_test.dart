import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:study_chat_app/features/study_community/study_community.dart';

void main() {
  testWidgets('shows recent conversations without duplicating the room list', (
    tester,
  ) async {
    final repository = createPreviewRoomRepository();
    addTearDown(repository.dispose);

    final openedConversations = <String>[];
    final conversations = [
      RecentConversationSummary(
        conversationId: 'room_preview_mobile',
        title: 'Nhóm Mobile Flutter',
        lastMessage: 'Nhớ nộp bài thực hành thứ Sáu nhé',
        isGroup: true,
        updatedAt: DateTime.utc(2026, 11, 24, 10),
      ),
      RecentConversationSummary(
        conversationId: 'dm_linh_tv3',
        title: 'Nguyễn Khánh Linh',
        lastMessage: 'Chiều nay học nhóm lúc 2h nha',
        isGroup: false,
        updatedAt: DateTime.utc(2026, 11, 24, 9),
        avatarId: 'avatar_linh',
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          repository: repository,
          currentUserId: tv3PreviewUserId,
          recentConversations: conversations,
          onOpenConversation: (summary) async {
            openedConversations.add(summary.conversationId);
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Cộng đồng'), findsOneWidget);
    expect(find.byType(StudyRoomCard), findsNothing);
    await tester.scrollUntilVisible(find.text('Nguyễn Khánh Linh'), 200);
    await tester.ensureVisible(find.text('Nguyễn Khánh Linh'));
    await tester.pumpAndSettle();
    expect(find.text('Hội thoại gần đây'), findsOneWidget);
    expect(find.text('Nhóm Mobile Flutter'), findsOneWidget);
    expect(find.text('Nguyễn Khánh Linh'), findsOneWidget);
    expect(find.text('Nhóm'), findsOneWidget);

    await tester.tap(find.text('Nguyễn Khánh Linh'));
    await tester.pumpAndSettle();
    expect(openedConversations, ['dm_linh_tv3']);
  });

  testWidgets('Home search and shortcuts call their destination handlers', (
    tester,
  ) async {
    final repository = createPreviewRoomRepository();
    addTearDown(repository.dispose);
    final opened = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          repository: repository,
          currentUserId: tv3PreviewUserId,
          onSearch: () => opened.add('search'),
          onNavigateToRooms: () => opened.add('rooms'),
          onNavigateToChats: () => opened.add('chats'),
        ),
      ),
    );
    for (final label in [
      'Tìm bạn, hội thoại hoặc cộng đồng',
      'Cộng đồng',
      'Tin nhắn',
      'Xem tất cả',
    ]) {
      await tester.tap(find.text(label));
    }
    expect(opened, ['search', 'rooms', 'chats', 'chats']);
  });

  testWidgets(
    'fits narrow Android viewport with scaled text and long content',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final repository = RoomRepository(
        profiles: const {
          'long_uid': UserProfile(
            uid: 'long_uid',
            displayName: 'Nguyễn Minh Hiếu Sinh Viên Tên Rất Dài',
            avatarId: 'avatar_tv3',
          ),
        },
        initialRooms: [
          StudyRoom(
            roomId: 'room_long',
            roomName: 'Phòng học có tên rất dài để kiểm tra tràn màn hình ' * 2,
            subject: 'Lập trình di động nâng cao với Flutter',
            description: 'Mô tả dài',
            ownerId: 'long_uid',
            createdAt: DateTime.utc(2026, 11, 20),
          ),
        ],
        initialMembers: const {
          'room_long': [RoomMember(uid: 'long_uid', role: RoomRole.owner)],
        },
      );
      addTearDown(repository.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(1.5)),
            child: HomeScreen(
              repository: repository,
              currentUserId: 'long_uid',
              recentConversations: [
                RecentConversationSummary(
                  conversationId: 'c1',
                  title: 'Hội thoại có tiêu đề rất dài cho màn hình hẹp',
                  lastMessage:
                      'Tin nhắn gần nhất cũng dài không kém để thử tràn',
                  isGroup: true,
                  updatedAt: DateTime.utc(2026, 11, 24),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('keeps previous banner bytes without rendering them on Home', (
    tester,
  ) async {
    final store = HomeBannerStore.instance;
    store.clearMemoryCache();
    addTearDown(store.clearMemoryCache);
    SharedPreferences.setMockInitialValues({});
    final repository = createPreviewRoomRepository();
    addTearDown(repository.dispose);
    final previous = Uint8List.fromList([1, 2, 3]);
    await store.save(tv3PreviewUserId, previous);
    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          repository: repository,
          currentUserId: tv3PreviewUserId,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.byWidgetPredicate((w) => w is Image && w.image is MemoryImage),
      findsNothing,
    );
    expect(store.peek(tv3PreviewUserId), previous);
  });
}

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:study_chat_app/features/study_community/study_community.dart';

void main() {
  testWidgets(
    'shows joined classroom cards first and recent conversations below',
    (tester) async {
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
            currentUserProfile: const UserProfile(
              uid: tv3PreviewUserId,
              displayName: 'Bạn (TV3)',
              avatarId: 'avatar_tv3',
            ),
            recentConversations: conversations,
            onOpenConversation: (summary) async {
              openedConversations.add(summary.conversationId);
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Chào Bạn (TV3)'), findsOneWidget);
      expect(find.text('Lớp của bạn'), findsOneWidget);
      expect(find.text('Mobile'), findsOneWidget);
      expect(find.text('Ôn tập Cơ sở dữ liệu'), findsOneWidget);
      expect(find.text('Frontend căn bản'), findsNothing);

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
    },
  );

  testWidgets(
    'shows empty state when no joined rooms and updates live on join/leave',
    (tester) async {
      final repository = RoomRepository(
        profiles: const {
          'owner_uid': UserProfile(uid: 'owner_uid', displayName: 'Chủ phòng'),
          'student_uid': UserProfile(
            uid: 'student_uid',
            displayName: 'Sinh viên A',
          ),
        },
        initialRooms: [
          StudyRoom(
            roomId: 'room_1',
            roomName: 'Cấu trúc dữ liệu',
            subject: 'DSA',
            description: 'Ôn thuật toán',
            ownerId: 'owner_uid',
            createdAt: DateTime.utc(2026, 11, 20),
          ),
        ],
        initialMembers: const {
          'room_1': [RoomMember(uid: 'owner_uid', role: RoomRole.owner)],
        },
      );
      addTearDown(repository.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: HomeScreen(
            repository: repository,
            currentUserId: 'student_uid',
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Bạn chưa tham gia phòng học nào'), findsOneWidget);
      expect(
        find.widgetWithText(FilledButton, 'Khám phá phòng'),
        findsOneWidget,
      );
      expect(find.text('Chưa có hội thoại gần đây.'), findsOneWidget);

      await repository.joinRoom('room_1', currentUserId: 'student_uid');
      await tester.pumpAndSettle();
      expect(find.text('Bạn chưa tham gia phòng học nào'), findsOneWidget);
      await repository.approveJoinRequest(
        'room_1',
        'student_uid',
        currentUserId: 'owner_uid',
      );
      await tester.pumpAndSettle();

      expect(find.text('Bạn chưa tham gia phòng học nào'), findsNothing);
      expect(find.text('Cấu trúc dữ liệu'), findsOneWidget);
      expect(find.text('Chủ phòng: Chủ phòng'), findsOneWidget);

      await repository.leaveRoom('room_1', currentUserId: 'student_uid');
      await tester.pumpAndSettle();

      expect(find.text('Bạn chưa tham gia phòng học nào'), findsOneWidget);
    },
  );

  testWidgets('handles loading, error, and retry states', (tester) async {
    var attempts = 0;
    final completer = Completer<void>();
    final repository = RoomRepository(
      initialRooms: [
        StudyRoom(
          roomId: 'room_1',
          roomName: 'Mobile',
          subject: 'Flutter',
          description: 'Mô tả',
          ownerId: 'owner_uid',
          createdAt: DateTime.utc(2026, 11, 20),
        ),
      ],
      onLoad: () async {
        attempts++;
        if (attempts == 1) {
          await completer.future;
          throw Exception('network error');
        }
      },
    );
    addTearDown(repository.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(repository: repository, currentUserId: 'owner_uid'),
      ),
    );
    expect(find.text('Đang tải trang chủ...'), findsOneWidget);

    completer.complete();
    await tester.pumpAndSettle();
    expect(find.text('Không thể tải dữ liệu trang chủ.'), findsOneWidget);

    await tester.tap(find.text('Thử lại'));
    await tester.pumpAndSettle();
    expect(find.text('Mobile'), findsOneWidget);
    expect(attempts, 2);
  });

  testWidgets(
    'quick navigation callbacks work and opening a room navigates to RoomDetailScreen',
    (tester) async {
      final repository = createPreviewRoomRepository();
      addTearDown(repository.dispose);
      final tapped = <String>[];

      await tester.pumpWidget(
        MaterialApp(
          home: HomeScreen(
            repository: repository,
            currentUserId: tv3PreviewUserId,
            onNavigateToRooms: () => tapped.add('rooms'),
            onNavigateToChats: () => tapped.add('chats'),
            onNavigateToContacts: () => tapped.add('contacts'),
            onNavigateToProfile: () => tapped.add('profile'),
            onNavigateToSettings: () => tapped.add('settings'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Khám phá phòng học'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Khám phá phòng học'));
      await tester.ensureVisible(find.text('Xem tất cả').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Xem tất cả').last);
      await tester.tap(find.byTooltip('Cài đặt'));
      await tester.pumpAndSettle();

      expect(tapped, ['rooms', 'chats', 'settings']);

      await tester.ensureVisible(find.text('Mobile'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mobile'));
      await tester.pumpAndSettle();
      expect(find.byType(RoomDetailScreen), findsOneWidget);
    },
  );

  testWidgets('corner decoration keeps settings tappable in light and dark', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repository = createPreviewRoomRepository();
    addTearDown(repository.dispose);

    for (final brightness in [Brightness.light, Brightness.dark]) {
      var opened = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(brightness: brightness),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(1.5)),
            child: child!,
          ),
          home: HomeScreen(
            repository: repository,
            currentUserId: tv3PreviewUserId,
            onNavigateToSettings: () => opened++,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Trang chủ'), findsOneWidget);
      expect(tester.takeException(), isNull);
      final settings = find.byTooltip('Cài đặt');
      expect(settings, findsOneWidget);
      expect(tester.getSize(settings).width, greaterThanOrEqualTo(48));
      await tester.tap(settings);
      await tester.pumpAndSettle();
      expect(opened, 1);
      expect(tester.takeException(), isNull);
    }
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

  testWidgets('renders joined class cards without a KPI dashboard', (
    tester,
  ) async {
    final repository = createPreviewRoomRepository();
    addTearDown(repository.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          repository: repository,
          currentUserId: tv3PreviewUserId,
          recentConversations: [
            RecentConversationSummary(
              conversationId: 'room_preview_mobile',
              title: 'Mobile Flutter',
              lastMessage: 'Học nhóm tối nay',
              isGroup: true,
              updatedAt: DateTime.utc(2026, 12, 3),
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Lớp của bạn'), findsOneWidget);
    expect(find.text('Tổng phòng'), findsNothing);
    expect(find.byType(StudyRoomCard), findsNWidgets(2));
  });

  testWidgets(
    'renders custom home greeting background photo from HomeBannerStore without edit button',
    (tester) async {
      HomeBannerStore.instance.clearMemoryCache();
      SharedPreferences.setMockInitialValues({});
      final repository = createPreviewRoomRepository();
      addTearDown(repository.dispose);

      final pngBytes = Uint8List.fromList(
        base64Decode(
          'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+a1Z8AAAAASUVORK5CYII=',
        ),
      );

      await HomeBannerStore.instance.save(tv3PreviewUserId, pngBytes);

      await tester.pumpWidget(
        MaterialApp(
          home: HomeScreen(
            repository: repository,
            currentUserId: tv3PreviewUserId,
          ),
        ),
      );
      await tester.pumpAndSettle();

      Finder memoryBanner() =>
          find.byWidgetPredicate((w) => w is Image && w.image is MemoryImage);

      expect(find.byTooltip('Đổi ảnh nền'), findsNothing);
      expect(memoryBanner(), findsOneWidget);

      await HomeBannerStore.instance.save(tv3PreviewUserId, null);
      await tester.pumpAndSettle();

      expect(memoryBanner(), findsNothing);
    },
  );
}

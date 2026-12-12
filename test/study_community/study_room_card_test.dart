import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:study_chat_app/features/study_community/study_community.dart';

void main() {
  final room = StudyRoom(
    roomId: 'mobile',
    roomName: 'Lập trình ứng dụng Mobile',
    subject: 'Flutter',
    description: 'Bài học',
    ownerId: 'owner',
    createdAt: DateTime.utc(2026, 11, 20),
  );

  testWidgets('room body opens overview and discussion action stays separate', (
    tester,
  ) async {
    final repository = RoomRepository(
      initialRooms: [room],
      initialMembers: const {
        'mobile': [RoomMember(uid: 'owner', role: RoomRole.owner)],
      },
      profiles: const {
        'owner': UserProfile(uid: 'owner', displayName: 'Nguyễn Minh'),
      },
    );
    addTearDown(repository.dispose);
    var overview = 0;
    var discussion = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StudyRoomCard(
            room: room,
            repository: repository,
            currentUserId: 'owner',
            onOpenOverview: () => overview++,
            onOpenDiscussion: ({required roomId, required type}) async {
              expect(roomId, 'mobile');
              expect(type, 'group');
              discussion++;
            },
          ),
        ),
      ),
    );
    await tester.tap(find.text('Lập trình ứng dụng Mobile'));
    expect(overview, 1);
    await tester.tap(find.text('Thảo luận'));
    await tester.pump();
    expect(discussion, 1);
    expect(overview, 1);
    expect(find.text('Chủ phòng: Nguyễn Minh'), findsOneWidget);
  });

  testWidgets('non-members have no shortcut into private discussion', (
    tester,
  ) async {
    final repository = RoomRepository(initialRooms: [room]);
    addTearDown(repository.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StudyRoomCard(
            room: room,
            repository: repository,
            currentUserId: 'visitor',
            onOpenOverview: () {},
            onOpenDiscussion: ({required roomId, required type}) async {},
          ),
        ),
      ),
    );
    expect(find.text('Thảo luận'), findsNothing);
  });
}

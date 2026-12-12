import 'package:flutter_test/flutter_test.dart';
import 'package:study_chat_app/features/study_community/study_community.dart';

void main() {
  late RoomRepository repository;
  late StudyRoom room;
  setUp(() {
    repository = RoomRepository();
    room = repository.createRoom(
      roomName: 'Mobile',
      subject: '',
      description: '',
      ownerId: 'owner',
    );
  });
  tearDown(() => repository.dispose());

  test(
    'owner join preserves role and discussion requires current membership',
    () async {
      await repository.joinRoom(room.roomId, currentUserId: 'owner');
      expect(repository.memberOf(room.roomId, 'owner')?.role, RoomRole.owner);
      expect(repository.memberCountOf(room.roomId), 1);
      expect(
        () =>
            repository.requireMembership(room.roomId, currentUserId: 'member'),
        throwsA(isA<RoomMembershipException>()),
      );
      await repository.joinRoom(room.roomId, currentUserId: 'member');
      await repository.approveJoinRequest(
        room.roomId,
        'member',
        currentUserId: 'owner',
      );
      repository.requireMembership(room.roomId, currentUserId: 'member');
      await repository.leaveRoom(room.roomId, currentUserId: 'member');
      expect(
        () =>
            repository.requireMembership(room.roomId, currentUserId: 'member'),
        throwsA(isA<RoomMembershipException>()),
      );
    },
  );

  test(
    'join and leave are idempotent, preserve other UIDs and notify',
    () async {
      var changes = 0;
      repository.addListener(() => changes++);
      await Future.wait(
        List.generate(
          4,
          (_) => repository.joinRoom(room.roomId, currentUserId: 'member'),
        ),
      );
      expect(repository.memberCountOf(room.roomId), 1);
      expect(repository.hasJoinRequest(room.roomId, 'member'), isTrue);
      expect(changes, 1);
      await repository.approveJoinRequest(
        room.roomId,
        'member',
        currentUserId: 'owner',
      );
      expect(repository.memberOf(room.roomId, 'member')?.role, RoomRole.member);
      await Future.wait(
        List.generate(
          4,
          (_) => repository.leaveRoom(room.roomId, currentUserId: 'member'),
        ),
      );
      expect(repository.memberCountOf(room.roomId), 1);
      expect(repository.memberOf(room.roomId, 'member'), isNull);
      expect(repository.memberOf(room.roomId, 'owner')?.role, RoomRole.owner);
      expect(changes, 3);
    },
  );

  test('self join remains pending until owner approves, then leave needs approval again', () async {
    await repository.joinRoom(room.roomId, currentUserId: 'member');
    expect(repository.memberOf(room.roomId, 'member'), isNull);
    expect(repository.hasJoinRequest(room.roomId, 'member'), isTrue);
    expect(
      () => repository.requireMembership(room.roomId, currentUserId: 'member'),
      throwsA(isA<RoomMembershipException>()),
    );
    await repository.approveJoinRequest(
      room.roomId,
      'member',
      currentUserId: 'owner',
    );
    expect(repository.hasJoinRequest(room.roomId, 'member'), isFalse);
    expect(repository.memberOf(room.roomId, 'member')?.role, RoomRole.member);
    await repository.leaveRoom(room.roomId, currentUserId: 'member');
    await repository.joinRoom(room.roomId, currentUserId: 'member');
    expect(repository.hasJoinRequest(room.roomId, 'member'), isTrue);
    expect(repository.memberOf(room.roomId, 'member'), isNull);
  });

  test(
    'member invitation needs approval but owner invitation admits directly',
    () async {
      await repository.joinRoom(room.roomId, currentUserId: 'member');
      await repository.approveJoinRequest(
        room.roomId,
        'member',
        currentUserId: 'owner',
      );
      await repository.inviteToRoom(
        room.roomId,
        'friend',
        currentUserId: 'member',
      );
      await repository.acceptRoomInvitation(
        room.roomId,
        currentUserId: 'friend',
      );
      expect(repository.memberOf(room.roomId, 'friend'), isNull);
      expect(repository.hasJoinRequest(room.roomId, 'friend'), isTrue);
      await repository.rejectJoinRequest(
        room.roomId,
        'friend',
        currentUserId: 'owner',
      );
      await repository.inviteToRoom(
        room.roomId,
        'friend',
        currentUserId: 'owner',
      );
      await repository.acceptRoomInvitation(
        room.roomId,
        currentUserId: 'friend',
      );
      expect(repository.memberOf(room.roomId, 'friend')?.role, RoomRole.member);
      expect(repository.invitationOf(room.roomId, 'friend'), isNull);
    },
  );

  test(
    'owner invitation supersedes pending self-request atomically in preview',
    () async {
      await repository.joinRoom(room.roomId, currentUserId: 'member');
      await repository.inviteToRoom(
        room.roomId,
        'member',
        currentUserId: 'owner',
      );
      expect(repository.hasJoinRequest(room.roomId, 'member'), isTrue);
      await repository.acceptRoomInvitation(
        room.roomId,
        currentUserId: 'member',
      );
      expect(repository.memberOf(room.roomId, 'member'), isNotNull);
      expect(repository.hasJoinRequest(room.roomId, 'member'), isFalse);
    },
  );

  test(
    'pending requester declines member invitation without losing request',
    () async {
      await repository.joinRoom(room.roomId, currentUserId: 'inviter');
      await repository.approveJoinRequest(
        room.roomId,
        'inviter',
        currentUserId: 'owner',
      );
      await repository.joinRoom(room.roomId, currentUserId: 'member');
      await repository.inviteToRoom(
        room.roomId,
        'member',
        currentUserId: 'inviter',
      );
      await expectLater(
        repository.acceptRoomInvitation(room.roomId, currentUserId: 'member'),
        throwsA(isA<RoomMembershipException>()),
      );
      await repository.declineRoomInvitation(
        room.roomId,
        currentUserId: 'member',
      );
      expect(repository.hasJoinRequest(room.roomId, 'member'), isTrue);
      expect(repository.invitationOf(room.roomId, 'member'), isNull);
      expect(repository.memberOf(room.roomId, 'member'), isNull);
    },
  );

  test('only owner reviews requests and requester can cancel', () async {
    await repository.joinRoom(room.roomId, currentUserId: 'member');
    await expectLater(
      repository.approveJoinRequest(
        room.roomId,
        'member',
        currentUserId: 'stranger',
      ),
      throwsA(isA<RoomMembershipException>()),
    );
    await repository.cancelJoinRequest(room.roomId, currentUserId: 'member');
    expect(repository.hasJoinRequest(room.roomId, 'member'), isFalse);
  });

  test('owner cannot leave, even with a missing membership record', () async {
    await expectLater(
      repository.leaveRoom(room.roomId, currentUserId: 'owner'),
      throwsA(isA<RoomMembershipException>()),
    );
    final incomplete = RoomRepository(initialRooms: [room]);
    addTearDown(incomplete.dispose);
    await expectLater(
      incomplete.leaveRoom(room.roomId, currentUserId: 'owner'),
      throwsA(isA<RoomMembershipException>()),
    );
    expect(repository.memberCountOf(room.roomId), 1);
  });

  test('missing rooms and blank UIDs fail without mutation', () async {
    await expectLater(
      repository.joinRoom('missing', currentUserId: 'member'),
      throwsA(isA<RoomMembershipException>()),
    );
    await expectLater(
      repository.leaveRoom('missing', currentUserId: 'member'),
      throwsA(isA<RoomMembershipException>()),
    );
    await expectLater(
      repository.joinRoom(room.roomId, currentUserId: ' '),
      throwsA(isA<RoomMembershipException>()),
    );
    expect(repository.memberCountOf(room.roomId), 1);
  });
}

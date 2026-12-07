import 'package:firebase_database/firebase_database.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:study_chat_app/features/realtime_chat/data/chat_repository.dart';

void main() {
  test('private directory merges own membership and invitations only', () {
    expect(
      visibleRoomIds(
        {'room_member': true, 'room_shared': true, 'room_false': false},
        {'room_invite': true, 'room_shared': true},
      ),
      {'room_member', 'room_shared', 'room_invite'},
    );
  });
  test('owner creation writes room, canonical owner and index atomically', () {
    expect(roomCreationUpdates('room_math', 'Math', 'owner'), {
      'rooms/room_math': {
        'roomId': 'room_math',
        'roomName': 'Math',
        'ownerId': 'owner',
        'subject': 'Math',
        'description': '',
        'createdAt': ServerValue.timestamp,
      },
      'roomMembers/room_math/owner': {'uid': 'owner', 'role': 'owner'},
      'userRoomMemberships/owner/room_math': true,
    });
  });

  test('decline and leave consume canonical record and index together', () {
    expect(roomInvitationDecline('room_math', 'student'), {
      'roomInvitations/room_math/student': null,
      'userRoomInvitations/student/room_math': null,
    });
    expect(roomLeaveUpdates('room_math', 'student'), {
      'roomMembers/room_math/student': null,
      'userRoomMemberships/student/room_math': null,
    });
  });

  test('self-join creates only a pending request with server time', () {
    expect(roomJoinRequest('student'), {
      'uid': 'student',
      'createdAt': ServerValue.timestamp,
    });
  });

  test('friend selection creates invitations, never member grants', () {
    final updates = roomInvitationUpdates('room_math', 'inviter', {'a', 'b'});
    expect(updates.keys, {
      'roomInvitations/room_math/a',
      'roomInvitations/room_math/b',
      'userRoomInvitations/a/room_math',
      'userRoomInvitations/b/room_math',
    });
    expect(updates['userRoomInvitations/a/room_math'], true);
    expect(updates['roomInvitations/room_math/a'], {
      'inviterId': 'inviter',
      'createdAt': ServerValue.timestamp,
    });
  });

  test(
    'owner invite acceptance always clears pending request and grants member',
    () {
      expect(
        roomInvitationAcceptance('room_math', 'student', ownerInvite: true),
        {
          'roomInvitations/room_math/student': null,
          'userRoomInvitations/student/room_math': null,
          'userRoomMemberships/student/room_math': true,
          'roomJoinRequests/room_math/student': null,
          'roomMembers/room_math/student': {'uid': 'student', 'role': 'member'},
        },
      );
    },
  );

  test(
    'member invite acceptance atomically consumes invite into pending request',
    () {
      expect(
        roomInvitationAcceptance('room_math', 'student', ownerInvite: false),
        {
          'roomInvitations/room_math/student': null,
          'userRoomInvitations/student/room_math': null,
          'roomJoinRequests/room_math/student': {
            'uid': 'student',
            'createdAt': ServerValue.timestamp,
          },
        },
      );
    },
  );

  test('owner approval atomically consumes request and grants member', () {
    expect(roomRequestApproval('room_math', 'student'), {
      'roomJoinRequests/room_math/student': null,
      'roomMembers/room_math/student': {'uid': 'student', 'role': 'member'},
      'userRoomMemberships/student/room_math': true,
    });
  });
}

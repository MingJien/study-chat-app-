import 'package:flutter_test/flutter_test.dart';
import 'package:study_chat_app/features/study_community/study_community.dart';

void main() {
  group('RTDB snapshot parsers', () {
    test('parses valid StudyRoom and normalizes optional/untyped fields', () {
      final room = parseStudyRoomMap('room_abc', <Object?, Object?>{
        'roomName': '  Giải tích 1  ',
        'subject': 'Toán',
        'ownerId': 'uid_1',
        'createdAt': 1764000000000.0,
      });

      expect(room, isNotNull);
      expect(room!.roomId, 'room_abc');
      expect(room.roomName, 'Giải tích 1');
      expect(room.description, '');
      expect(
        room.createdAt,
        DateTime.fromMillisecondsSinceEpoch(1764000000000, isUtc: true),
      );
    });

    test('falls back to epoch 0 when server timestamp placeholder is unresolved and skips invalid rooms', () {
      final pending = parseStudyRoomMap('room_pending', <Object?, Object?>{
        'roomName': 'Mobile',
        'subject': '',
        'ownerId': 'uid_1',
        'createdAt': kServerTimestampPlaceholder,
      });
      expect(
        pending?.createdAt,
        DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      );

      expect(
        parseStudyRoomMap('room_bad', {'roomName': '   ', 'ownerId': 'u'}),
        isNull,
      );
      expect(
        parseStudyRoomMap('room_bad_owner', {
          'roomName': 'Valid',
          'ownerId': '   ',
        }),
        isNull,
      );
      expect(parseStudyRoomMap('room_bad2', 'not_a_map'), isNull);
    });

    test('parses RoomMember, RoomNotice, and UserProfile safely', () {
      final owner = parseRoomMemberMap('uid_1', <Object?, Object?>{
        'role': 'owner',
      });
      final member = parseRoomMemberMap('uid_2', <Object?, Object?>{
        'uid': 'uid_2',
        'role': 'member',
      });
      expect(owner?.uid, 'uid_1');
      expect(owner?.role, RoomRole.owner);
      expect(member?.uid, 'uid_2');
      expect(member?.role, RoomRole.member);
      expect(parseRoomMemberMap('uid_3', {'role': 'invalid'}), isNull);

      final notice = parseRoomNoticeMap('room_1', <Object?, Object?>{
        'content': 'Họp nhóm 20h',
        'updatedBy': 'uid_1',
        'updatedAt': 1764000050000,
      });
      expect(notice?.roomId, 'room_1');
      expect(notice?.content, 'Họp nhóm 20h');
      expect(parseRoomNoticeMap('room_1', null), isNull);
      expect(
        parseRoomNoticeMap('room_1', {'content': '   ', 'updatedBy': 'uid_1'}),
        isNull,
      );

      final profile = parseUserProfileMap('uid_1', <Object?, Object?>{
        'displayName': 'Minh An',
      });
      expect(profile?.uid, 'uid_1');
      expect(profile?.displayName, 'Minh An');
      expect(profile?.avatarId, UserProfile.defaultAvatarId);
    });
  });
}

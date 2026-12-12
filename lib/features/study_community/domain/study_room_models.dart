enum RoomRole { owner, member }

enum RoomsLoadStatus { idle, loading, loaded, error }

class RoomMembershipException implements Exception {
  const RoomMembershipException(this.message);
  final String message;
}

class UserProfile {
  static const String defaultAvatarId = 'avatar_default';

  const UserProfile({
    required this.uid,
    required this.displayName,
    this.avatarId = defaultAvatarId,
  });

  final String uid;
  final String displayName;
  final String avatarId;
}

class StudyRoom {
  const StudyRoom({
    required this.roomId,
    required this.roomName,
    required this.subject,
    required this.description,
    required this.ownerId,
    required this.createdAt,
  });

  final String roomId;
  final String roomName;
  final String subject;
  final String description;
  final String ownerId;
  final DateTime createdAt;
}

class RoomMember {
  const RoomMember({required this.uid, required this.role});

  final String uid;
  final RoomRole role;
}

class RoomJoinRequest {
  const RoomJoinRequest({required this.uid, required this.createdAt});
  final String uid;
  final DateTime createdAt;
}

class RoomInvitation {
  const RoomInvitation({required this.inviterId, required this.createdAt});
  final String inviterId;
  final DateTime createdAt;
}

/// TV2 supplies ChatScreen navigation. Firebase read/write rules still need
/// integration verification with TV2; this callback is only a UI entry guard.
typedef OpenRoomDiscussion = Future<void> Function({
  required String roomId,
  required String type,
});

/// TV1 supplies ProfileScreen navigation by UID.
typedef OpenUserProfile = Future<void> Function({required String uid});

/// TV2 supplies direct chat navigation via openDirectConversation(peerUid).
typedef OpenDirectMessage = Future<void> Function({required String peerUid});

class RoomNoticeException implements Exception {
  const RoomNoticeException(this.message);
  final String message;
}

class RoomNotice {
  static const int maxContentLength = 300;

  const RoomNotice({
    required this.roomId,
    required this.content,
    required this.updatedBy,
    required this.updatedAt,
  });

  final String roomId;
  final String content;
  final String updatedBy;
  final DateTime updatedAt;
}

class RecentConversationSummary {
  const RecentConversationSummary({
    required this.conversationId,
    required this.title,
    required this.lastMessage,
    required this.isGroup,
    required this.updatedAt,
    this.avatarId = UserProfile.defaultAvatarId,
    this.peerUid,
    this.online = false,
    this.unreadCount = 0,
  });

  final String conversationId;
  final String title;
  final String lastMessage;
  final bool isGroup;
  final DateTime updatedAt;
  final String avatarId;
  final String? peerUid;
  final bool online;
  final int unreadCount;
}

typedef OpenConversationSummary = Future<void> Function(
  RecentConversationSummary conversation,
);

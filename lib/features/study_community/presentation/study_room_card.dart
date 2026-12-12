import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../data/room_repository.dart';
import '../domain/study_room_models.dart';
import 'member_avatar.dart';
import 'study_room_visuals.dart';

/// A classroom card. The card opens its overview; the separate action opens
/// the existing single group discussion only for a current member.
class StudyRoomCard extends StatelessWidget {
  const StudyRoomCard({
    super.key,
    required this.room,
    required this.repository,
    required this.currentUserId,
    required this.onOpenOverview,
    this.onOpenDiscussion,
    this.status,
  });

  final StudyRoom room;
  final RoomRepository repository;
  final String currentUserId;
  final VoidCallback onOpenOverview;
  final OpenRoomDiscussion? onOpenDiscussion;
  final String? status;

  Future<void> _enterDiscussion(BuildContext context) async {
    try {
      repository.requireMembership(room.roomId, currentUserId: currentUserId);
      await onOpenDiscussion!(roomId: room.roomId, type: 'group');
    } on RoomMembershipException catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Không thể mở thảo luận. Vui lòng thử lại.'),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = resolveSubjectPalette(
      room.subject,
      room.roomName,
      theme.brightness,
      roomId: room.roomId,
    );
    final joined =
        room.ownerId == currentUserId ||
        repository.memberOf(room.roomId, currentUserId) != null;
    final canDiscuss = joined && onOpenDiscussion != null;
    final colors = theme.colorScheme;
    return Material(
      color: colors.surfaceContainerLowest,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: colors.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          ListTile(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 4,
            ),
            leading: RoomPhotoAvatar(
              roomId: room.roomId,
              size: 44,
              borderRadius: 12,
              fallback: Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: colors.primaryContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(palette.icon, color: colors.onPrimaryContainer),
              ),
            ),
            title: Text(
              room.roomName,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleMedium,
            ),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (room.subject.isNotEmpty)
                  Text(
                    room.subject,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                Text(
                  'Chủ phòng: ${repository.creatorNameOf(room)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
            trailing: const Icon(PhosphorIconsRegular.caretRight, size: 18),
            onTap: onOpenOverview,
          ),
          if (status != null || canDiscuss) ...[
            const Divider(indent: 68),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      status ?? '',
                      style: theme.textTheme.labelMedium,
                    ),
                  ),
                  if (canDiscuss)
                    TextButton.icon(
                      onPressed: () => _enterDiscussion(context),
                      icon: const Icon(
                        PhosphorIconsRegular.chatsCircle,
                        size: 18,
                      ),
                      label: const Text('Thảo luận'),
                      style: TextButton.styleFrom(
                        minimumSize: const Size(48, 48),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

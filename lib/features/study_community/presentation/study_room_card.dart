import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../data/room_repository.dart';
import '../domain/study_room_models.dart';
import 'member_avatar.dart';
import 'study_community_decorations.dart';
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
    return Container(
      decoration: studyCommunityCardDecoration(theme),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(width: 4, color: palette.foregroundColor),
              Expanded(
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: onOpenOverview,
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              RoomPhotoAvatar(
                                roomId: room.roomId,
                                size: 42,
                                borderRadius: 12,
                                fallback: Container(
                                  width: 42,
                                  height: 42,
                                  decoration: BoxDecoration(
                                    color: palette.containerColor,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Icon(
                                    palette.icon,
                                    color: palette.foregroundColor,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      room.roomName,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.titleMedium
                                          ?.copyWith(
                                            fontWeight: FontWeight.w700,
                                          ),
                                    ),
                                    if (room.subject.isNotEmpty)
                                      Text(
                                        room.subject,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                              color: theme
                                                  .colorScheme
                                                  .onSurfaceVariant,
                                            ),
                                      ),
                                  ],
                                ),
                              ),
                              Icon(
                                PhosphorIconsRegular.caretRight,
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Chủ phòng: ${repository.creatorNameOf(room)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                          if (status != null || canDiscuss) ...[
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                if (status != null)
                                  Expanded(
                                    child: Text(
                                      status!,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.labelMedium
                                          ?.copyWith(
                                            color: theme
                                                .colorScheme
                                                .onSurfaceVariant,
                                          ),
                                    ),
                                  )
                                else
                                  const Spacer(),
                                if (canDiscuss)
                                  TextButton.icon(
                                    onPressed: () => _enterDiscussion(context),
                                    icon: const Icon(
                                      PhosphorIconsRegular.chatsCircle,
                                      size: 18,
                                    ),
                                    label: const Text('Thảo luận'),
                                    style: TextButton.styleFrom(
                                      minimumSize: const Size(44, 40),
                                      tapTargetSize:
                                          MaterialTapTargetSize.shrinkWrap,
                                    ),
                                  )
                                else
                                  const Spacer(),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

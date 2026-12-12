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
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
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
    final cardBg = isDark
        ? colors.surfaceContainerLow
        : colors.surfaceContainerLowest;
    final statusHighlighted = status == 'Chủ phòng' || status == 'Đã tham gia';

    return Material(
      color: cardBg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: colors.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          MergeSemantics(
            child: InkWell(
              onTap: onOpenOverview,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 13, 14, 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    RoomPhotoAvatar(
                      roomId: room.roomId,
                      size: 44,
                      borderRadius: 11,
                      fallback: Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: palette.containerColor,
                          borderRadius: BorderRadius.circular(11),
                        ),
                        child: Icon(
                          palette.icon,
                          size: 21,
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
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 3),
                          if (room.subject.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 2),
                              child: Text(
                                room.subject,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.labelMedium?.copyWith(
                                  color: palette.foregroundColor,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          Text(
                            'Chủ phòng: ${repository.creatorNameOf(room)}',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Icon(
                        PhosphorIconsRegular.caretRight,
                        size: 16,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (status != null || canDiscuss) ...[
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 6, 8, 6),
              child: Row(
                children: [
                  Expanded(
                    child: status == null
                        ? const SizedBox.shrink()
                        : Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: StudyStatusPill(
                              label: status!,
                              highlighted: statusHighlighted,
                            ),
                          ),
                  ),
                  if (canDiscuss)
                    TextButton.icon(
                      onPressed: () => _enterDiscussion(context),
                      icon: const Icon(
                        PhosphorIconsRegular.chatsCircle,
                        size: 17,
                      ),
                      label: const Text('Thảo luận'),
                      style: TextButton.styleFrom(
                        minimumSize: const Size(48, 40),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        tapTargetSize: MaterialTapTargetSize.padded,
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

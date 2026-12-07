import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../data/room_repository.dart';
import 'study_community_decorations.dart';

/// Reusable pinned notice banner for RoomDetailScreen (TV3) and ChatScreen (TV2).
class PinnedNoticeBanner extends StatelessWidget {
  const PinnedNoticeBanner({
    super.key,
    required this.roomId,
    required this.repository,
    this.trailing,
  });

  final String roomId;
  final RoomRepository repository;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return ListenableBuilder(
      listenable: repository,
      builder: (context, child) {
        final notice = repository.pinnedNoticeOf(roomId);
        if (notice == null) {
          return const SizedBox.shrink();
        }

        return Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: studyCommunityCardDecoration(
            theme,
            highlighted: true,
            backgroundColor: isDark
                ? theme.colorScheme.primaryContainer.withValues(alpha: 0.35)
                : theme.colorScheme.primaryContainer.withValues(alpha: 0.45),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primaryContainer,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      PhosphorIconsRegular.pushPin,
                      size: 16,
                      color: theme.colorScheme.onPrimaryContainer,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Thông báo ghim',
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: theme.colorScheme.primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  ?trailing,
                ],
              ),
              const SizedBox(height: 8),
              Text(notice.content, style: theme.textTheme.bodyMedium),
              const SizedBox(height: 6),
              Text(
                'Cập nhật bởi ${repository.displayNameOf(notice.updatedBy)}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

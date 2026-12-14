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
    this.actions = const [],
  });

  final String roomId;
  final RoomRepository repository;
  final Widget? trailing;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    return ListenableBuilder(
      listenable: repository,
      builder: (context, child) {
        final notice = repository.pinnedNoticeOf(roomId);
        if (notice == null) {
          return const SizedBox.shrink();
        }

        return MergeSemantics(
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: studyCommunityCardDecoration(
              theme,
              highlighted: true,
              backgroundColor: isDark
                  ? colors.primaryContainer.withValues(alpha: 0.35)
                  : colors.primaryContainer.withValues(alpha: 0.55),
              borderColor: colors.primary.withValues(
                alpha: isDark ? 0.45 : 0.25,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: colors.primaryContainer,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(
                        PhosphorIconsFill.pushPin,
                        size: 15,
                        color: colors.primary,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Thông báo ghim',
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: colors.primary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    ?trailing,
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  notice.content,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.onSurface,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Cập nhật bởi ${repository.displayNameOf(notice.updatedBy)}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
                if (actions.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Divider(
                    height: 1,
                    color: colors.primary.withValues(alpha: 0.14),
                  ),
                  const SizedBox(height: 6),
                  Wrap(spacing: 8, runSpacing: 6, children: actions),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

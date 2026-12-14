part of 'chat_screen.dart';

typedef _AttentionItem = ({
  IconData icon,
  String label,
  String? detail,
  VoidCallback onTap,
});

class _ConversationAttention extends StatefulWidget {
  const _ConversationAttention({
    super.key,
    required this.items,
    this.onDismissSummary,
  });

  final List<_AttentionItem> items;
  final VoidCallback? onDismissSummary;

  @override
  State<_ConversationAttention> createState() => _ConversationAttentionState();
}

class _ConversationAttentionState extends State<_ConversationAttention> {
  bool expanded = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final multiple = widget.items.length > 1;
    final open = multiple && expanded;
    final barBg = isDark
        ? colors.surfaceContainerLow
        : colors.surfaceContainerLowest;
    final visibleCount = open ? widget.items.length : 1;

    return Material(
      color: barBg,
      shape: Border(
        bottom: BorderSide(
          color: colors.outlineVariant.withValues(alpha: 0.85),
        ),
      ),
      child: AnimatedSize(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 248),
          child: ListView.separated(
            shrinkWrap: true,
            padding: EdgeInsets.zero,
            physics: open ? null : const NeverScrollableScrollPhysics(),
            itemCount: visibleCount,
            separatorBuilder: (_, _) =>
                Divider(height: 1, indent: 50, color: colors.outlineVariant),
            itemBuilder: (context, index) {
              final item = widget.items[index];
              final isSummary = item.icon == PhosphorIconsRegular.sparkle;
              final dismiss = isSummary ? widget.onDismissSummary : null;
              final isReminder = item.icon == PhosphorIconsRegular.alarm;
              final badgeBg = isReminder
                  ? colors.primaryContainer
                  : colors.surfaceContainer;
              final badgeFg = isReminder
                  ? colors.primary
                  : colors.onSurfaceVariant;

              return Row(
                children: [
                  Expanded(
                    child: InkWell(
                      onTap: item.onTap,
                      child: ConstrainedBox(
                        constraints: BoxConstraints(minHeight: open ? 46 : 42),
                        child: Padding(
                          padding: EdgeInsets.fromLTRB(
                            12,
                            open ? 7 : 6,
                            4,
                            open ? 7 : 6,
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 28,
                                height: 28,
                                decoration: BoxDecoration(
                                  color: badgeBg,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                alignment: Alignment.center,
                                child: Icon(
                                  item.icon,
                                  size: 16,
                                  color: badgeFg,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child:
                                    !open &&
                                        item.detail != null &&
                                        item.detail!.isNotEmpty
                                    ? Row(
                                        children: [
                                          Flexible(
                                            child: Text(
                                              item.label,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: theme.textTheme.titleSmall
                                                  ?.copyWith(fontSize: 13.5),
                                            ),
                                          ),
                                          Flexible(
                                            child: Text(
                                              ' · ${item.detail!}',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: theme.textTheme.bodySmall
                                                  ?.copyWith(
                                                    fontSize: 12,
                                                    color:
                                                        colors.onSurfaceVariant,
                                                  ),
                                            ),
                                          ),
                                        ],
                                      )
                                    : Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            item.label,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: theme.textTheme.titleSmall
                                                ?.copyWith(fontSize: 13.5),
                                          ),
                                          if (item.detail != null &&
                                              item.detail!.isNotEmpty)
                                            Text(
                                              item.detail!,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: theme.textTheme.bodySmall
                                                  ?.copyWith(
                                                    fontSize: 12,
                                                    color:
                                                        colors.onSurfaceVariant,
                                                  ),
                                            ),
                                        ],
                                      ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (dismiss != null)
                    IconButton(
                      onPressed: dismiss,
                      tooltip: 'Ẩn tóm tắt',
                      icon: const Icon(PhosphorIconsRegular.x, size: 17),
                    ),
                  if (index == 0 && multiple)
                    Padding(
                      padding: const EdgeInsets.only(right: 4),
                      child: IconButton(
                        onPressed: () => setState(() => expanded = !expanded),
                        tooltip: open
                            ? 'Thu gọn danh sách ghim'
                            : 'Mở rộng danh sách ghim',
                        icon: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (!open) ...[
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: colors.primaryContainer,
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  '+${widget.items.length - 1}',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    fontSize: 11,
                                    color: colors.primary,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 2),
                            ],
                            Icon(
                              open
                                  ? PhosphorIconsRegular.caretUp
                                  : PhosphorIconsRegular.caretDown,
                              size: 16,
                              color: colors.onSurfaceVariant,
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

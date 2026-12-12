import 'package:flutter/material.dart';

class SectionFilters<T> extends StatelessWidget {
  const SectionFilters({
    super.key,
    required this.options,
    required this.selected,
    required this.onChanged,
    this.padding = const EdgeInsets.symmetric(horizontal: 16, vertical: 0),
    this.trailing,
  });

  final Map<T, String> options;
  final T selected;
  final ValueChanged<T> onChanged;
  final EdgeInsetsGeometry padding;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    final compact = trailing != null;
    final chips = SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: trailing == null ? padding : EdgeInsets.zero,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (index, item) in options.entries.indexed) ...[
            if (index > 0) SizedBox(width: compact ? 6 : 8),
            _FilterPill(
              label: item.value,
              selected: selected == item.key,
              compact: compact,
              selectedBg: colors.primaryContainer,
              selectedFg: colors.onPrimaryContainer,
              selectedBorder: colors.primary.withValues(alpha: 0.45),
              unselectedBg: isDark
                  ? colors.surfaceContainerLow
                  : colors.surfaceContainerLowest,
              unselectedFg: colors.onSurfaceVariant,
              borderColor: colors.outline,
              onTap: () => onChanged(item.key),
            ),
          ],
        ],
      ),
    );

    if (trailing != null) {
      return Padding(
        padding: padding,
        child: Row(
          children: [
            Expanded(
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: chips,
              ),
            ),
            const SizedBox(width: 6),
            trailing!,
          ],
        ),
      );
    }

    return SizedBox(
      width: double.infinity,
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: chips,
      ),
    );
  }
}

class _FilterPill extends StatelessWidget {
  const _FilterPill({
    required this.label,
    required this.selected,
    required this.compact,
    required this.selectedBg,
    required this.selectedFg,
    required this.selectedBorder,
    required this.unselectedBg,
    required this.unselectedFg,
    required this.borderColor,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final bool compact;
  final Color selectedBg;
  final Color selectedFg;
  final Color selectedBorder;
  final Color unselectedBg;
  final Color unselectedFg;
  final Color borderColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      selected: selected,
      button: true,
      label: label,
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(10),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            child: Center(
              child: Container(
                padding: EdgeInsets.symmetric(
                  horizontal: compact ? 10.5 : 14,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: selected ? selectedBg : unselectedBg,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: selected ? selectedBorder : borderColor,
                  ),
                ),
                child: ExcludeSemantics(
                  child: Text(
                    label,
                    maxLines: 1,
                    softWrap: false,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: selected ? selectedFg : unselectedFg,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

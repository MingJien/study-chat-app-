import 'package:flutter/material.dart';

class SectionFilters<T> extends StatelessWidget {
  const SectionFilters({
    super.key,
    required this.options,
    required this.selected,
    required this.onChanged,
  });

  final Map<T, String> options;
  final T selected;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          for (final item in options.entries)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 6),
              child: ChoiceChip(
                label: Text(item.value),
                showCheckmark: false,
                selected: selected == item.key,
                selectedColor: colors.primaryContainer,
                labelStyle: TextStyle(
                  color: selected == item.key
                      ? colors.onPrimaryContainer
                      : colors.onSurfaceVariant,
                ),
                onSelected: (_) => onChanged(item.key),
              ),
            ),
        ],
      ),
    );
  }
}

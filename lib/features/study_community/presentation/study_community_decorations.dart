import 'package:flutter/material.dart';

const Duration studyCommunityMotionDuration = Duration(milliseconds: 200);
const Curve studyCommunityMotionCurve = Cubic(0.23, 1, 0.32, 1);

BoxDecoration studyCommunityCardDecoration(
  ThemeData theme, {
  bool highlighted = false,
  Color? backgroundColor,
  Color? borderColor,
  double radius = 14,
}) {
  final isDark = theme.brightness == Brightness.dark;
  final resolvedBackground =
      backgroundColor ??
      (highlighted
          ? (isDark ? const Color(0xFF23362E) : const Color(0xFFEDF4F0))
          : theme.colorScheme.surfaceContainerLow);
  final resolvedBorder =
      borderColor ??
      (highlighted
          ? theme.colorScheme.primary.withValues(alpha: 0.55)
          : theme.colorScheme.outlineVariant);

  return BoxDecoration(
    color: resolvedBackground,
    border: Border.all(color: resolvedBorder, width: 1),
    borderRadius: BorderRadius.circular(radius),
    boxShadow: null,
  );
}

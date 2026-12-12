import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../data/room_repository.dart';
import '../domain/study_room_models.dart';
import 'member_avatar.dart';

/// Subject-based color & icon visual identity for StudyRoom cards.
class SubjectPalette {
  const SubjectPalette({
    required this.icon,
    required this.containerColor,
    required this.foregroundColor,
    required this.cardTintColor,
  });

  final IconData icon;
  final Color containerColor;
  final Color foregroundColor;
  final Color cardTintColor;
}

const List<SubjectPalette> _lightPalettes = [
  SubjectPalette(
    icon: PhosphorIconsRegular.deviceMobile,
    containerColor: Color(0xFFFFF4E5),
    foregroundColor: Color(0xFFB45309),
    cardTintColor: Color(0xFFFFFFFF),
  ),
  SubjectPalette(
    icon: PhosphorIconsRegular.database,
    containerColor: Color(0xFFDCEBD5),
    foregroundColor: Color(0xFF1E5631),
    cardTintColor: Color(0xFFFFFFFF),
  ),
  SubjectPalette(
    icon: PhosphorIconsRegular.globe,
    containerColor: Color(0xFFE0E7FF),
    foregroundColor: Color(0xFF3730A3),
    cardTintColor: Color(0xFFFFFFFF),
  ),
  SubjectPalette(
    icon: PhosphorIconsRegular.graph,
    containerColor: Color(0xFFFDE2EC),
    foregroundColor: Color(0xFF9D174D),
    cardTintColor: Color(0xFFFFFFFF),
  ),
  SubjectPalette(
    icon: PhosphorIconsRegular.network,
    containerColor: Color(0xFFDDF4F7),
    foregroundColor: Color(0xFF0E6470),
    cardTintColor: Color(0xFFFFFFFF),
  ),
  SubjectPalette(
    icon: PhosphorIconsFill.bookOpen,
    containerColor: Color(0xFFEDE9FE),
    foregroundColor: Color(0xFF5B21B6),
    cardTintColor: Color(0xFFFFFFFF),
  ),
];

const List<SubjectPalette> _darkPalettes = [
  SubjectPalette(
    icon: PhosphorIconsRegular.deviceMobile,
    containerColor: Color(0xFF261E14),
    foregroundColor: Color(0xFFD5B47F),
    cardTintColor: Color(0xFF1B2421),
  ),
  SubjectPalette(
    icon: PhosphorIconsRegular.database,
    containerColor: Color(0xFF16261C),
    foregroundColor: Color(0xFF9CC9A7),
    cardTintColor: Color(0xFF1B2421),
  ),
  SubjectPalette(
    icon: PhosphorIconsRegular.globe,
    containerColor: Color(0xFF171D30),
    foregroundColor: Color(0xFFAABAE1),
    cardTintColor: Color(0xFF1B2421),
  ),
  SubjectPalette(
    icon: PhosphorIconsRegular.graph,
    containerColor: Color(0xFF2A1621),
    foregroundColor: Color(0xFFD2A2B9),
    cardTintColor: Color(0xFF1B2421),
  ),
  SubjectPalette(
    icon: PhosphorIconsRegular.network,
    containerColor: Color(0xFF13262A),
    foregroundColor: Color(0xFF87C7C5),
    cardTintColor: Color(0xFF1B2421),
  ),
  SubjectPalette(
    icon: PhosphorIconsFill.bookOpen,
    containerColor: Color(0xFF211A30),
    foregroundColor: Color(0xFFC6B2D9),
    cardTintColor: Color(0xFF1B2421),
  ),
];

SubjectPalette resolveSubjectPalette(
  String subject,
  String roomName,
  Brightness brightness, {
  String roomId = '',
}) {
  final palettes = brightness == Brightness.dark
      ? _darkPalettes
      : _lightPalettes;
  final normalized = '${subject.trim()} ${roomName.trim()}'.toLowerCase();

  if (normalized.contains('mobile') ||
      normalized.contains('flutter') ||
      normalized.contains('android') ||
      normalized.contains('di động')) {
    return palettes[0];
  }
  if (normalized.contains('sql') ||
      normalized.contains('cơ sở dữ liệu') ||
      normalized.contains('database') ||
      normalized.contains('data')) {
    return palettes[1];
  }
  if (normalized.contains('web') ||
      normalized.contains('frontend') ||
      normalized.contains('html') ||
      normalized.contains('ui')) {
    return palettes[2];
  }
  if (normalized.contains('thuật toán') ||
      normalized.contains('dsa') ||
      normalized.contains('cấu trúc') ||
      normalized.contains('giải thuật')) {
    return palettes[3];
  }
  if (normalized.contains('mạng') || normalized.contains('network')) {
    return palettes[4];
  }

  final seed = roomId.trim().isNotEmpty
      ? roomId.trim().toLowerCase()
      : normalized;
  final hash = seed.codeUnits.fold<int>(
    0,
    (prev, unit) => (prev * 31 + unit) & 0x7fffffff,
  );
  return palettes[hash % palettes.length];
}

/// Overlapping circular member avatar stack (does not instantiate [MemberAvatar]
/// so existing `find.byType(MemberAvatar)` assertions remain exact).
class RoomAvatarStack extends StatelessWidget {
  const RoomAvatarStack({
    super.key,
    required this.room,
    required this.repository,
    this.avatarRadius = 12,
    this.maxVisible = 3,
    this.ringColor,
  });

  final StudyRoom room;
  final RoomRepository repository;
  final double avatarRadius;
  final int maxVisible;
  final Color? ringColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final members = repository.membersOf(room.roomId);
    final uids = members.isNotEmpty
        ? members.map((m) => m.uid).toList(growable: false)
        : [room.ownerId];
    final visible = uids.take(maxVisible).toList(growable: false);
    final totalMembers = repository.memberCountOf(room.roomId);
    final remaining = totalMembers > visible.length
        ? totalMembers - visible.length
        : 0;
    final diameter = avatarRadius * 2;
    final step = avatarRadius * 1.45;
    final stackWidth = visible.isEmpty
        ? diameter
        : diameter + (visible.length - 1) * step;
    final resolvedRing = ringColor ?? theme.colorScheme.surfaceContainerLow;

    return ExcludeSemantics(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: stackWidth + 4,
            height: diameter + 4,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                for (var i = 0; i < visible.length; i++)
                  Positioned(
                    left: i * step,
                    top: 0,
                    child: _MiniStackedAvatar(
                      uid: visible[i],
                      repository: repository,
                      radius: avatarRadius,
                      ringColor: resolvedRing,
                    ),
                  ),
              ],
            ),
          ),
          if (remaining > 0) ...[
            const SizedBox(width: 4),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                '+$remaining',
                style: theme.textTheme.labelSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _MiniStackedAvatar extends StatelessWidget {
  const _MiniStackedAvatar({
    required this.uid,
    required this.repository,
    required this.radius,
    required this.ringColor,
  });

  final String uid;
  final RoomRepository repository;
  final double radius;
  final Color ringColor;

  @override
  Widget build(BuildContext context) {
    final name = repository.displayNameOf(uid);
    final avatarId = repository.avatarIdOf(uid);
    final preset = MemberAvatar.presetFor(avatarId);
    final initials = MemberAvatar.initialsFor(name);

    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(color: ringColor, shape: BoxShape.circle),
      child: CircleAvatar(
        radius: radius,
        backgroundColor: preset.background,
        foregroundColor: preset.foreground,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            initials,
            style: TextStyle(
              fontSize: radius * 0.78,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }
}

/// Compact Sample 1–style live status pill (colored indicator dot + label).
class StudyStatusPill extends StatelessWidget {
  const StudyStatusPill({
    super.key,
    required this.label,
    this.highlighted = false,
    this.dotColor,
    this.backgroundColor,
    this.foregroundColor,
  });

  final String label;
  final bool highlighted;
  final Color? dotColor;
  final Color? backgroundColor;
  final Color? foregroundColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final resolvedBg =
        backgroundColor ??
        (highlighted
            ? theme.colorScheme.primaryContainer
            : theme.colorScheme.secondaryContainer);
    final resolvedFg =
        foregroundColor ??
        (highlighted
            ? theme.colorScheme.onPrimaryContainer
            : theme.colorScheme.onSecondaryContainer);
    final resolvedDot =
        dotColor ??
        (highlighted
            ? theme.colorScheme.primary
            : theme.colorScheme.onSurfaceVariant);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: resolvedBg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(
              color: resolvedDot,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                color: resolvedFg,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

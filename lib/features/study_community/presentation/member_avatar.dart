import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../domain/study_room_models.dart';

class MemberAvatarPhotoScope extends InheritedWidget {
  const MemberAvatarPhotoScope({
    super.key,
    required this.watchPhoto,
    this.watchRoomPhoto,
    required super.child,
  });

  final Stream<String?> Function(String uid) watchPhoto;
  final Stream<String?> Function(String roomId)? watchRoomPhoto;

  static MemberAvatarPhotoScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<MemberAvatarPhotoScope>();

  @override
  bool updateShouldNotify(MemberAvatarPhotoScope oldWidget) =>
      watchPhoto != oldWidget.watchPhoto ||
      watchRoomPhoto != oldWidget.watchRoomPhoto;
}

class RoomPhotoAvatar extends StatefulWidget {
  const RoomPhotoAvatar({
    super.key,
    required this.roomId,
    required this.size,
    required this.fallback,
    this.borderRadius = 12,
    this.isCircle = false,
  });

  final String roomId;
  final double size;
  final Widget fallback;
  final double borderRadius;
  final bool isCircle;

  @override
  State<RoomPhotoAvatar> createState() => _RoomPhotoAvatarState();
}

class _RoomPhotoAvatarState extends State<RoomPhotoAvatar> {
  MemberAvatarPhotoScope? _scope;
  String? _watchedRoomId;
  Stream<String?>? _photoStream;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncStream();
  }

  @override
  void didUpdateWidget(covariant RoomPhotoAvatar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.roomId != widget.roomId) {
      _syncStream(force: true);
    }
  }

  void _syncStream({bool force = false}) {
    final scope = MemberAvatarPhotoScope.maybeOf(context);
    final id = widget.roomId.trim();
    final validId = id.isEmpty ? null : id;
    if (!force && identical(scope, _scope) && validId == _watchedRoomId) {
      return;
    }
    _scope = scope;
    _watchedRoomId = validId;
    _photoStream = (scope?.watchRoomPhoto != null && validId != null)
        ? scope!.watchRoomPhoto!(validId)
        : null;
  }

  @override
  Widget build(BuildContext context) {
    final stream = _photoStream;
    if (stream == null) return widget.fallback;
    return StreamBuilder<String?>(
      stream: stream,
      builder: (context, snapshot) {
        final raw = snapshot.data;
        Uint8List? pixels;
        if (raw != null && raw.isNotEmpty) {
          try {
            pixels = base64Decode(raw);
          } on FormatException {
            pixels = null;
          }
        }
        if (pixels == null) return widget.fallback;
        final img = Image.memory(
          pixels,
          width: widget.size,
          height: widget.size,
          fit: BoxFit.cover,
          excludeFromSemantics: true,
          errorBuilder: (_, _, _) => widget.fallback,
        );
        return widget.isCircle
            ? ClipOval(child: img)
            : ClipRRect(
                borderRadius: BorderRadius.circular(widget.borderRadius),
                child: img,
              );
      },
    );
  }
}

class MemberAvatarPreset {
  const MemberAvatarPreset({
    required this.background,
    required this.foreground,
  });

  final Color background;
  final Color foreground;
}

class MemberAvatar extends StatefulWidget {
  const MemberAvatar({
    super.key,
    required this.avatarId,
    required this.displayName,
    this.uid,
    this.radius = 20,
    this.useAssetImage = false,
    this.online = false,
  });

  final String avatarId;
  final String displayName;
  final String? uid;
  final double radius;
  final bool useAssetImage;
  final bool online;

  static const Set<String> _authPresetIds = {
    'avatar_01',
    'avatar_02',
    'avatar_03',
    'avatar_04',
  };

  static const Map<String, MemberAvatarPreset> _presets = {
    'avatar_tv3': MemberAvatarPreset(
      background: Color(0xFFD8E6FF),
      foreground: Color(0xFF1A4B9C),
    ),
    'avatar_linh': MemberAvatarPreset(
      background: Color(0xFFFCE2E9),
      foreground: Color(0xFF9C2550),
    ),
    'avatar_minh': MemberAvatarPreset(
      background: Color(0xFFDDF3E4),
      foreground: Color(0xFF1B6B3A),
    ),
    'avatar_1': MemberAvatarPreset(
      background: Color(0xFFFFE8D6),
      foreground: Color(0xFF9C4212),
    ),
    'avatar_2': MemberAvatarPreset(
      background: Color(0xFFE9E2FC),
      foreground: Color(0xFF513199),
    ),
    'avatar_3': MemberAvatarPreset(
      background: Color(0xFFDDF4F7),
      foreground: Color(0xFF0E6470),
    ),
    UserProfile.defaultAvatarId: MemberAvatarPreset(
      background: Color(0xFFE6E8EE),
      foreground: Color(0xFF3E4756),
    ),
  };

  static String normalizeAvatarId(String avatarId) {
    final trimmed = avatarId.trim();
    return trimmed.isEmpty ? UserProfile.defaultAvatarId : trimmed;
  }

  static String assetPathFor(String avatarId) {
    final normalized = normalizeAvatarId(avatarId);
    if (_authPresetIds.contains(normalized)) {
      return 'lib/features/auth_contacts/assets/avatars/$normalized.png';
    }
    return 'lib/features/study_community/assets/avatars/$normalized.png';
  }

  static String initialsFor(String name) {
    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((part) => part.isNotEmpty)
        .toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) {
      return parts.first.characters.first.toUpperCase();
    }
    return '${parts.first.characters.first}${parts.last.characters.first}'
        .toUpperCase();
  }

  static const List<MemberAvatarPreset> _colorfulPresets = [
    MemberAvatarPreset(
      background: Color(0xFFD8E6FF),
      foreground: Color(0xFF1A4B9C),
    ),
    MemberAvatarPreset(
      background: Color(0xFFFCE2E9),
      foreground: Color(0xFF9C2550),
    ),
    MemberAvatarPreset(
      background: Color(0xFFDDF3E4),
      foreground: Color(0xFF1B6B3A),
    ),
    MemberAvatarPreset(
      background: Color(0xFFFFE8D6),
      foreground: Color(0xFF9C4212),
    ),
    MemberAvatarPreset(
      background: Color(0xFFE9E2FC),
      foreground: Color(0xFF513199),
    ),
    MemberAvatarPreset(
      background: Color(0xFFDDF4F7),
      foreground: Color(0xFF0E6470),
    ),
  ];

  static MemberAvatarPreset presetFor(String id, {String displayName = ''}) {
    final normalized = normalizeAvatarId(id);
    final known = _presets[normalized];
    if ((known == null || normalized == UserProfile.defaultAvatarId) &&
        displayName.trim().isNotEmpty) {
      final hash = displayName.trim().toLowerCase().codeUnits.fold(
        0,
        (a, b) => (a * 31 + b) & 0x7fffffff,
      );
      return _colorfulPresets[hash % _colorfulPresets.length];
    }
    return known ?? _presets[UserProfile.defaultAvatarId]!;
  }

  @override
  State<MemberAvatar> createState() => _MemberAvatarState();
}

class _MemberAvatarState extends State<MemberAvatar> {
  MemberAvatarPhotoScope? _scope;
  String? _watchedUid;
  Stream<String?>? _photoStream;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncPhotoStream();
  }

  @override
  void didUpdateWidget(covariant MemberAvatar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.uid != widget.uid) {
      _syncPhotoStream(force: true);
    }
  }

  void _syncPhotoStream({bool force = false}) {
    final scope = MemberAvatarPhotoScope.maybeOf(context);
    final uid = widget.uid?.trim();
    final validUid = (uid == null || uid.isEmpty) ? null : uid;
    if (!force && identical(scope, _scope) && validUid == _watchedUid) {
      return;
    }
    _scope = scope;
    _watchedUid = validUid;
    _photoStream = (scope != null && validUid != null)
        ? scope.watchPhoto(validUid)
        : null;
  }

  Widget _buildContent(BuildContext context, String? encodedPhoto) {
    final normalized = MemberAvatar.normalizeAvatarId(widget.avatarId);
    final preset = MemberAvatar.presetFor(
      widget.avatarId,
      displayName: widget.displayName,
    );
    final initials = MemberAvatar.initialsFor(widget.displayName);
    final size = widget.radius * 2;
    final theme = Theme.of(context);
    final fallback = CircleAvatar(
      radius: widget.radius,
      backgroundColor: preset.background,
      foregroundColor: preset.foreground,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          initials,
          style: TextStyle(
            fontFamily: 'Barlow',
            fontSize: widget.radius * 0.72,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );

    Uint8List? pixels;
    if (encodedPhoto != null && encodedPhoto.isNotEmpty) {
      try {
        pixels = base64Decode(encodedPhoto);
      } on FormatException {
        pixels = null;
      }
    }

    final showPresetAsset =
        (widget.useAssetImage || _scope != null) &&
        MemberAvatar._authPresetIds.contains(normalized);

    final Widget child;
    if (pixels != null) {
      child = ClipOval(
        child: Image.memory(
          pixels,
          width: size,
          height: size,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => fallback,
        ),
      );
    } else if (showPresetAsset) {
      child = ClipOval(
        child: Image.asset(
          MemberAvatar.assetPathFor(normalized),
          width: size,
          height: size,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => fallback,
        ),
      );
    } else {
      child = fallback;
    }

    final avatarContent = widget.online
        ? Stack(
            clipBehavior: Clip.none,
            children: [
              child,
              Positioned(
                right: -1,
                bottom: -1,
                child: Semantics(
                  label: 'Đang trực tuyến',
                  child: Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      color: theme.brightness == Brightness.dark
                          ? const Color(0xFF4ADE80)
                          : const Color(0xFF16A34A),
                      border: Border.all(
                        color: theme.colorScheme.surfaceContainerLowest,
                        width: 2,
                      ),
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              ),
            ],
          )
        : child;

    return Semantics(
      label: 'Avatar ${widget.displayName}',
      excludeSemantics: true,
      child: avatarContent,
    );
  }

  @override
  Widget build(BuildContext context) {
    final stream = _photoStream;
    if (stream == null) {
      return _buildContent(context, null);
    }
    return StreamBuilder<String?>(
      stream: stream,
      builder: (context, snapshot) => _buildContent(context, snapshot.data),
    );
  }
}

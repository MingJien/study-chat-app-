import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show Uint8List;
import 'package:shared_preferences/shared_preferences.dart';

class HomeBannerStore extends ChangeNotifier {
  HomeBannerStore._();

  static final HomeBannerStore instance = HomeBannerStore._();

  final Map<String, Uint8List?> _cache = {};
  final Set<String> _loaded = {};

  static String storageKey(String uid) => 'home_banner_photo_$uid';

  Uint8List? peek(String uid) => _cache[uid];

  Future<Uint8List?> load(String uid) async {
    if (_loaded.contains(uid)) return _cache[uid];
    try {
      final prefs = await SharedPreferences.getInstance();
      final encoded = prefs.getString(storageKey(uid));
      final decoded = encoded == null || encoded.isEmpty
          ? null
          : base64Decode(encoded);
      if (_loaded.contains(uid)) return _cache[uid];
      _cache[uid] = decoded;
      _loaded.add(uid);
      notifyListeners();
      return decoded;
    } catch (_) {
      return _cache[uid];
    }
  }

  Future<void> save(String uid, Uint8List? bytes) async {
    final normalized = (bytes == null || bytes.isEmpty) ? null : bytes;
    final prefs = await SharedPreferences.getInstance();
    final saved = normalized == null
        ? await prefs.remove(storageKey(uid))
        : await prefs.setString(storageKey(uid), base64Encode(normalized));
    if (!saved) throw StateError('Could not save profile cover.');
    _cache[uid] = normalized;
    _loaded.add(uid);
    notifyListeners();
  }

  @visibleForTesting
  void clearMemoryCache() {
    _cache.clear();
    _loaded.clear();
  }
}

class ProfileCover extends StatefulWidget {
  const ProfileCover({
    super.key,
    required this.uid,
    required this.child,
    this.avatar,
    this.title,
    this.subtitle,
    this.detail,
    this.trailing,
    this.onTap,
    this.onEditCover,
  });

  final String uid;
  final Widget child;
  final Widget? avatar;
  final String? title;
  final String? subtitle;
  final String? detail;
  final Widget? trailing;
  final VoidCallback? onTap;
  final VoidCallback? onEditCover;

  @override
  State<ProfileCover> createState() => _ProfileCoverState();
}

class _ProfileCoverState extends State<ProfileCover> {
  final store = HomeBannerStore.instance;

  @override
  void initState() {
    super.initState();
    store.load(widget.uid);
  }

  @override
  void didUpdateWidget(covariant ProfileCover oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.uid != widget.uid) store.load(widget.uid);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final cardBg = isDark
        ? colors.surfaceContainerLow
        : colors.surfaceContainerLowest;
    final coverFallback = isDark
        ? const Color(0xFF173F35)
        : colors.primary;

    return ListenableBuilder(
      listenable: store,
      child: widget.child,
      builder: (context, child) {
        final image = store.peek(widget.uid);
        if (widget.title == null && widget.avatar == null) {
          return Material(
            color: colors.primaryContainer,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            clipBehavior: Clip.antiAlias,
            child: Stack(
              children: [
                if (image != null)
                  Positioned.fill(
                    child: Image.memory(
                      image,
                      excludeFromSemantics: true,
                      fit: BoxFit.cover,
                      color: colors.primaryContainer.withValues(alpha: 0.64),
                      colorBlendMode: BlendMode.srcOver,
                      errorBuilder: (_, _, _) => const SizedBox.shrink(),
                    ),
                  ),
                Material(
                  type: MaterialType.transparency,
                  child: DefaultTextStyle.merge(
                    style: TextStyle(color: colors.onPrimaryContainer),
                    child: child!,
                  ),
                ),
              ],
            ),
          );
        }

        const coverHeight = 76.0;
        const avatarOverlap = 24.0;
        final headerCard = Material(
          color: cardBg,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: colors.outlineVariant),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: widget.onTap,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    SizedBox(
                      height: coverHeight,
                      width: double.infinity,
                      child: DecoratedBox(
                        decoration: BoxDecoration(color: coverFallback),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            if (image != null) ...[
                              Image.memory(
                                image,
                                excludeFromSemantics: true,
                                fit: BoxFit.cover,
                                errorBuilder: (_, _, _) =>
                                    const SizedBox.shrink(),
                              ),
                              DecoratedBox(
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                    colors: [
                                      Colors.black.withValues(alpha: 0.08),
                                      Colors.black.withValues(alpha: 0.28),
                                    ],
                                  ),
                                ),
                              ),
                            ] else
                              DecoratedBox(
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                    colors: [
                                      coverFallback,
                                      Color.lerp(
                                            coverFallback,
                                            colors.secondary,
                                            0.28,
                                          ) ??
                                          coverFallback,
                                    ],
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    if (widget.onEditCover != null)
                      Positioned(
                        top: 8,
                        right: 8,
                        child: Semantics(
                          button: true,
                          label: 'Thay ảnh nền trang cá nhân',
                          child: Material(
                            color: Colors.black.withValues(alpha: 0.36),
                            shape: const StadiumBorder(),
                            clipBehavior: Clip.antiAlias,
                            child: InkWell(
                              onTap: widget.onEditCover,
                              child: const Padding(
                                padding: EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 5,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.photo_camera_outlined,
                                      size: 14,
                                      color: Colors.white,
                                    ),
                                    SizedBox(width: 4),
                                    Text(
                                      'Ảnh nền',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    if (widget.avatar != null)
                      Positioned(
                        left: 16,
                        bottom: -avatarOverlap,
                        child: Container(
                          padding: const EdgeInsets.all(3),
                          decoration: BoxDecoration(
                            color: cardBg,
                            shape: BoxShape.circle,
                          ),
                          child: widget.avatar,
                        ),
                      ),
                  ],
                ),
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    16,
                    widget.avatar != null ? avatarOverlap + 8 : 14,
                    14,
                    14,
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (widget.title != null)
                              Text(
                                widget.title!,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleLarge?.copyWith(
                                  fontSize: 19,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            if (widget.subtitle != null &&
                                widget.subtitle!.isNotEmpty) ...[
                              const SizedBox(height: 2),
                              Text(
                                widget.subtitle!,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: colors.onSurfaceVariant,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                            if (widget.detail != null &&
                                widget.detail!.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text(
                                widget.detail!,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      if (widget.trailing != null) ...[
                        const SizedBox(width: 8),
                        widget.trailing!,
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
        return headerCard;
      },
    );
  }
}

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../domain/contracts.dart';
import '../domain/enhancements.dart';
import '../domain/models.dart';

String errorText(Object? error) => error is AuthContactsException
    ? error.message
    : 'Không thể tải dữ liệu. Vui lòng thử lại.';

void showModuleMessage(BuildContext context, String message) {
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
}

class StudentAvatar extends StatefulWidget {
  const StudentAvatar({
    super.key,
    required this.avatarId,
    this.radius = 26,
    this.api,
    this.uid,
    this.preview,
  });
  final String avatarId;
  final double radius;
  final AuthContactsApi? api;
  final String? uid;
  final AvatarPhotoChange? preview;

  @override
  State<StudentAvatar> createState() => _StudentAvatarState();
}

class _StudentAvatarState extends State<StudentAvatar> {
  Stream<String?>? _photos;
  String? _lastPhoto;
  MemoryImage? _image;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant StudentAvatar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.api != oldWidget.api || widget.uid != oldWidget.uid) _load();
  }

  void _load() {
    final api = widget.api;
    final uid = widget.uid;
    _photos = null;
    if (uid != null && api?.currentUser != null && api is StudentAvatarPhotos) {
      final source = api as StudentAvatarPhotos;
      if (source.supportsAvatarPhotos) _photos = source.watchAvatarPhoto(uid);
    }
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<String?>(
    key: ValueKey((widget.api, widget.uid)),
    stream: _photos,
    builder: (context, snapshot) {
      final preview = widget.preview;
      final photo = preview == null ? snapshot.data : preview.pngBase64;
      if (photo != _lastPhoto) {
        _lastPhoto = photo;
        _image = photo != null && ProfileValidation.isAvatarPhoto(photo)
            ? MemoryImage(base64Decode(photo))
            : null;
      }
      final image = _image;
      return ClipOval(
        child: image == null
            ? _preset()
            : Image(
                image: image,
                width: widget.radius * 2,
                height: widget.radius * 2,
                fit: BoxFit.cover,
                excludeFromSemantics: true,
                errorBuilder: (_, _, _) => _preset(),
              ),
      );
    },
  );

  Widget _preset() {
    final id = ProfileValidation.avatarIds.contains(widget.avatarId)
        ? widget.avatarId
        : 'avatar_01';
    return Image.asset(
      'lib/features/auth_contacts/assets/avatars/$id.png',
      width: widget.radius * 2,
      height: widget.radius * 2,
      fit: BoxFit.cover,
      excludeFromSemantics: true,
      errorBuilder: (_, error, stack) => CircleAvatar(
        radius: widget.radius,
        child: const Icon(PhosphorIconsRegular.user),
      ),
    );
  }
}

class ModuleBody extends StatelessWidget {
  const ModuleBody({super.key, required this.child, this.maxWidth = 680});
  final Widget child;
  final double maxWidth;
  @override
  Widget build(BuildContext context) => SafeArea(
    child: Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: LayoutBuilder(
          builder: (context, constraints) => Padding(
            padding: EdgeInsets.symmetric(
              horizontal: constraints.maxWidth < 480 ? 16 : 24,
            ),
            child: ModuleFormStyle(child: child),
          ),
        ),
      ),
    ),
  );
}

/// A full-bleed, scrollable form that stays reachable above the keyboard.
/// All colors come from the host theme; TV1 does not replace the app theme.
class AuthPageFrame extends StatelessWidget {
  const AuthPageFrame({
    super.key,
    required this.child,
    this.header,
    this.footer,
  });
  final Widget child;
  final Widget? header;
  final Widget? footer;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    if (header != null) {
      return ColoredBox(
        color: colors.surface,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final compact = constraints.maxWidth < 360;
            final hPad = compact ? 20.0 : 28.0;
            return SingleChildScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: constraints.maxHeight),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        header!,
                        Padding(
                          padding: EdgeInsets.fromLTRB(hPad, 8, hPad, 0),
                          child: Align(
                            alignment: Alignment.topCenter,
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 440),
                              child: child,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (footer != null)
                      SafeArea(
                        top: false,
                        child: Padding(
                          padding: EdgeInsets.fromLTRB(hPad, 20, hPad, 16),
                          child: Align(
                            alignment: Alignment.center,
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 440),
                              child: footer!,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            );
          },
        ),
      );
    }
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          stops: const [0, 0.32, 1],
          colors: [
            colors.primaryContainer.withValues(alpha: .24),
            colors.surface,
            colors.surface,
          ],
        ),
      ),
      child: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final compact = constraints.maxWidth < 360;
            final hPad = compact ? 20.0 : 28.0;
            final vPad = compact ? 16.0 : 24.0;
            return SingleChildScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: EdgeInsets.symmetric(horizontal: hPad, vertical: vPad),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: (constraints.maxHeight - vPad * 2).clamp(
                    0,
                    double.infinity,
                  ),
                ),
                child: Align(
                  alignment: Alignment.topCenter,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 440),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        child,
                        if (footer != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 24),
                            child: footer!,
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Consistent control surfaces, inherited from the theme supplied by TV3.
class ModuleFormStyle extends StatelessWidget {
  const ModuleFormStyle({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final fillColor = theme.brightness == Brightness.dark
        ? colors.surfaceContainerLow
        : colors.surfaceContainerLowest;
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: colors.outline),
    );
    return Theme(
      data: theme.copyWith(
        inputDecorationTheme: theme.inputDecorationTheme.copyWith(
          filled: true,
          fillColor: fillColor,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 13,
          ),
          border: border,
          enabledBorder: border,
          focusedBorder: border.copyWith(
            borderSide: BorderSide(color: colors.primary, width: 1.5),
          ),
          errorBorder: border.copyWith(
            borderSide: BorderSide(color: colors.error),
          ),
          focusedErrorBorder: border.copyWith(
            borderSide: BorderSide(color: colors.error, width: 1.5),
          ),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(48, 48),
            side: BorderSide(color: colors.outline),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            textStyle: const TextStyle(
              fontFamily: 'Barlow',
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
      child: child,
    );
  }
}

class SectionLabel extends StatelessWidget {
  const SectionLabel(this.title, this.subtitle, {super.key});
  final String title;
  final String subtitle;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12, bottom: 14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Text(
            title,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontSize: 17,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          subtitle,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    ),
  );
}

class StateMessage extends StatelessWidget {
  const StateMessage({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.action,
  });
  final IconData icon;
  final String title;
  final String message;
  final Widget? action;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: colors.primaryContainer,
              borderRadius: BorderRadius.circular(14),
            ),
            alignment: Alignment.center,
            child: Icon(icon, size: 24, color: colors.primary),
          ),
          const SizedBox(height: 14),
          Text(
            title,
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: 6),
          Text(
            message,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
          if (action != null)
            Padding(padding: const EdgeInsets.only(top: 16), child: action),
        ],
      ),
    );
  }
}

class ConnectionBanner extends StatefulWidget {
  const ConnectionBanner({super.key, required this.api});
  final AuthContactsApi api;
  @override
  State<ConnectionBanner> createState() => _ConnectionBannerState();
}

class _ConnectionBannerState extends State<ConnectionBanner> {
  late Stream<bool> _connection = widget.api.watchConnection().distinct();

  @override
  void didUpdateWidget(covariant ConnectionBanner oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.api != widget.api) {
      _connection = widget.api.watchConnection().distinct();
    }
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<bool>(
    stream: _connection,
    initialData: widget.api.isOnline,
    builder: (context, snapshot) {
      if (snapshot.data == true) return const SizedBox.shrink();
      final theme = Theme.of(context);
      final colors = theme.colorScheme;
      return Semantics(
        container: true,
        liveRegion: true,
        child: Container(
          width: double.infinity,
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: colors.secondaryContainer,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: colors.outlineVariant),
          ),
          child: Row(
            children: [
              Icon(
                PhosphorIconsRegular.wifiSlash,
                size: 18,
                color: colors.onSecondaryContainer,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Ngoại tuyến · Bạn vẫn có thể xem danh bạ đã lưu.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSecondaryContainer,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

class BusyButton extends StatelessWidget {
  const BusyButton({
    super.key,
    required this.busy,
    required this.label,
    required this.onPressed,
    this.icon,
    this.pill = false,
    this.busyLabel = 'Đang xử lý…',
  });
  final String busyLabel;
  final bool busy;
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool pill;
  @override
  Widget build(BuildContext context) => SizedBox(
    width: double.infinity,
    child: FilledButton(
      onPressed: busy ? null : onPressed,
      style: FilledButton.styleFrom(
        minimumSize: Size(48, pill ? 50 : 48),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(pill ? 999 : 12),
        ),
        padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 18),
        textStyle: const TextStyle(
          fontFamily: 'Barlow',
          fontSize: 14.5,
          fontWeight: FontWeight.w600,
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (busy)
            const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          else if (icon != null)
            Icon(icon, size: 19),
          if (busy || icon != null) const SizedBox(width: 8),
          Flexible(child: Text(busy ? busyLabel : label)),
        ],
      ),
    ),
  );
}

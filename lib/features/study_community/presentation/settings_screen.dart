import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../core/update/app_updater.dart';
import '../../../core/update/update_dialog.dart';
import '../../../core/widgets/app_surfaces.dart';
import '../../auth_contacts/auth_contacts.dart' as auth;
import '../../auth_contacts/presentation/widgets.dart' show StudentAvatar;
import '../data/home_banner_store.dart';
import '../data/room_repository.dart';
import '../data/theme_controller.dart';
import '../domain/study_room_models.dart';
import 'member_avatar.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    required this.themeController,
    required this.currentUserId,
    this.currentUserProfile,
    this.repository,
    this.onOpenProfile,
    this.onSignOut,
    this.pickBannerPhoto,
    this.updater,
    this.contactsApi,
    this.personal = true,
  });

  final ThemeController themeController;
  final String currentUserId;
  final UserProfile? currentUserProfile;
  final RoomRepository? repository;
  final OpenUserProfile? onOpenProfile;
  final Future<void> Function()? onSignOut;
  final Future<Uint8List?> Function()? pickBannerPhoto;
  final AppUpdater? updater;
  final auth.AuthContactsApi? contactsApi;
  final bool personal;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _busy = false;
  bool _confirming = false;
  bool _pickingBanner = false;
  bool _checkingUpdate = false;
  AppUpdater? _ownedUpdater;
  Stream<auth.StudentProfile?>? _profile;

  void _watchProfile() {
    _profile = widget.personal
        ? widget.contactsApi?.watchUserProfile(widget.currentUserId)
        : null;
  }

  @override
  void dispose() {
    _ownedUpdater?.dispose();
    super.dispose();
  }

  Future<void> _checkForUpdates() async {
    if (_checkingUpdate) return;
    setState(() => _checkingUpdate = true);
    try {
      final updater = widget.updater ?? (_ownedUpdater ??= AppUpdater());
      final result = await updater.checkForUpdate();
      if (!mounted) return;
      switch (result.status) {
        case UpdateCheckStatus.updateAvailable:
          final update = result.update;
          if (update != null) {
            await showAppUpdateDialog(
              context,
              updater: updater,
              update: update,
              currentVersion: result.currentVersion,
            );
          }
        case UpdateCheckStatus.upToDate:
          _message('Ứng dụng đang ở phiên bản mới nhất.');
        case UpdateCheckStatus.noReleaseYet:
          _message('Chưa có bản phát hành APK nào trên GitHub.');
        case UpdateCheckStatus.unsupported:
          _message('Tính năng tự cập nhật chỉ hỗ trợ trên Android.');
        case UpdateCheckStatus.error:
          _message('Không thể kiểm tra cập nhật. Vui lòng thử lại.');
      }
    } catch (_) {
      _message('Không thể kiểm tra cập nhật. Vui lòng thử lại.');
    } finally {
      if (mounted) {
        setState(() => _checkingUpdate = false);
      }
    }
  }

  @override
  void initState() {
    super.initState();
    _watchProfile();
    HomeBannerStore.instance.load(widget.currentUserId);
  }

  @override
  void didUpdateWidget(covariant SettingsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.currentUserId != widget.currentUserId ||
        oldWidget.contactsApi != widget.contactsApi ||
        oldWidget.personal != widget.personal) {
      _watchProfile();
      HomeBannerStore.instance.load(widget.currentUserId);
    }
  }

  Future<void> _openBannerMenu() async {
    if (_pickingBanner || _busy || _confirming) return;
    final current = HomeBannerStore.instance.peek(widget.currentUserId);
    if (current == null) {
      await _pickBanner();
      return;
    }
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                child: Text(
                  'Ảnh nền trang chủ',
                  style: theme.textTheme.titleLarge,
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: colors.outlineVariant),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Image.memory(
                    current,
                    width: double.infinity,
                    height: 112,
                    fit: BoxFit.cover,
                    semanticLabel: 'Xem trước ảnh nền trang chủ',
                    errorBuilder: (_, _, _) => const SizedBox.shrink(),
                  ),
                ),
              ),
              ListTile(
                leading: const AppIconBadge(
                  icon: PhosphorIconsRegular.images,
                  size: 36,
                  iconSize: 18,
                ),
                title: const Text('Chọn ảnh nền mới'),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  _pickBanner();
                },
              ),
              ListTile(
                leading: AppIconBadge(
                  icon: PhosphorIconsRegular.trash,
                  size: 36,
                  iconSize: 18,
                  backgroundColor: colors.errorContainer.withValues(alpha: 0.5),
                  foregroundColor: colors.error,
                ),
                title: Text(
                  'Xóa ảnh nền',
                  style: TextStyle(color: colors.error),
                ),
                onTap: () async {
                  Navigator.of(sheetContext).pop();
                  await HomeBannerStore.instance.save(
                    widget.currentUserId,
                    null,
                  );
                  _message('Đã xóa ảnh nền.');
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _pickBanner() async {
    if (_pickingBanner) return;
    setState(() => _pickingBanner = true);
    try {
      Uint8List? bytes;
      if (widget.pickBannerPhoto != null) {
        bytes = await widget.pickBannerPhoto!();
      } else {
        final picked = await ImagePicker().pickImage(
          source: ImageSource.gallery,
          maxWidth: 1200,
          maxHeight: 600,
          imageQuality: 80,
          requestFullMetadata: false,
        );
        if (picked == null) return;
        if (await picked.length() > 5 * 1024 * 1024) {
          _message('Ảnh quá lớn. Hãy chọn ảnh dưới 5 MB.');
          return;
        }
        bytes = await picked.readAsBytes();
      }
      if (bytes != null && bytes.isNotEmpty) {
        await HomeBannerStore.instance.save(widget.currentUserId, bytes);
        _message('Đã cập nhật ảnh nền.');
      }
    } catch (_) {
      _message('Không thể tải ảnh nền. Vui lòng thử lại.');
    } finally {
      if (mounted) {
        setState(() => _pickingBanner = false);
      }
    }
  }

  void _message(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _perform(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } catch (_) {
      _message('Không thể thực hiện thao tác. Vui lòng thử lại.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openProfile() => _perform(() async {
    final openProfile = widget.onOpenProfile;
    if (openProfile == null) {
      _message(
        'Bản preview chưa hỗ trợ mở hồ sơ. Chờ tích hợp ProfileScreen TV1.',
      );
      return;
    }
    await openProfile(uid: widget.currentUserId);
  });

  Future<void> _selectTheme(ThemeMode mode) async {
    if (_busy || _confirming || widget.themeController.isSaving) return;
    final ok = await widget.themeController.setThemeMode(mode);
    if (!ok && mounted) {
      _message(
        widget.themeController.lastError ??
            'Không thể lưu chế độ giao diện. Vui lòng thử lại.',
      );
    }
  }

  Future<void> _signOut() async {
    if (_busy || _confirming) return;
    setState(() => _confirming = true);
    try {
      final colors = Theme.of(context).colorScheme;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Đăng xuất?'),
          content: const Text('Bạn sẽ quay lại màn hình đăng nhập.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Hủy'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: colors.error,
                foregroundColor: colors.onError,
              ),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Xác nhận đăng xuất'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
      await _perform(() async {
        final onSignOut = widget.onSignOut;
        if (onSignOut == null) {
          _message('Bản preview chưa hỗ trợ đăng xuất. Chờ tích hợp Auth TV1.');
          return;
        }
        await onSignOut();
      });
    } finally {
      if (mounted) setState(() => _confirming = false);
    }
  }

  static const _themeOptions = {
    ThemeMode.system: ('Theo hệ thống', PhosphorIconsRegular.circleHalf),
    ThemeMode.light: ('Chế độ sáng', PhosphorIconsRegular.sun),
    ThemeMode.dark: ('Chế độ tối', PhosphorIconsRegular.moon),
  };

  Future<void> _chooseTheme() async {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final selected = await showModalBottomSheet<ThemeMode>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.only(bottom: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Text(
                  'Chọn chế độ giao diện',
                  style: theme.textTheme.titleLarge,
                ),
              ),
              for (final entry in _themeOptions.entries)
                Semantics(
                  selected: entry.key == widget.themeController.themeMode,
                  inMutuallyExclusiveGroup: true,
                  child: ListTile(
                    leading: AppIconBadge(
                      icon: entry.value.$2,
                      size: 36,
                      iconSize: 18,
                      backgroundColor:
                          entry.key == widget.themeController.themeMode
                          ? colors.primaryContainer
                          : colors.surfaceContainer,
                      foregroundColor:
                          entry.key == widget.themeController.themeMode
                          ? colors.primary
                          : colors.onSurfaceVariant,
                    ),
                    title: Text(entry.value.$1),
                    trailing: entry.key == widget.themeController.themeMode
                        ? Icon(
                            PhosphorIconsBold.check,
                            color: colors.primary,
                            size: 18,
                          )
                        : null,
                    onTap: () => Navigator.of(context).pop(entry.key),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    if (selected != null && mounted) await _selectTheme(selected);
  }

  void _open(Widget page) {
    Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) => page));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final cardBg = theme.brightness == Brightness.dark
        ? colors.surfaceContainerLow
        : colors.surfaceContainerLowest;
    final api = widget.contactsApi;
    final systemProfile =
        widget.currentUserProfile ??
        widget.repository?.profileOf(widget.currentUserId);
    return Scaffold(
      appBar: AppBar(title: Text(widget.personal ? 'Cá nhân' : 'Cài đặt')),
      body: SafeArea(
        top: false,
        child: ListenableBuilder(
          listenable: widget.themeController,
          builder: (context, _) {
            final mode = widget.themeController.themeMode;
            final disabled =
                _busy || _confirming || widget.themeController.isSaving;
            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
              children: [
                if (widget.personal) ...[
                  StreamBuilder(
                    stream: _profile,
                    builder: (context, snapshot) {
                      final profile = snapshot.data;
                      final name =
                          profile?.displayName ??
                          systemProfile?.displayName ??
                          api?.currentUser?.displayName ??
                          'Sinh viên';
                      final className = profile?.className.trim() ?? '';
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Material(
                            color: cardBg,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                              side: BorderSide(color: colors.outlineVariant),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: InkWell(
                              onTap: disabled || widget.onOpenProfile == null
                                  ? null
                                  : _openProfile,
                              child: Padding(
                                padding: const EdgeInsets.all(14),
                                child: Row(
                                  children: [
                                    if (api == null)
                                      MemberAvatar(
                                        avatarId:
                                            systemProfile?.avatarId ??
                                            UserProfile.defaultAvatarId,
                                        displayName: name,
                                        uid: widget.currentUserId,
                                        radius: 26,
                                      )
                                    else
                                      StudentAvatar(
                                        avatarId:
                                            profile?.avatarId ??
                                            UserProfile.defaultAvatarId,
                                        api: api,
                                        uid: widget.currentUserId,
                                        radius: 26,
                                      ),
                                    const SizedBox(width: 14),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            name,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: theme.textTheme.titleLarge
                                                ?.copyWith(fontSize: 18),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            className.isEmpty
                                                ? 'Sinh viên'
                                                : className,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: theme.textTheme.bodySmall,
                                          ),
                                        ],
                                      ),
                                    ),
                                    if (widget.onOpenProfile != null)
                                      Icon(
                                        PhosphorIconsRegular.caretRight,
                                        size: 16,
                                        color: colors.onSurfaceVariant,
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 20),
                          const AppSectionHeader(title: 'Tài khoản và hồ sơ'),
                          AppGroupedCard(
                            dividerIndent: 58,
                            backgroundColor: cardBg,
                            children: [
                              _SettingsTile(
                                PhosphorIconsRegular.user,
                                'Hồ sơ sinh viên',
                                onTap: disabled || widget.onOpenProfile == null
                                    ? null
                                    : _openProfile,
                              ),
                              if (api != null) ...[
                                _SettingsTile(
                                  PhosphorIconsRegular.pencilSimple,
                                  'Chỉnh sửa hồ sơ',
                                  onTap: profile == null
                                      ? null
                                      : () => _open(
                                          auth.EditProfileScreen(
                                            api: api,
                                            profile: profile,
                                          ),
                                        ),
                                ),
                                _SettingsTile(
                                  PhosphorIconsRegular.qrCode,
                                  'Mã QR của tôi',
                                  onTap: profile == null
                                      ? null
                                      : () => _open(
                                          auth.ProfileQrScreen(
                                            profile: profile,
                                            api: api,
                                          ),
                                        ),
                                ),
                              ],
                              if (api is auth.AuthContactsEnhancements &&
                                  (api as auth.AuthContactsEnhancements)
                                      .supportsAccountSecurity)
                                _SettingsTile(
                                  PhosphorIconsRegular.shieldCheck,
                                  'An toàn tài khoản',
                                  subtitle: 'Email và mật khẩu',
                                  onTap: () => _open(
                                    auth.AccountSecurityScreen(api: api!),
                                  ),
                                ),
                            ],
                          ),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 20),
                ],
                const AppSectionHeader(title: 'Giao diện và ứng dụng'),
                AppGroupedCard(
                  dividerIndent: 58,
                  backgroundColor: cardBg,
                  children: [
                    _SettingsTile(
                      PhosphorIconsRegular.palette,
                      'Giao diện',
                      subtitle: _themeOptions[mode]!.$1,
                      onTap: disabled ? null : _chooseTheme,
                    ),
                    ListenableBuilder(
                      listenable: HomeBannerStore.instance,
                      builder: (context, _) {
                        final bytes = HomeBannerStore.instance.peek(
                          widget.currentUserId,
                        );
                        return _SettingsTile(
                          PhosphorIconsRegular.image,
                          'Ảnh nền trang chủ',
                          subtitle: bytes == null
                              ? 'Ảnh đã lưu cho bố cục cũ'
                              : 'Xem và quản lý ảnh đã lưu',
                          onTap: disabled || _pickingBanner
                              ? null
                              : _openBannerMenu,
                        );
                      },
                    ),
                    _SettingsTile(
                      PhosphorIconsRegular.arrowCircleUp,
                      'Cập nhật ứng dụng',
                      subtitle: _checkingUpdate
                          ? 'Đang kiểm tra…'
                          : 'GitHub Releases',
                      onTap: disabled || _checkingUpdate
                          ? null
                          : _checkForUpdates,
                    ),
                  ],
                ),
                if (widget.personal && widget.onSignOut != null) ...[
                  const SizedBox(height: 20),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: colors.error,
                      side: BorderSide(
                        color: colors.error.withValues(alpha: 0.35),
                      ),
                    ),
                    onPressed: disabled ? null : _signOut,
                    icon: const Icon(PhosphorIconsRegular.signOut, size: 19),
                    label: const Text('Đăng xuất'),
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

class _SettingsTile extends StatelessWidget {
  const _SettingsTile(this.icon, this.label, {this.subtitle, this.onTap});

  final IconData icon;
  final String label;
  final String? subtitle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 3),
      leading: AppIconBadge(icon: icon, size: 34, iconSize: 18, radius: 9),
      title: Text(
        label,
        style: theme.textTheme.titleSmall?.copyWith(fontSize: 15),
      ),
      subtitle: subtitle == null ? null : Text(subtitle!),
      trailing: Icon(
        PhosphorIconsRegular.caretRight,
        size: 16,
        color: colors.onSurfaceVariant,
      ),
      enabled: onTap != null,
      onTap: onTap,
    );
  }
}

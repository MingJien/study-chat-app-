import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../core/update/app_updater.dart';
import '../../../core/update/update_dialog.dart';
import '../data/home_banner_store.dart';
import '../data/room_repository.dart';
import '../data/theme_controller.dart';
import '../domain/study_room_models.dart';
import 'member_avatar.dart';
import 'study_community_decorations.dart';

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
  });

  final ThemeController themeController;
  final String currentUserId;
  final UserProfile? currentUserProfile;
  final RoomRepository? repository;
  final OpenUserProfile? onOpenProfile;
  final Future<void> Function()? onSignOut;
  final Future<Uint8List?> Function()? pickBannerPhoto;
  final AppUpdater? updater;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _busy = false;
  bool _confirming = false;
  bool _pickingBanner = false;
  bool _checkingUpdate = false;
  AppUpdater? _ownedUpdater;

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
    HomeBannerStore.instance.load(widget.currentUserId);
  }

  @override
  void didUpdateWidget(covariant SettingsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.currentUserId != widget.currentUserId) {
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
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(PhosphorIconsRegular.images),
              title: const Text('Chọn ảnh nền mới'),
              onTap: () {
                Navigator.of(sheetContext).pop();
                _pickBanner();
              },
            ),
            ListTile(
              leading: Icon(
                PhosphorIconsRegular.trash,
                color: theme.colorScheme.error,
              ),
              title: Text(
                'Xóa ảnh nền',
                style: TextStyle(color: theme.colorScheme.error),
              ),
              onTap: () async {
                Navigator.of(sheetContext).pop();
                await HomeBannerStore.instance.save(widget.currentUserId, null);
                _message('Đã xóa ảnh nền.');
              },
            ),
          ],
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final profile =
        widget.currentUserProfile ??
        widget.repository?.profileOf(widget.currentUserId);
    final displayName =
        profile?.displayName ??
        widget.repository?.displayNameOf(widget.currentUserId) ??
        'Người dùng ẩn danh';
    final avatarId = profile?.avatarId ?? UserProfile.defaultAvatarId;

    return Scaffold(
      appBar: AppBar(title: const Text('Cài đặt')),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: widget.themeController,
          builder: (context, child) {
            final currentMode = widget.themeController.themeMode;
            final disabled =
                _busy || _confirming || widget.themeController.isSaving;

            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: studyCommunityCardDecoration(
                    theme,
                    highlighted: true,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          MemberAvatar(
                            avatarId: avatarId,
                            displayName: displayName,
                            uid: widget.currentUserId,
                            radius: 22,
                            useAssetImage: true,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  displayName,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: theme.colorScheme.secondaryContainer,
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Text(
                                    'Tài khoản sinh viên',
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: theme
                                          .colorScheme
                                          .onSecondaryContainer,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(44, 40),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        onPressed: disabled ? null : _openProfile,
                        icon: const Icon(PhosphorIconsRegular.user, size: 18),
                        label: const Text('Xem hồ sơ'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'Giao diện ứng dụng',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  decoration: studyCommunityCardDecoration(theme),
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    children: [
                      _ThemeOptionRow(
                        mode: ThemeMode.system,
                        icon: PhosphorIconsRegular.circleHalf,
                        label: 'Theo hệ thống',
                        subtitle: 'Tự động theo cài đặt thiết bị',
                        selected: currentMode == ThemeMode.system,
                        disabled: disabled,
                        onTap: () => _selectTheme(ThemeMode.system),
                      ),
                      const Divider(height: 1),
                      _ThemeOptionRow(
                        mode: ThemeMode.light,
                        icon: PhosphorIconsRegular.sun,
                        label: 'Chế độ sáng',
                        subtitle: 'Nền sáng, dễ đọc ban ngày',
                        selected: currentMode == ThemeMode.light,
                        disabled: disabled,
                        onTap: () => _selectTheme(ThemeMode.light),
                      ),
                      const Divider(height: 1),
                      _ThemeOptionRow(
                        mode: ThemeMode.dark,
                        icon: PhosphorIconsRegular.moon,
                        label: 'Chế độ tối',
                        subtitle: 'Dịu mắt khi học buổi tối',
                        selected: currentMode == ThemeMode.dark,
                        disabled: disabled,
                        onTap: () => _selectTheme(ThemeMode.dark),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                ListenableBuilder(
                  listenable: HomeBannerStore.instance,
                  builder: (context, child) {
                    final bannerBytes = HomeBannerStore.instance.peek(
                      widget.currentUserId,
                    );
                    final hasBanner = bannerBytes != null;
                    final bannerDisabled = disabled || _pickingBanner;
                    return Container(
                      decoration: studyCommunityCardDecoration(theme),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: bannerDisabled ? null : _openBannerMenu,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          child: Row(
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(10),
                                child: SizedBox(
                                  width: 44,
                                  height: 44,
                                  child: hasBanner
                                      ? Image.memory(
                                          bannerBytes,
                                          fit: BoxFit.cover,
                                          gaplessPlayback: true,
                                        )
                                      : ColoredBox(
                                          color: theme
                                              .colorScheme
                                              .surfaceContainerHigh,
                                          child: Icon(
                                            PhosphorIconsRegular.image,
                                            size: 20,
                                            color: theme
                                                .colorScheme
                                                .onSurfaceVariant,
                                          ),
                                        ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Ảnh nền trang chủ',
                                      style: theme.textTheme.titleSmall
                                          ?.copyWith(
                                            fontWeight: FontWeight.w600,
                                          ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      hasBanner
                                          ? 'Đang dùng ảnh tùy chỉnh'
                                          : 'Chưa đặt ảnh nền',
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                            color: theme
                                                .colorScheme
                                                .onSurfaceVariant,
                                          ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              IconButton(
                                tooltip: 'Đổi ảnh nền',
                                onPressed: bannerDisabled
                                    ? null
                                    : _openBannerMenu,
                                icon: const Icon(
                                  PhosphorIconsRegular.camera,
                                  size: 20,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: theme.colorScheme.error,
                    side: BorderSide(
                      color: theme.colorScheme.error.withValues(alpha: 0.45),
                    ),
                    minimumSize: const Size(44, 42),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  onPressed: disabled ? null : _signOut,
                  icon: const Icon(PhosphorIconsRegular.signOut, size: 18),
                  label: const Text('Đăng xuất'),
                ),
                const SizedBox(height: 12),
                Card(
                  margin: EdgeInsets.zero,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          PhosphorIconsRegular.arrowCircleUp,
                          size: 22,
                          color: theme.colorScheme.primary,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Cập nhật ứng dụng',
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Kiểm tra phiên bản mới từ GitHub Releases',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        FilledButton.tonal(
                          onPressed: disabled || _checkingUpdate
                              ? null
                              : _checkForUpdates,
                          child: _checkingUpdate
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Text('Kiểm tra'),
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
    );
  }
}

class _ThemeOptionRow extends StatelessWidget {
  const _ThemeOptionRow({
    required this.mode,
    required this.icon,
    required this.label,
    required this.subtitle,
    required this.selected,
    required this.disabled,
    required this.onTap,
  });

  final ThemeMode mode;
  final IconData icon;
  final String label;
  final String subtitle;
  final bool selected;
  final bool disabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      selected: selected,
      button: true,
      child: InkWell(
        onTap: disabled ? null : onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            children: [
              Icon(
                icon,
                size: 20,
                color: selected
                    ? theme.colorScheme.primary
                    : theme.colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        fontWeight: selected
                            ? FontWeight.w600
                            : FontWeight.w400,
                      ),
                    ),
                    Text(
                      subtitle,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Icon(
                selected
                    ? PhosphorIconsFill.radioButton
                    : PhosphorIconsRegular.circle,
                color: selected
                    ? theme.colorScheme.primary
                    : theme.colorScheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

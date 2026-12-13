import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../core/widgets/app_surfaces.dart';
import '../../../core/widgets/profile_cover.dart';
import '../domain/contracts.dart';
import '../domain/models.dart';
import '../domain/enhancements.dart';
import 'account_screens.dart';
import 'avatar_picker.dart';
import 'qr_screens.dart';
import 'widgets.dart';

typedef OpenDirectChat = Future<void> Function(String peerUid);

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({
    super.key,
    required this.api,
    required this.uid,
    this.onMessage,
    this.onBeforeAddContact,
    this.onEdit,
    this.onSignOut,
    this.onSettings,
    this.showAccountActions = true,
    this.wrapOwnHeader,
  });
  final AuthContactsApi api;
  final String uid;
  final OpenDirectChat? onMessage;
  final Future<void> Function(String uid)? onBeforeAddContact;
  final VoidCallback? onEdit;
  final Future<void> Function()? onSignOut;
  final VoidCallback? onSettings;
  final bool showAccountActions;
  final Widget Function(Widget child)? wrapOwnHeader;
  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  late Stream<StudentProfile?> _profile;
  bool _busy = false;
  bool _saved = false;
  String? _contactError;
  int _profileGeneration = 0;
  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant ProfileScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.api != widget.api || oldWidget.uid != widget.uid) {
      _profileGeneration++;
      _busy = false;
      _saved = false;
      _contactError = null;
      _load();
    }
  }

  void _load() {
    _profile = widget.api.watchUserProfile(widget.uid);
    _checkSaved();
  }

  Future<void> _checkSaved() async {
    final owner = widget.api.currentUser?.uid;
    final uid = widget.uid;
    if (owner == null || owner == uid) return;
    final generation = _profileGeneration;
    try {
      final contacts = await widget.api.getContacts(owner);
      if (mounted && generation == _profileGeneration) {
        setState(() {
          _saved = contacts.contacts.any((c) => c.profile.uid == uid);
          _contactError = null;
        });
      }
    } catch (error) {
      if (mounted && generation == _profileGeneration) {
        setState(() => _contactError = errorText(error));
      }
    }
  }

  Future<void> _contact() async {
    if (_busy) return;
    final generation = _profileGeneration;
    final uid = widget.uid;
    final removing = _saved;
    if (removing) {
      final colors = Theme.of(context).colorScheme;
      final confirm = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Xóa khỏi danh bạ?'),
          content: const Text('Lịch sử trò chuyện vẫn được giữ nguyên.'),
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
              child: const Text('Xóa liên hệ'),
            ),
          ],
        ),
      );
      if (confirm != true || !mounted || generation != _profileGeneration) {
        return;
      }
    }
    setState(() => _busy = true);
    try {
      if (removing) {
        await widget.api.removeContact(uid);
      } else {
        if (widget.onBeforeAddContact != null) {
          await widget.onBeforeAddContact!(uid);
          if (!mounted || generation != _profileGeneration) return;
        }
        await widget.api.addContact(uid);
      }
      if (mounted && generation == _profileGeneration) {
        setState(() => _saved = !removing);
        showModuleMessage(
          context,
          removing ? 'Đã xóa liên hệ.' : 'Đã thêm vào danh bạ.',
        );
      }
    } catch (error) {
      if (mounted && generation == _profileGeneration) {
        showModuleMessage(context, errorText(error));
      }
    } finally {
      if (mounted && generation == _profileGeneration) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _message() async {
    if (_busy || widget.onMessage == null) return;
    final generation = _profileGeneration;
    setState(() => _busy = true);
    try {
      await widget.onMessage!(widget.uid);
    } catch (error) {
      if (mounted && generation == _profileGeneration) {
        showModuleMessage(context, errorText(error));
      }
    } finally {
      if (mounted && generation == _profileGeneration) {
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final cardBg = theme.brightness == Brightness.dark
        ? colors.surfaceContainerLow
        : colors.surfaceContainerLowest;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Hồ sơ cá nhân'),
        actions: [
          if (widget.onSettings != null)
            IconButton(
              tooltip: 'Cài đặt',
              icon: const Icon(PhosphorIconsRegular.gear),
              onPressed: widget.onSettings,
            ),
        ],
      ),
      body: ModuleBody(
        child: ListView(
          padding: const EdgeInsets.only(top: 4, bottom: 28),
          children: [
            ConnectionBanner(api: widget.api),
            StreamBuilder<StudentProfile?>(
              key: ValueKey((widget.api, widget.uid)),
              stream: _profile,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return StateMessage(
                    icon: PhosphorIconsRegular.warningCircle,
                    title: 'Chưa thể tải hồ sơ',
                    message: errorText(snapshot.error),
                    action: OutlinedButton(
                      onPressed: () => setState(_load),
                      child: const Text('Thử lại'),
                    ),
                  );
                }
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Padding(
                    padding: EdgeInsets.all(48),
                    child: Center(child: CircularProgressIndicator()),
                  );
                }
                final profile = snapshot.data;
                if (profile == null) {
                  return const StateMessage(
                    icon: PhosphorIconsRegular.userMinus,
                    title: 'Chưa có hồ sơ',
                    message: 'Người này chưa hoàn tất thông tin cá nhân.',
                  );
                }
                final own = profile.uid == widget.api.currentUser?.uid;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _ProfileHeader(
                      profile: profile,
                      api: widget.api,
                      wrap: own ? widget.wrapOwnHeader : null,
                    ),
                    const SizedBox(height: 14),
                    Container(
                      decoration: BoxDecoration(
                        color: cardBg,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: colors.outlineVariant),
                      ),
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (own) ...[
                            _InfoRow(
                              PhosphorIconsRegular.at,
                              'Email',
                              profile.email,
                            ),
                            const SizedBox(height: 14),
                            Divider(color: colors.outlineVariant, height: 1),
                            const SizedBox(height: 14),
                          ],
                          _InfoRow(
                            PhosphorIconsRegular.graduationCap,
                            'Lớp / ngành',
                            profile.className.isEmpty
                                ? 'Chưa cập nhật'
                                : profile.className,
                          ),
                          if (own) ...[
                            const SizedBox(height: 14),
                            Divider(color: colors.outlineVariant, height: 1),
                            const SizedBox(height: 14),
                            _InfoRow(
                              PhosphorIconsRegular.textAlignLeft,
                              'Giới thiệu',
                              profile.bio.isEmpty
                                  ? 'Chưa có lời giới thiệu.'
                                  : profile.bio,
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (own && !widget.showAccountActions) ...[
                      const SizedBox(height: 12),
                      AppGroupedCard(
                        dividerIndent: 48,
                        backgroundColor: cardBg,
                        children: [
                          ListTile(
                            dense: true,
                            visualDensity: VisualDensity.compact,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 3,
                            ),
                            leading: Icon(
                              PhosphorIconsRegular.qrCode,
                              size: 20,
                              color: colors.onSurfaceVariant,
                            ),
                            title: Text(
                              'Mã QR của tôi',
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontSize: 15,
                              ),
                            ),
                            trailing: Icon(
                              PhosphorIconsRegular.caretRight,
                              size: 16,
                              color: colors.onSurfaceVariant,
                            ),
                            onTap: () => Navigator.of(context).push<void>(
                              MaterialPageRoute(
                                builder: (_) => ProfileQrScreen(
                                  profile: profile,
                                  api: widget.api,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 20),
                    if (own && widget.showAccountActions) ...[
                      BusyButton(
                        busy: _busy,
                        label: 'Chỉnh sửa hồ sơ',
                        icon: PhosphorIconsRegular.pencilSimple,
                        onPressed:
                            widget.onEdit ??
                            () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => EditProfileScreen(
                                  api: widget.api,
                                  profile: profile,
                                ),
                              ),
                            ),
                      ),
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                        onPressed: _busy
                            ? null
                            : () => Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => ProfileQrScreen(
                                    profile: profile,
                                    api: widget.api,
                                  ),
                                ),
                              ),
                        icon: const Icon(PhosphorIconsRegular.qrCode, size: 19),
                        label: const Text('Chia sẻ QR hồ sơ'),
                      ),
                      if (widget.api is AuthContactsEnhancements &&
                          (widget.api as AuthContactsEnhancements)
                              .supportsAccountSecurity) ...[
                        const SizedBox(height: 10),
                        OutlinedButton.icon(
                          onPressed: _busy
                              ? null
                              : () => Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) =>
                                        AccountSecurityScreen(api: widget.api),
                                  ),
                                ),
                          icon: const Icon(
                            PhosphorIconsRegular.shieldCheck,
                            size: 19,
                          ),
                          label: const Text(
                            'An toàn tài khoản · Email và mật khẩu',
                          ),
                        ),
                      ],
                      const SizedBox(height: 10),
                      OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: colors.error,
                          side: BorderSide(
                            color: colors.error.withValues(alpha: 0.35),
                          ),
                        ),
                        onPressed: _busy
                            ? null
                            : () async {
                                final leave = await showDialog<bool>(
                                  context: context,
                                  builder: (context) => AlertDialog(
                                    title: const Text('Đăng xuất tài khoản?'),
                                    content: const Text(
                                      'Bạn có thể đăng nhập lại bất cứ lúc nào.',
                                    ),
                                    actions: [
                                      TextButton(
                                        onPressed: () =>
                                            Navigator.pop(context, false),
                                        child: const Text('Hủy'),
                                      ),
                                      FilledButton(
                                        style: FilledButton.styleFrom(
                                          backgroundColor: colors.error,
                                          foregroundColor: colors.onError,
                                        ),
                                        onPressed: () =>
                                            Navigator.pop(context, true),
                                        child: const Text('Đăng xuất'),
                                      ),
                                    ],
                                  ),
                                );
                                if (leave != true || !mounted) return;
                                setState(() => _busy = true);
                                try {
                                  await (widget.onSignOut ??
                                      widget.api.signOut)();
                                } catch (error) {
                                  if (context.mounted) {
                                    showModuleMessage(
                                      context,
                                      errorText(error),
                                    );
                                  }
                                } finally {
                                  if (mounted) setState(() => _busy = false);
                                }
                              },
                        child: const Text('Đăng xuất'),
                      ),
                    ] else if (!own) ...[
                      if (widget.onMessage != null) ...[
                        BusyButton(
                          busy: _busy,
                          label: 'Nhắn tin',
                          onPressed: _message,
                          icon: PhosphorIconsRegular.chatCircle,
                        ),
                        const SizedBox(height: 10),
                      ],
                      OutlinedButton.icon(
                        style: _saved
                            ? OutlinedButton.styleFrom(
                                foregroundColor: colors.error,
                                side: BorderSide(
                                  color: colors.error.withValues(alpha: 0.35),
                                ),
                              )
                            : null,
                        onPressed: _busy ? null : _contact,
                        icon: Icon(
                          _saved
                              ? PhosphorIconsRegular.userMinus
                              : PhosphorIconsRegular.userPlus,
                          size: 19,
                        ),
                        label: Text(
                          _saved ? 'Xóa khỏi danh bạ' : 'Thêm vào danh bạ',
                        ),
                      ),
                      if (_contactError != null)
                        TextButton(
                          onPressed: _checkSaved,
                          child: Text('$_contactError Thử lại'),
                        ),
                      if (_saved &&
                          widget.api is AuthContactsEnhancements &&
                          (widget.api as AuthContactsEnhancements)
                              .supportsContactPreferences) ...[
                        const SizedBox(height: 12),
                        ContactPreferencePanel(
                          api: widget.api,
                          contactUid: widget.uid,
                        ),
                      ],
                    ],
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _ProfileHeader extends StatelessWidget {
  const _ProfileHeader({required this.profile, required this.api, this.wrap});
  final StudentProfile profile;
  final AuthContactsApi api;
  final Widget Function(Widget child)? wrap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    if (wrap != null) {
      return KeyedSubtree(
        key: const ValueKey('profile-header'),
        child: ProfileCover(
          uid: profile.uid,
          avatar: StudentAvatar(
            avatarId: profile.avatarId,
            api: api,
            uid: profile.uid,
            radius: 30,
          ),
          title: profile.displayName,
          subtitle: '@${profile.handle}',
          child: const SizedBox.shrink(),
        ),
      );
    }
    final cardBg = theme.brightness == Brightness.dark
        ? colors.surfaceContainerLow
        : colors.surfaceContainerLowest;
    return KeyedSubtree(
      key: const ValueKey('profile-header'),
      child: Material(
        color: cardBg,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: colors.outlineVariant),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              StudentAvatar(
                avatarId: profile.avatarId,
                api: api,
                uid: profile.uid,
                radius: 28,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      profile.displayName,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontSize: 20,
                        fontWeight: FontWeight.w600,
                        color: colors.onSurface,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '@${profile.handle}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow(this.icon, this.label, this.value);
  final IconData icon;
  final String label;
  final String value;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Icon(icon, size: 20, color: colors.onSurfaceVariant),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 2),
              SelectableText(value, style: theme.textTheme.bodyLarge),
            ],
          ),
        ),
      ],
    );
  }
}

class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({
    super.key,
    required this.api,
    required this.profile,
    this.pickPhoto,
  });
  final AuthContactsApi api;
  final StudentProfile profile;
  final Future<String?> Function()? pickPhoto;
  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.profile.displayName);
  late final _id = TextEditingController(text: widget.profile.handle);
  late final _className = TextEditingController(text: widget.profile.className);
  late final _bio = TextEditingController(text: widget.profile.bio);
  late String _avatar = widget.profile.avatarId;
  AvatarPhotoChange? _photoChange;
  bool _pickingPhoto = false;
  bool get _supportsPhotos {
    final api = widget.api;
    return api is StudentAvatarPhotos &&
        (api as StudentAvatarPhotos).supportsAvatarPhotos;
  }

  bool _busy = false;
  String? _error;
  @override
  void dispose() {
    _name.dispose();
    _id.dispose();
    _className.dispose();
    _bio.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy || _pickingPhoto || !_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.api.updateOwnProfile(
        ProfileDraft(
          displayName: _name.text,
          avatarId: _avatar,
          className: _className.text,
          bio: _bio.text,
          photoChange: _photoChange,
          publicId: _id.text.trim() == widget.profile.handle ? null : _id.text,
        ),
      );
      if (mounted) Navigator.of(context).pop();
    } catch (error) {
      if (mounted) setState(() => _error = errorText(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickPhoto() async {
    if (_busy || _pickingPhoto) return;
    setState(() {
      _pickingPhoto = true;
      _error = null;
    });
    try {
      final photo = await (widget.pickPhoto ?? pickStudentAvatar)();
      if (mounted && photo != null) {
        setState(() => _photoChange = AvatarPhotoChange(photo));
      }
    } catch (error) {
      if (mounted) {
        showModuleMessage(
          context,
          error is AuthContactsException
              ? error.message
              : 'Không thể mở ảnh. Hãy thử chọn ảnh khác.',
        );
      }
    } finally {
      if (mounted) setState(() => _pickingPhoto = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final cardBg = theme.brightness == Brightness.dark
        ? colors.surfaceContainerLow
        : colors.surfaceContainerLowest;
    return Scaffold(
      appBar: AppBar(title: const Text('Chỉnh sửa hồ sơ')),
      body: ModuleBody(
        child: Form(
          key: _form,
          child: ListView(
            padding: const EdgeInsets.only(top: 4, bottom: 32),
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: colors.outlineVariant),
                ),
                child: Column(
                  children: [
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(
                        'Ảnh đại diện',
                        style: theme.textTheme.titleSmall,
                      ),
                    ),
                    const SizedBox(height: 14),
                    if (_supportsPhotos) ...[
                      Center(
                        child: SizedBox(
                          width: 104,
                          height: 98,
                          child: Stack(
                            alignment: Alignment.topCenter,
                            children: [
                              Semantics(
                                label: 'Ảnh đại diện hiện tại',
                                container: true,
                                child: StudentAvatar(
                                  avatarId: _avatar,
                                  api: widget.api,
                                  uid: widget.profile.uid,
                                  radius: 42,
                                  preview: _photoChange,
                                ),
                              ),
                              Positioned(
                                right: 0,
                                bottom: 0,
                                child: IconButton.filled(
                                  tooltip: _pickingPhoto
                                      ? 'Đang mở ảnh…'
                                      : 'Đổi ảnh đại diện',
                                  onPressed: _busy || _pickingPhoto
                                      ? null
                                      : _pickPhoto,
                                  style: IconButton.styleFrom(
                                    minimumSize: const Size.square(40),
                                    padding: const EdgeInsets.all(8),
                                    tapTargetSize: MaterialTapTargetSize.padded,
                                    side: BorderSide(color: cardBg, width: 2),
                                  ),
                                  icon: _pickingPhoto
                                      ? const SizedBox.square(
                                          dimension: 16,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                          ),
                                        )
                                      : const Icon(
                                          PhosphorIconsRegular.images,
                                          size: 18,
                                        ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                    ],
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 12,
                      runSpacing: 10,
                      children: ProfileValidation.avatarIds
                          .map(
                            (id) => Semantics(
                              selected: _avatar == id,
                              button: true,
                              label:
                                  'Chọn ảnh đại diện ${ProfileValidation.avatarIds.indexOf(id) + 1}',
                              child: InkWell(
                                borderRadius: BorderRadius.circular(40),
                                onTap: _busy || _pickingPhoto
                                    ? null
                                    : () => setState(() {
                                        _avatar = id;
                                        if (_supportsPhotos) {
                                          _photoChange =
                                              const AvatarPhotoChange(null);
                                        }
                                      }),
                                child: Container(
                                  padding: const EdgeInsets.all(3),
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      width: 2.5,
                                      color: _avatar == id
                                          ? colors.primary
                                          : Colors.transparent,
                                    ),
                                  ),
                                  child: StudentAvatar(
                                    avatarId: id,
                                    radius: 26,
                                  ),
                                ),
                              ),
                            ),
                          )
                          .toList(),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              TextFormField(
                controller: _name,
                enabled: !_busy,
                maxLength: 50,
                validator: ProfileValidation.name,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  labelText: 'Tên hiển thị',
                  helperText: 'Tối đa 3 lần đổi trong 30 ngày.',
                ),
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _id,
                enabled: !_busy,
                autocorrect: false,
                textInputAction: TextInputAction.next,
                validator: (value) => value?.trim() == widget.profile.handle
                    ? null
                    : ProfileValidation.publicId(value ?? ''),
                decoration: const InputDecoration(
                  labelText: 'Username',
                  prefixText: '@',
                  helperText: 'Tối đa 2 lần đổi trong 30 ngày.',
                ),
              ),
              const SizedBox(height: 14),
              TextFormField(
                initialValue: widget.profile.email,
                enabled: false,
                decoration: const InputDecoration(
                  labelText: 'Email',
                  helperText: 'Email gắn với tài khoản đăng nhập.',
                ),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _className,
                enabled: !_busy,
                maxLength: 50,
                validator: ProfileValidation.className,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  labelText: 'Lớp / ngành (không bắt buộc)',
                ),
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _bio,
                enabled: !_busy,
                maxLength: 150,
                validator: ProfileValidation.bio,
                minLines: 3,
                maxLines: 5,
                decoration: const InputDecoration(
                  labelText: 'Giới thiệu (không bắt buộc)',
                  alignLabelWithHint: true,
                ),
              ),
              if (_error != null)
                Semantics(
                  container: true,
                  liveRegion: true,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 8, bottom: 12),
                    child: Text(_error!, style: TextStyle(color: colors.error)),
                  ),
                ),
              const SizedBox(height: 16),
              BusyButton(
                busy: _busy,
                label: 'Lưu thay đổi',
                onPressed: _pickingPhoto ? null : _save,
                icon: PhosphorIconsRegular.check,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Same profile screen; route UID only, never a conversation ID.
typedef ContactDetailScreen = ProfileScreen;

class ContactPreferencePanel extends StatefulWidget {
  const ContactPreferencePanel({
    super.key,
    required this.api,
    required this.contactUid,
  });
  final AuthContactsApi api;
  final String contactUid;
  @override
  State<ContactPreferencePanel> createState() => _ContactPreferencePanelState();
}

class _ContactPreferencePanelState extends State<ContactPreferencePanel> {
  late final _stream = accountFeatures(widget.api).watchContactPreferences();
  final _note = TextEditingController();
  bool _saving = false;
  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _save({bool? favorite, String? note}) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await accountFeatures(widget.api).saveContactPreference(
        widget.contactUid,
        favorite: favorite,
        note: note,
      );
      if (mounted) showModuleMessage(context, 'Đã lưu trên thiết bị của bạn.');
    } catch (error) {
      if (mounted) showModuleMessage(context, errorText(error));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _edit(String value) async {
    _note.text = value;
    final result = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Ghi chú riêng'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Chỉ lưu trên thiết bị này, tách riêng theo tài khoản.',
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _note,
                maxLength: 300,
                minLines: 3,
                maxLines: 6,
                decoration: const InputDecoration(
                  labelText: 'Ghi chú cho bạn học',
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, _note.text),
            child: const Text('Lưu ghi chú'),
          ),
        ],
      ),
    );
    if (result != null) await _save(note: result);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final cardBg = theme.brightness == Brightness.dark
        ? colors.surfaceContainerLow
        : colors.surfaceContainerLowest;
    return StreamBuilder<Map<String, ContactPreference>>(
      stream: _stream,
      builder: (context, snapshot) {
        final value =
            snapshot.data?[widget.contactUid] ?? const ContactPreference();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SectionLabel(
              'Danh bạ của riêng bạn',
              'Yêu thích và ghi chú không thay đổi hồ sơ công khai.',
            ),
            OutlinedButton.icon(
              style: value.favorite
                  ? OutlinedButton.styleFrom(
                      backgroundColor: colors.primaryContainer.withValues(
                        alpha: 0.45,
                      ),
                      foregroundColor: colors.primary,
                      side: BorderSide(
                        color: colors.primary.withValues(alpha: 0.35),
                      ),
                    )
                  : null,
              onPressed: _saving
                  ? null
                  : () => _save(favorite: !value.favorite),
              icon: Icon(
                value.favorite
                    ? PhosphorIconsFill.star
                    : PhosphorIconsRegular.star,
                size: 18,
              ),
              label: Text(
                value.favorite ? 'Đã thêm vào yêu thích' : 'Thêm vào yêu thích',
              ),
            ),
            if (value.note.isNotEmpty)
              Container(
                margin: const EdgeInsets.only(top: 12),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: colors.outlineVariant),
                ),
                child: Text(value.note, style: theme.textTheme.bodyMedium),
              ),
            const SizedBox(height: 8),
            TextButton.icon(
              onPressed: _saving ? null : () => _edit(value.note),
              icon: const Icon(PhosphorIconsRegular.notePencil, size: 18),
              label: Text(
                value.note.isEmpty ? 'Thêm ghi chú riêng' : 'Sửa ghi chú riêng',
              ),
            ),
            if (snapshot.hasError)
              Semantics(
                container: true,
                liveRegion: true,
                child: Text(
                  errorText(snapshot.error),
                  style: TextStyle(color: colors.error),
                ),
              ),
          ],
        );
      },
    );
  }
}

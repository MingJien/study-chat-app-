import 'dart:async';

import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../core/widgets/app_surfaces.dart';
import '../domain/contracts.dart';
import '../domain/models.dart';
import '../domain/enhancements.dart';
import 'widgets.dart';
import 'qr_screens.dart';

class ContactsScreen extends StatefulWidget {
  const ContactsScreen({
    super.key,
    required this.api,
    required this.onOpenProfile,
    this.onSearch,
    this.embedded = false,
  });
  final AuthContactsApi api;
  final ValueChanged<String> onOpenProfile;
  final VoidCallback? onSearch;
  final bool embedded;
  @override
  State<ContactsScreen> createState() => _ContactsScreenState();
}

class _ContactsScreenState extends State<ContactsScreen> {
  final _searchController = TextEditingController();
  StreamSubscription<ContactsSnapshot>? _subscription;
  StreamSubscription<Map<String, ContactPreference>>? _preferencesSubscription;
  Map<String, ContactPreference> _preferences = {};
  final _savingFavorites = <String>{};
  String? _classFilter;
  bool _favoritesOnly = false;
  String _sort = 'favorites';
  AuthContactsEnhancements? get _extras =>
      widget.api is AuthContactsEnhancements
      ? widget.api as AuthContactsEnhancements
      : null;
  List<Contact> _contacts = [];
  bool _loading = true;
  bool _cached = true;
  Object? _error;
  String _filter = '';

  @override
  void initState() {
    super.initState();
    _subscribe();
    if (_extras?.supportsContactPreferences == true) {
      _preferencesSubscription = _extras!.watchContactPreferences().listen(
        (value) {
          if (mounted) setState(() => _preferences = value);
        },
        onError: (Object error) {
          if (mounted) showModuleMessage(context, errorText(error));
        },
      );
    }
  }

  void _subscribe() {
    _subscription?.cancel();
    final uid = widget.api.currentUser?.uid;
    if (uid == null) {
      _loading = false;
      return;
    }
    _subscription = widget.api
        .watchContacts(uid)
        .listen(
          (snapshot) {
            if (mounted) {
              setState(() {
                _contacts = snapshot.contacts;
                if (_classFilter != null &&
                    !_contacts.any(
                      (c) => c.profile.className == _classFilter,
                    )) {
                  _classFilter = null;
                }
                _cached = snapshot.isCached;
                _loading = false;
                _error = null;
              });
            }
          },
          onError: (Object error) {
            if (mounted) {
              setState(() {
                _error = error;
                _loading = false;
              });
            }
          },
        );
  }

  @override
  void dispose() {
    _searchController.dispose();
    _subscription?.cancel();
    _preferencesSubscription?.cancel();
    super.dispose();
  }

  Future<void> _toggleFavorite(String uid) async {
    if (_savingFavorites.contains(uid)) return;
    setState(() => _savingFavorites.add(uid));
    try {
      await _extras!.saveContactPreference(
        uid,
        favorite: !(_preferences[uid]?.favorite ?? false),
      );
    } catch (error) {
      if (mounted) showModuleMessage(context, errorText(error));
    } finally {
      if (mounted) setState(() => _savingFavorites.remove(uid));
    }
  }

  Future<void> _refresh() async {
    final uid = widget.api.currentUser?.uid;
    if (uid == null) return;
    try {
      final value = await widget.api.getContacts(uid);
      if (mounted) {
        setState(() {
          _contacts = value.contacts;
          if (_classFilter != null &&
              !_contacts.any((c) => c.profile.className == _classFilter)) {
            _classFilter = null;
          }
          _cached = value.isCached;
          _error = null;
        });
      }
    } catch (error) {
      if (mounted) setState(() => _error = error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final cardBg = theme.brightness == Brightness.dark
        ? colors.surfaceContainerLow
        : colors.surfaceContainerLowest;
    final filter = foldStudentText(_filter);
    final visible = _contacts
        .where(
          (c) =>
              foldStudentText('${c.profile.displayName} ${c.profile.className}')
                  .contains(filter) &&
              (_classFilter == null || c.profile.className == _classFilter) &&
              (!_favoritesOnly ||
                  (_preferences[c.profile.uid]?.favorite ?? false)),
        )
        .toList();
    visible.sort((a, b) {
      if (_sort == 'favorites') {
        final favoriteA = _preferences[a.profile.uid]?.favorite ?? false;
        final favoriteB = _preferences[b.profile.uid]?.favorite ?? false;
        if (favoriteA != favoriteB) return favoriteA ? -1 : 1;
      }
      final byName = foldStudentText(a.profile.displayName)
          .compareTo(foldStudentText(b.profile.displayName));
      return (byName == 0 ? a.profile.uid.compareTo(b.profile.uid) : byName) *
          (_sort == 'za' ? -1 : 1);
    });
    final classes =
        _contacts
            .map((c) => c.profile.className)
            .where((value) => value.isNotEmpty)
            .toSet()
            .toList()
          ..sort();

    final body = ModuleBody(
      child: RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.only(top: 4, bottom: 32),
          children: [
            ConnectionBanner(api: widget.api),
            TextField(
              controller: _searchController,
              onChanged: (value) => setState(() => _filter = value),
              decoration: InputDecoration(
                hintText: 'Tìm trong danh bạ',
                prefixIcon: const Icon(
                  PhosphorIconsRegular.magnifyingGlass,
                  size: 19,
                ),
                suffixIcon: _filter.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Xóa tìm kiếm',
                        icon: const Icon(PhosphorIconsRegular.x, size: 17),
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _filter = '');
                        },
                      ),
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (classes.isNotEmpty)
                  Semantics(
                    label: 'Lọc theo lớp',
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 38),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: _classFilter != null
                            ? colors.primaryContainer
                            : cardBg,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: _classFilter != null
                              ? colors.primary.withValues(alpha: 0.45)
                              : colors.outlineVariant,
                        ),
                      ),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<String>(
                          isDense: true,
                          icon: Icon(
                            PhosphorIconsRegular.caretDown,
                            size: 14,
                            color: _classFilter != null
                                ? colors.onPrimaryContainer
                                : colors.onSurfaceVariant,
                          ),
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: _classFilter != null
                                ? colors.onPrimaryContainer
                                : colors.onSurface,
                            fontWeight: FontWeight.w600,
                          ),
                          value: classes.contains(_classFilter)
                              ? _classFilter!
                              : '',
                          items: [
                            const DropdownMenuItem(
                              value: '',
                              child: Text('Tất cả lớp'),
                            ),
                            for (final name in classes)
                              DropdownMenuItem(
                                value: name,
                                child: ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    maxWidth: 160,
                                  ),
                                  child: Text(
                                    name,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ),
                          ],
                          onChanged: (value) => setState(
                            () => _classFilter = (value?.isEmpty ?? true)
                                ? null
                                : value,
                          ),
                        ),
                      ),
                    ),
                  ),
                if (_extras?.supportsContactPreferences == true)
                  FilterChip(
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    visualDensity: VisualDensity.compact,
                    label: const Text('Yêu thích'),
                    showCheckmark: false,
                    selected: _favoritesOnly,
                    avatar: Icon(
                      _favoritesOnly
                          ? PhosphorIconsFill.star
                          : PhosphorIconsRegular.star,
                      size: 15,
                      color: _favoritesOnly
                          ? colors.onPrimaryContainer
                          : colors.onSurfaceVariant,
                    ),
                    selectedColor: colors.primaryContainer,
                    backgroundColor: cardBg,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    side: BorderSide(
                      color: _favoritesOnly
                          ? colors.primary.withValues(alpha: 0.45)
                          : colors.outlineVariant,
                    ),
                    onSelected: (value) =>
                        setState(() => _favoritesOnly = value),
                  ),
                PopupMenuButton<String>(
                  initialValue: _sort,
                  tooltip: 'Sắp xếp danh bạ',
                  onSelected: (value) => setState(() => _sort = value),
                  itemBuilder: (_) => const [
                    PopupMenuItem(
                      value: 'favorites',
                      child: Text('Yêu thích trước'),
                    ),
                    PopupMenuItem(value: 'az', child: Text('Tên A–Z')),
                    PopupMenuItem(value: 'za', child: Text('Tên Z–A')),
                  ],
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 38),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: cardBg,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: colors.outlineVariant),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          PhosphorIconsRegular.funnelSimple,
                          size: 16,
                          color: colors.onSurfaceVariant,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          _sort == 'az'
                              ? 'Tên A–Z'
                              : _sort == 'za'
                              ? 'Tên Z–A'
                              : 'Sắp xếp',
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: colors.onSurface,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${_contacts.length} bạn học',
                    style: theme.textTheme.titleSmall,
                  ),
                ),
                if (_cached)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: colors.surfaceContainer,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      'Dữ liệu đã lưu',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            if (_loading)
              const Padding(
                padding: EdgeInsets.all(48),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_error != null)
              StateMessage(
                icon: PhosphorIconsRegular.cloudWarning,
                title: 'Chưa thể đồng bộ',
                message: errorText(_error),
                action: OutlinedButton(
                  onPressed: () {
                    setState(() {
                      _error = null;
                      _loading = true;
                    });
                    _subscribe();
                  },
                  child: const Text('Thử lại'),
                ),
              ),
            if (!_loading && visible.isEmpty && _error == null)
              StateMessage(
                icon: PhosphorIconsRegular.users,
                title:
                    _filter.isEmpty && !_favoritesOnly && _classFilter == null
                    ? 'Danh bạ trống'
                    : 'Chưa tìm thấy bạn học',
                message:
                    _filter.isEmpty && !_favoritesOnly && _classFilter == null
                    ? 'Tìm và lưu bạn học để dễ dàng kết nối lần sau.'
                    : 'Thử tìm bằng tên hoặc lớp khác.',
                action:
                    _filter.isEmpty &&
                        !_favoritesOnly &&
                        _classFilter == null &&
                        widget.onSearch != null
                    ? FilledButton.icon(
                        onPressed: widget.onSearch,
                        icon: const Icon(
                          PhosphorIconsRegular.magnifyingGlass,
                          size: 18,
                        ),
                        label: const Text('Tìm kiếm'),
                      )
                    : null,
              )
            else if (visible.isNotEmpty)
              AppGroupedCard(
                dividerIndent: 68,
                backgroundColor: cardBg,
                children: [
                  for (final contact in visible)
                    StudentTile(
                      profile: contact.profile,
                      api: widget.api,
                      onTap: () => widget.onOpenProfile(contact.profile.uid),
                      favorite:
                          _preferences[contact.profile.uid]?.favorite ?? false,
                      favoriteBusy: _savingFavorites.contains(
                        contact.profile.uid,
                      ),
                      onToggleFavorite:
                          _extras?.supportsContactPreferences == true
                          ? () => _toggleFavorite(contact.profile.uid)
                          : null,
                    ),
                ],
              ),
          ],
        ),
      ),
    );
    if (widget.embedded) return body;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Bạn học'),
        actions: [
          ProfileQrScanButton(onFound: widget.onOpenProfile),
          if (widget.onSearch != null)
            IconButton(
              tooltip: 'Tìm kiếm',
              onPressed: widget.onSearch,
              icon: const Icon(PhosphorIconsRegular.userPlus),
            ),
        ],
      ),
      body: body,
    );
  }
}

class StudentTile extends StatelessWidget {
  const StudentTile({
    super.key,
    required this.profile,
    required this.onTap,
    this.favorite = false,
    this.favoriteBusy = false,
    this.onToggleFavorite,
    this.api,
    this.showId = false,
  });
  final StudentProfile profile;
  final VoidCallback onTap;
  final bool favorite;
  final bool favoriteBusy;
  final VoidCallback? onToggleFavorite;
  final AuthContactsApi? api;
  final bool showId;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return ListTile(
      contentPadding: const EdgeInsets.fromLTRB(14, 4, 8, 4),
      leading: StudentAvatar(
        avatarId: profile.avatarId,
        api: api,
        uid: profile.uid,
        radius: 21,
      ),
      title: Text(
        profile.displayName,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.titleSmall?.copyWith(fontSize: 15),
      ),
      subtitle: Text(
        profile.className.isNotEmpty && !showId
            ? '@${profile.handle} · ${profile.className}'
            : '@${profile.handle}',
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.bodySmall?.copyWith(
          color: colors.onSurfaceVariant,
        ),
      ),
      trailing: onToggleFavorite == null
          ? Icon(
              PhosphorIconsRegular.caretRight,
              size: 16,
              color: colors.onSurfaceVariant,
            )
          : IconButton(
              tooltip: favorite ? 'Bỏ yêu thích' : 'Thêm yêu thích',
              onPressed: favoriteBusy ? null : onToggleFavorite,
              icon: Icon(
                favorite ? PhosphorIconsFill.star : PhosphorIconsRegular.star,
                size: 20,
                color: favorite ? colors.primary : colors.onSurfaceVariant,
              ),
            ),
      onTap: onTap,
    );
  }
}

class SearchStudentsScreen extends StatefulWidget {
  const SearchStudentsScreen({
    super.key,
    required this.api,
    required this.onOpenProfile,
  });
  final AuthContactsApi api;
  final ValueChanged<String> onOpenProfile;
  @override
  State<SearchStudentsScreen> createState() => _SearchStudentsScreenState();
}

class _SearchStudentsScreenState extends State<SearchStudentsScreen> {
  final _input = TextEditingController();
  Timer? _debounce;
  int _request = 0;
  bool _loading = false;
  bool _searched = false;
  Object? _error;
  List<StudentProfile> _results = [];
  @override
  void dispose() {
    _request++;
    _debounce?.cancel();
    _input.dispose();
    super.dispose();
  }

  void _changed(String value) {
    _debounce?.cancel();
    ++_request;
    if (value.trim().length < 2) {
      setState(() {
        _results = [];
        _loading = false;
        _searched = false;
        _error = null;
      });
      return;
    }
    setState(() => _loading = true);
    _debounce = Timer(const Duration(milliseconds: 400), _search);
  }

  Future<void> _search() async {
    _debounce?.cancel();
    final token = ++_request;
    if (_input.text.trim().length < 2) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await widget.api.searchStudents(_input.text);
      if (mounted && token == _request) {
        setState(() {
          _results = result;
          _searched = true;
        });
      }
    } catch (error) {
      if (mounted && token == _request) {
        setState(() {
          _error = error;
          _results = [];
        });
      }
    } finally {
      if (mounted && token == _request) setState(() => _loading = false);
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
      appBar: AppBar(title: const Text('Tìm kiếm')),
      body: ModuleBody(
        child: ListView(
          padding: const EdgeInsets.only(bottom: 32),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          children: [
            ConnectionBanner(api: widget.api),
            const SectionLabel(
              'Tìm người bạn cùng học',
              'Nhập ít nhất 2 ký tự đầu của họ tên.',
            ),
            TextField(
              controller: _input,
              onChanged: _changed,
              onSubmitted: (_) => _search(),
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: 'Họ tên',
                prefixIcon: const Icon(
                  PhosphorIconsRegular.magnifyingGlass,
                  size: 19,
                ),
                suffixIcon: _input.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Xóa tìm kiếm',
                        onPressed: () {
                          _input.clear();
                          _changed('');
                        },
                        icon: const Icon(PhosphorIconsRegular.x, size: 17),
                      ),
              ),
            ),
            const SizedBox(height: 20),
            if (_loading)
              const Padding(
                padding: EdgeInsets.all(40),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_error != null)
              StateMessage(
                icon: PhosphorIconsRegular.magnifyingGlass,
                title: 'Chưa thể tìm người dùng',
                message: errorText(_error),
                action: OutlinedButton(
                  onPressed: _search,
                  child: const Text('Thử lại'),
                ),
              )
            else if (_results.isEmpty)
              StateMessage(
                icon: _searched
                    ? PhosphorIconsRegular.magnifyingGlass
                    : PhosphorIconsRegular.usersThree,
                title: _searched
                    ? 'Chưa có kết quả phù hợp'
                    : 'Mỗi kết nối, một người bạn',
                message: _searched
                    ? 'Kiểm tra chính tả hoặc dấu tiếng Việt trong họ tên.'
                    : 'Tìm kiếm, xem hồ sơ và thêm vào danh bạ của bạn.',
              )
            else
              AppGroupedCard(
                dividerIndent: 68,
                backgroundColor: cardBg,
                children: [
                  for (final profile in _results)
                    StudentTile(
                      profile: profile,
                      api: widget.api,
                      showId: true,
                      onTap: () => widget.onOpenProfile(profile.uid),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

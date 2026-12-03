import 'dart:async';

import 'package:flutter/material.dart';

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
    required this.onSearch,
  });
  final AuthContactsApi api;
  final ValueChanged<String> onOpenProfile;
  final VoidCallback onSearch;
  @override
  State<ContactsScreen> createState() => _ContactsScreenState();
}

class _ContactsScreenState extends State<ContactsScreen> {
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

  Future<void> _scan() async {
    final uid = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (scanContext) => ScanProfileScreen(
          onFound: (uid) => Navigator.of(scanContext).pop(uid),
        ),
      ),
    );
    if (mounted && uid != null) widget.onOpenProfile(uid);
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
    final filter = foldStudentText(_filter);
    final visible = _contacts
        .where(
          (c) =>
              foldStudentText(
                '${c.profile.displayName} ${c.profile.className}',
              ).contains(filter) &&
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
      final byName = foldStudentText(
        a.profile.displayName,
      ).compareTo(foldStudentText(b.profile.displayName));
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
    return Scaffold(
      appBar: AppBar(
        title: const Text('Bạn học'),
        actions: [
          IconButton(
            tooltip: 'Quét QR bạn học',
            onPressed: _scan,
            icon: const Icon(Icons.qr_code_scanner),
          ),
          IconButton(
            tooltip: 'Tìm sinh viên',
            onPressed: widget.onSearch,
            icon: const Icon(Icons.person_add_alt_1_outlined),
          ),
        ],
      ),
      body: ModuleBody(
        child: RefreshIndicator(
          onRefresh: _refresh,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.only(bottom: 32),
            children: [
              ConnectionBanner(api: widget.api),
              const SectionLabel(
                'Kết nối để cùng tiến bộ',
                'Lưu những người bạn đồng hành trong học tập.',
              ),
              TextField(
                onChanged: (value) => setState(() => _filter = value),
                decoration: const InputDecoration(
                  hintText: 'Tìm trong danh bạ',
                  prefixIcon: Icon(Icons.search),
                ),
              ),
              const SizedBox(height: 20),
              if (classes.isNotEmpty) ...[
                InputDecorator(
                  decoration: const InputDecoration(
                    labelText: 'Lọc theo lớp',
                    prefixIcon: Icon(Icons.school_outlined),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      isExpanded: true,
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
                            child: Text(
                              name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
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
                const SizedBox(height: 12),
              ],
              Wrap(
                spacing: 12,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (_extras?.supportsContactPreferences == true)
                    FilterChip(
                      label: const Text('Yêu thích'),
                      selected: _favoritesOnly,
                      avatar: const Icon(Icons.star_outline, size: 18),
                      onSelected: (value) =>
                          setState(() => _favoritesOnly = value),
                    ),
                  PopupMenuButton<String>(
                    initialValue: _sort,
                    onSelected: (value) => setState(() => _sort = value),
                    itemBuilder: (_) => const [
                      PopupMenuItem(
                        value: 'favorites',
                        child: Text('Yêu thích trước'),
                      ),
                      PopupMenuItem(value: 'az', child: Text('Tên A–Z')),
                      PopupMenuItem(value: 'za', child: Text('Tên Z–A')),
                    ],
                    child: const Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 12,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.sort_rounded, size: 20),
                          SizedBox(width: 8),
                          Text('Sắp xếp'),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                spacing: 16,
                runSpacing: 8,
                children: [
                  Text(
                    '${_contacts.length} bạn học',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  if (_cached)
                    Text(
                      'Dữ liệu đã lưu',
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              if (_loading)
                const Padding(
                  padding: EdgeInsets.all(48),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (_error != null)
                StateMessage(
                  icon: Icons.sync_problem,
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
                  icon: Icons.people_outline,
                  title:
                      _filter.isEmpty && !_favoritesOnly && _classFilter == null
                      ? 'Danh bạ đang chờ bạn'
                      : 'Chưa tìm thấy bạn học',
                  message:
                      _filter.isEmpty && !_favoritesOnly && _classFilter == null
                      ? 'Tìm và lưu bạn học để dễ dàng kết nối lần sau.'
                      : 'Thử tìm bằng tên hoặc lớp khác.',
                  action:
                      _filter.isEmpty && !_favoritesOnly && _classFilter == null
                      ? FilledButton.icon(
                          onPressed: widget.onSearch,
                          icon: const Icon(Icons.search),
                          label: const Text('Tìm sinh viên'),
                        )
                      : null,
                ),
              for (final contact in visible)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: StudentTile(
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
                ),
            ],
          ),
        ),
      ),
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
  });
  final StudentProfile profile;
  final VoidCallback onTap;
  final bool favorite;
  final bool favoriteBusy;
  final VoidCallback? onToggleFavorite;
  final AuthContactsApi? api;
  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: favorite
          ? Theme.of(
              context,
            ).colorScheme.primaryContainer.withValues(alpha: .28)
          : Theme.of(context).colorScheme.surfaceContainerLow,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(
        color: Theme.of(
          context,
        ).colorScheme.outlineVariant.withValues(alpha: .7),
      ),
    ),
    child: Material(
      type: MaterialType.transparency,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        leading: StudentAvatar(
          avatarId: profile.avatarId,
          api: api,
          uid: profile.uid,
        ),
        title: Text(
          profile.displayName,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        subtitle: Text(
          profile.className.isEmpty
              ? (profile.email.isEmpty ? 'Sinh viên' : profile.email)
              : profile.className,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        trailing: onToggleFavorite == null
            ? const Icon(Icons.chevron_right_rounded)
            : IconButton(
                tooltip: favorite ? 'Bỏ yêu thích' : 'Thêm yêu thích',
                onPressed: favoriteBusy ? null : onToggleFavorite,
                icon: Icon(
                  favorite ? Icons.star_rounded : Icons.star_outline_rounded,
                  color: favorite
                      ? Theme.of(context).colorScheme.primary
                      : null,
                ),
              ),
        onTap: onTap,
      ),
    ),
  );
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
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Tìm sinh viên')),
    body: ModuleBody(
      child: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          ConnectionBanner(api: widget.api),
          const SectionLabel(
            'Tìm người bạn cùng học',
            'Nhập ít nhất 2 ký tự đầu của họ tên hoặc email.',
          ),
          TextField(
            controller: _input,
            onChanged: _changed,
            onSubmitted: (_) => _search(),
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: 'Họ tên hoặc email',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: IconButton(
                tooltip: 'Xóa tìm kiếm',
                onPressed: () {
                  _input.clear();
                  _changed('');
                },
                icon: const Icon(Icons.close),
              ),
            ),
          ),
          const SizedBox(height: 24),
          if (_loading)
            const Padding(
              padding: EdgeInsets.all(40),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_error != null)
            StateMessage(
              icon: Icons.search_off,
              title: 'Chưa thể tìm sinh viên',
              message: errorText(_error),
              action: OutlinedButton(
                onPressed: _search,
                child: const Text('Thử lại'),
              ),
            )
          else if (_results.isEmpty)
            StateMessage(
              icon: _searched
                  ? Icons.person_search_outlined
                  : Icons.groups_outlined,
              title: _searched
                  ? 'Chưa có kết quả phù hợp'
                  : 'Mỗi kết nối, một người bạn',
              message: _searched
                  ? 'Kiểm tra chính tả, dấu tiếng Việt hoặc tìm bằng email.'
                  : 'Tìm sinh viên, xem hồ sơ và thêm vào danh bạ của bạn.',
            ),
          if (!_loading && _error == null)
            for (final profile in _results)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: StudentTile(
                  profile: profile,
                  api: widget.api,
                  onTap: () => widget.onOpenProfile(profile.uid),
                ),
              ),
        ],
      ),
    ),
  );
}

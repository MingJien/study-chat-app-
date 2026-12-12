import 'dart:async';

import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../core/navigation/app_route_args.dart';
import '../core/widgets/app_surfaces.dart';
import '../core/widgets/section_filters.dart';
import '../features/auth_contacts/auth_contacts.dart';
import '../features/auth_contacts/presentation/widgets.dart' show errorText;
import '../features/realtime_chat/presentation/chat_widgets.dart';
import '../features/realtime_chat/realtime_chat.dart';
import '../features/study_community/study_community.dart';

enum _Scope { conversations, students, rooms }

class HomeSearchScreen extends StatefulWidget {
  const HomeSearchScreen({
    super.key,
    required this.chat,
    required this.rooms,
    required this.contacts,
    required this.onOpenProfile,
    required this.onOpenRoom,
  });

  final ChatRepository chat;
  final RoomRepository rooms;
  final AuthContactsApi? contacts;
  final Future<void> Function({required String uid}) onOpenProfile;
  final ValueChanged<String> onOpenRoom;

  @override
  State<HomeSearchScreen> createState() => _HomeSearchScreenState();
}

class _HomeSearchScreenState extends State<HomeSearchScreen> {
  final _input = TextEditingController();
  late final _conversations = widget.chat.watchConversations(widget.chat.uid);
  _Scope _scope = _Scope.conversations;
  Timer? _debounce;
  Future<List<StudentProfile>>? _students;

  @override
  void dispose() {
    _debounce?.cancel();
    _input.dispose();
    super.dispose();
  }

  void _changed() {
    _debounce?.cancel();
    setState(() => _students = null);
    final query = _input.text.trim();
    if (_scope != _Scope.students || query.length < 2) return;
    _debounce = Timer(const Duration(milliseconds: 300), () {
      setState(() => _students = widget.contacts?.searchStudents(query));
    });
  }

  @override
  Widget build(BuildContext context) {
    final query = _input.text.trim();
    return Scaffold(
      appBar: AppBar(title: const Text('Tìm kiếm')),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
              child: TextField(
                controller: _input,
                autofocus: true,
                textInputAction: TextInputAction.search,
                onChanged: (_) => _changed(),
                decoration: InputDecoration(
                  hintText: switch (_scope) {
                    _Scope.students => 'Tên hoặc lớp sinh viên',
                    _Scope.conversations => 'Tên hội thoại',
                    _Scope.rooms => 'Tên, môn học hoặc mã phòng',
                  },
                  prefixIcon: const Icon(
                    PhosphorIconsRegular.magnifyingGlass,
                    size: 19,
                  ),
                  suffixIcon: query.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Xóa từ khóa',
                          icon: const Icon(PhosphorIconsRegular.x, size: 17),
                          onPressed: () {
                            _input.clear();
                            _changed();
                          },
                        ),
                ),
              ),
            ),
            SectionFilters(
              padding: const EdgeInsets.fromLTRB(16, 2, 16, 8),
              options: {
                _Scope.conversations: 'Hội thoại',
                if (widget.contacts != null) _Scope.students: 'Bạn học',
                _Scope.rooms: 'Cộng đồng',
              },
              selected: _scope,
              onChanged: (scope) {
                _scope = scope;
                _changed();
              },
            ),
            Expanded(
              child: query.isEmpty
                  ? const StatePanel(
                      'Nhập từ khóa để bắt đầu.',
                      icon: PhosphorIconsRegular.magnifyingGlass,
                    )
                  : switch (_scope) {
                      _Scope.conversations => _chatResults(query),
                      _Scope.students => _studentResults(query),
                      _Scope.rooms => _roomResults(query),
                    },
            ),
          ],
        ),
      ),
    );
  }

  Widget _chatResults(String query) => StreamBuilder(
    stream: _conversations,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return StatePanel(
          readableError(snapshot.error),
          icon: PhosphorIconsRegular.warningCircle,
        );
      }
      if (!snapshot.hasData) {
        return const Center(child: CircularProgressIndicator());
      }
      final rows = snapshot.data!
          .where(
            (row) =>
                !row.archived &&
                row.title.toLowerCase().contains(query.toLowerCase()),
          )
          .toList();
      if (rows.isEmpty) {
        return const StatePanel(
          'Không tìm thấy hội thoại.',
          icon: PhosphorIconsRegular.chatsCircle,
        );
      }
      return ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        children: [
          AppGroupedCard(
            dividerIndent: 70,
            children: [
              for (final row in rows)
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 4,
                  ),
                  leading: ChatAvatar(
                    row.title,
                    repo: widget.chat,
                    uid: row.peerUid,
                    group: row.type == ChatType.group,
                    roomId: row.id,
                    avatar: row.avatar,
                    radius: 21,
                  ),
                  title: Text(
                    row.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    row.last.trim().isEmpty ? 'Chưa có tin nhắn' : row.last,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: const Icon(
                    PhosphorIconsRegular.caretRight,
                    size: 16,
                  ),
                  onTap: () => Navigator.of(context).pushNamed(
                    AppRoutes.chat,
                    arguments: ChatArgs.existing(row),
                  ),
                ),
            ],
          ),
        ],
      );
    },
  );

  Widget _studentResults(String query) {
    if (query.length < 2) {
      return const StatePanel(
        'Nhập ít nhất 2 ký tự.',
        icon: PhosphorIconsRegular.users,
      );
    }
    return FutureBuilder(
      future: _students,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return StatePanel(
            errorText(snapshot.error!),
            icon: PhosphorIconsRegular.warningCircle,
            action: OutlinedButton(
              onPressed: _changed,
              child: const Text('Thử lại'),
            ),
          );
        }
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        final rows = snapshot.data ?? const <StudentProfile>[];
        if (rows.isEmpty) {
          return const StatePanel(
            'Không tìm thấy sinh viên.',
            icon: PhosphorIconsRegular.users,
          );
        }
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          children: [
            AppGroupedCard(
              dividerIndent: 70,
              children: [
                for (final student in rows)
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 4,
                    ),
                    leading: ChatAvatar(
                      student.displayName,
                      repo: widget.chat,
                      uid: student.uid,
                      avatar: student.avatarId,
                      radius: 21,
                    ),
                    title: Text(
                      student.displayName,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      student.className.isEmpty
                          ? 'Sinh viên'
                          : student.className,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: const Icon(
                      PhosphorIconsRegular.caretRight,
                      size: 16,
                    ),
                    onTap: () => widget.onOpenProfile(uid: student.uid),
                  ),
              ],
            ),
          ],
        );
      },
    );
  }

  Widget _roomResults(String query) => ListenableBuilder(
    listenable: widget.rooms,
    builder: (context, _) {
      final status = widget.rooms.loadStatus;
      if (status == RoomsLoadStatus.error) {
        return StatePanel(
          'Không thể tải cộng đồng.',
          icon: PhosphorIconsRegular.cloudSlash,
          action: OutlinedButton(
            onPressed: widget.rooms.loadRooms,
            child: const Text('Thử lại'),
          ),
        );
      }
      if (status != RoomsLoadStatus.loaded) {
        return const Center(child: CircularProgressIndicator());
      }
      final rows = widget.rooms.searchRooms(query);
      final code = roomInviteId(query);
      final showJoin =
          code != null && rows.every((room) => room.roomId != code);
      if (rows.isEmpty && !showJoin) {
        return const StatePanel(
          'Không tìm thấy cộng đồng.',
          icon: PhosphorIconsRegular.usersThree,
        );
      }
      return ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        children: [
          AppGroupedCard(
            dividerIndent: 68,
            children: [
              for (final room in rows)
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 4,
                  ),
                  leading: const AppIconBadge(
                    icon: PhosphorIconsRegular.usersThree,
                    size: 40,
                    iconSize: 20,
                  ),
                  title: Text(
                    room.roomName,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    room.subject.isEmpty ? 'Phòng học' : room.subject,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: const Icon(
                    PhosphorIconsRegular.caretRight,
                    size: 16,
                  ),
                  onTap: () => widget.onOpenRoom(room.roomId),
                ),
              if (showJoin)
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 4,
                  ),
                  leading: const AppIconBadge(
                    icon: PhosphorIconsRegular.key,
                    size: 40,
                    iconSize: 20,
                  ),
                  title: const Text('Mở lời mời theo mã phòng'),
                  subtitle: Text(code),
                  trailing: const Icon(
                    PhosphorIconsRegular.caretRight,
                    size: 16,
                  ),
                  onTap: () => Navigator.of(
                    context,
                  ).pushNamed('/join-room', arguments: code),
                ),
            ],
          ),
        ],
      );
    },
  );
}

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../core/navigation/app_route_args.dart';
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
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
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
                  prefixIcon: const Icon(PhosphorIconsRegular.magnifyingGlass),
                  suffixIcon: query.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Xóa từ khóa',
                          icon: const Icon(PhosphorIconsRegular.x),
                          onPressed: () {
                            _input.clear();
                            _changed();
                          },
                        ),
                ),
              ),
            ),
            SectionFilters(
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
                  ? const StatePanel('Nhập từ khóa để bắt đầu.')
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
      if (snapshot.hasError) return StatePanel(readableError(snapshot.error));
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
      if (rows.isEmpty) return const StatePanel('Không tìm thấy hội thoại.');
      return ListView.separated(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        itemCount: rows.length,
        separatorBuilder: (_, _) => const Divider(indent: 72),
        itemBuilder: (context, index) {
          final row = rows[index];
          return ListTile(
            leading: ChatAvatar(
              row.title,
              repo: widget.chat,
              uid: row.peerUid,
              group: row.type == ChatType.group,
              roomId: row.id,
              avatar: row.avatar,
            ),
            title: Text(row.title),
            subtitle: Text(
              row.last,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            onTap: () => Navigator.of(context)
                .pushNamed(AppRoutes.chat, arguments: ChatArgs.existing(row)),
          );
        },
      );
    },
  );

  Widget _studentResults(String query) {
    if (query.length < 2) return const StatePanel('Nhập ít nhất 2 ký tự.');
    return FutureBuilder(
      future: _students,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return StatePanel(
            errorText(snapshot.error!),
            action: TextButton(
              onPressed: _changed,
              child: const Text('Thử lại'),
            ),
          );
        }
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        final rows = snapshot.data ?? const <StudentProfile>[];
        if (rows.isEmpty) return const StatePanel('Không tìm thấy sinh viên.');
        return ListView.separated(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          itemCount: rows.length,
          separatorBuilder: (_, _) => const Divider(indent: 72),
          itemBuilder: (context, index) {
            final student = rows[index];
            return ListTile(
              leading: ChatAvatar(
                student.displayName,
                repo: widget.chat,
                uid: student.uid,
                avatar: student.avatarId,
              ),
              title: Text(student.displayName),
              subtitle: Text(student.className),
              trailing: const Icon(PhosphorIconsRegular.caretRight),
              onTap: () => widget.onOpenProfile(uid: student.uid),
            );
          },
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
          action: TextButton(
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
        return const StatePanel('Không tìm thấy cộng đồng.');
      }
      return ListView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        children: [
          for (final room in rows)
            ListTile(
              leading: const Icon(PhosphorIconsRegular.usersThree),
              title: Text(room.roomName),
              subtitle: Text(room.subject),
              trailing: const Icon(PhosphorIconsRegular.caretRight),
              onTap: () => widget.onOpenRoom(room.roomId),
            ),
          if (showJoin)
            ListTile(
              leading: const Icon(PhosphorIconsRegular.key),
              title: const Text('Mở lời mời theo mã phòng'),
              onTap: () =>
                  Navigator.of(context)
                      .pushNamed('/join-room', arguments: code),
            ),
        ],
      );
    },
  );
}

import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../core/widgets/section_filters.dart';
import '../data/chat_repository.dart';
import '../domain/chat.dart';
import 'chat_widgets.dart';

class ConversationsScreen extends StatefulWidget {
  const ConversationsScreen(this.repo, {super.key, required this.onNew});
  final ChatRepository repo;
  final VoidCallback onNew;
  @override
  State<ConversationsScreen> createState() => _ConversationsScreenState();
}

class _ConversationsScreenState extends State<ConversationsScreen> {
  late var rows = widget.repo.watchConversations(widget.repo.uid);
  String keyword = '';
  _InboxFilter filter = _InboxFilter.all;
  bool get archived => filter == _InboxFilter.archived;

  String _previewLastMessage(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return 'Chưa có tin nhắn';
    if (RegExp(
      r'\.(png|jpe?g|webp|gif)$',
      caseSensitive: false,
    ).hasMatch(trimmed)) {
      return '[Hình ảnh]';
    }
    return trimmed;
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  decoration: InputDecoration(
                    prefixIcon: const Icon(
                      PhosphorIconsRegular.magnifyingGlass,
                      size: 19,
                    ),
                    hintText: 'Tìm hội thoại',
                  ),
                  onChanged: (v) =>
                      setState(() => keyword = v.trim().toLowerCase()),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filledTonal(
                tooltip: 'Trò chuyện mới',
                onPressed: widget.onNew,
                icon: const Icon(PhosphorIconsRegular.notePencil),
              ),
            ],
          ),
        ),
        const SizedBox(height: 4),
        SectionFilters(
          options: const {
            _InboxFilter.all: 'Tất cả',
            _InboxFilter.direct: 'Cá nhân',
            _InboxFilter.group: 'Nhóm',
            _InboxFilter.pinned: 'Đã ghim',
          },
          selected: filter,
          onChanged: (value) => setState(() => filter = value),
        ),
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: Padding(
            padding: const EdgeInsetsDirectional.only(end: 16),
            child: TextButton.icon(
              onPressed: () => setState(
                () => filter = archived
                    ? _InboxFilter.all
                    : _InboxFilter.archived,
              ),
              icon: Icon(
                archived
                    ? PhosphorIconsRegular.tray
                    : PhosphorIconsRegular.archive,
              ),
              label: Text(archived ? 'Về hộp thư' : 'Lưu trữ'),
            ),
          ),
        ),
        Expanded(
          child: StreamBuilder(
            stream: rows,
            builder: (_, s) {
              if (s.hasError) {
                return StatePanel(
                  readableError(s.error),
                  action: TextButton(
                    onPressed: () => setState(
                      () => rows = widget.repo.watchConversations(
                        widget.repo.uid,
                      ),
                    ),
                    child: const Text('Thử lại'),
                  ),
                );
              }
              if (!s.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              final items = s.data!
                  .where(
                    (r) =>
                        r.archived == archived &&
                        switch (filter) {
                          _InboxFilter.direct => r.type == ChatType.direct,
                          _InboxFilter.group => r.type == ChatType.group,
                          _InboxFilter.pinned => r.pinned,
                          _ => true,
                        } &&
                        r.title.toLowerCase().contains(keyword),
                  )
                  .toList();
              if (items.isEmpty) {
                return StatePanel(
                  archived
                      ? 'Không có hội thoại đã lưu trữ phù hợp.'
                      : s.data!.isEmpty
                      ? 'Chưa có hội thoại. Chọn một bạn học để gửi tin đầu tiên.'
                      : 'Không tìm thấy hội thoại phù hợp.',
                  action: s.data!.isEmpty
                      ? FilledButton.tonal(
                          onPressed: widget.onNew,
                          child: const Text('Tìm bạn học'),
                        )
                      : null,
                );
              }
              return ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
                itemCount: items.length,
                separatorBuilder: (_, _) => const Divider(indent: 64),
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                itemBuilder: (_, i) {
                  final r = items[i];
                  return Material(
                    color: colors.surfaceContainerLowest,
                    child: ListTile(
                      contentPadding: const EdgeInsets.only(left: 12, right: 2),
                      leading: ChatAvatar(
                        r.title,
                        group: r.type == ChatType.group,
                        online: r.online,
                        avatar: r.avatar,
                        repo: widget.repo,
                        uid: r.peerUid,
                        roomId: r.id,
                        radius: 22,
                      ),
                      title: Row(
                        children: [
                          if (r.pinned) ...[
                            const Icon(
                              PhosphorIconsFill.pushPin,
                              size: 16,
                              semanticLabel: 'Đã ghim hội thoại',
                            ),
                            const SizedBox(width: 6),
                          ],
                          Flexible(
                            child: Text(
                              r.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontWeight: r.unreadCount > 0
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                              ),
                            ),
                          ),
                        ],
                      ),
                      subtitle: Text(
                        _previewLastMessage(r.last),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: colors.onSurfaceVariant),
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              if (r.time > 0)
                                Text(
                                  timeLabel(r.time),
                                  style: Theme.of(context).textTheme.labelSmall,
                                ),
                              if (r.unreadCount > 0)
                                Badge(label: Text(r.unreadLabel)),
                            ],
                          ),
                          PopupMenuButton<String>(
                            tooltip: 'Quản lý hội thoại',
                            icon: const Icon(
                              PhosphorIconsRegular.dotsThreeVertical,
                              size: 18,
                            ),
                            onSelected: (action) async {
                              try {
                                if (action == 'clear') {
                                  await clearChatHistory(
                                    context,
                                    widget.repo,
                                    r.id,
                                  );
                                } else {
                                  await widget.repo.preference(
                                    r.id,
                                    action,
                                    action == 'pinned'
                                        ? (r.pinned ? null : true)
                                        : (r.archived ? null : true),
                                  );
                                  if (action == 'archived' &&
                                      !r.archived &&
                                      context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: const Text(
                                          'Đã lưu trữ hội thoại.',
                                        ),
                                        action: SnackBarAction(
                                          label: 'Mở lưu trữ',
                                          onPressed: () {
                                            if (!mounted) return;
                                            setState(() {
                                              filter = _InboxFilter.archived;
                                            });
                                          },
                                        ),
                                      ),
                                    );
                                  }
                                }
                              } catch (e) {
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(content: Text(readableError(e))),
                                  );
                                }
                              }
                            },
                            itemBuilder: (_) => [
                              PopupMenuItem(
                                value: 'pinned',
                                child: Text(
                                  r.pinned
                                      ? 'Bỏ ghim hội thoại'
                                      : 'Ghim hội thoại',
                                ),
                              ),
                              PopupMenuItem(
                                value: 'archived',
                                child: Text(
                                  r.archived
                                      ? 'Đưa về hộp thư'
                                      : 'Lưu trữ hội thoại',
                                ),
                              ),
                              const PopupMenuItem(
                                value: 'clear',
                                child: Text('Xóa hội thoại phía tôi'),
                              ),
                            ],
                          ),
                        ],
                      ),
                      onTap: () => Navigator.pushNamed(
                        context,
                        '/chat',
                        arguments: ChatArgs.existing(r),
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }
}

enum _InboxFilter { all, direct, group, pinned, archived }

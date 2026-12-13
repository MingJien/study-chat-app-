import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../core/widgets/app_surfaces.dart';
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
  final _searchController = TextEditingController();
  late var rows = widget.repo.watchConversations(widget.repo.uid);
  String keyword = '';
  _InboxFilter filter = _InboxFilter.all;
  bool get archived => filter == _InboxFilter.archived;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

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
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final cardBg = isDark
        ? colors.surfaceContainerLow
        : colors.surfaceContainerLowest;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _searchController,
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    prefixIcon: const Icon(
                      PhosphorIconsRegular.magnifyingGlass,
                      size: 19,
                    ),
                    hintText: 'Tìm hội thoại',
                    suffixIcon: keyword.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Xóa từ khóa',
                            icon: const Icon(PhosphorIconsRegular.x, size: 17),
                            onPressed: () {
                              _searchController.clear();
                              setState(() => keyword = '');
                            },
                          ),
                  ),
                  onChanged: (v) =>
                      setState(() => keyword = v.trim().toLowerCase()),
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                tooltip: archived ? 'Về hộp thư' : 'Lưu trữ',
                isSelected: archived,
                style: IconButton.styleFrom(
                  minimumSize: const Size(48, 48),
                  backgroundColor: archived
                      ? colors.primaryContainer
                      : cardBg,
                  foregroundColor: archived
                      ? colors.primary
                      : colors.onSurfaceVariant,
                  side: BorderSide(
                    color: archived
                        ? colors.primary.withValues(alpha: 0.45)
                        : colors.outlineVariant,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: () => setState(
                  () => filter = archived
                      ? _InboxFilter.all
                      : _InboxFilter.archived,
                ),
                icon: Icon(
                  archived
                      ? PhosphorIconsRegular.tray
                      : PhosphorIconsRegular.archive,
                  size: 20,
                ),
              ),
              const SizedBox(width: 6),
              IconButton.filledTonal(
                tooltip: 'Trò chuyện mới',
                style: IconButton.styleFrom(
                  minimumSize: const Size(48, 48),
                  backgroundColor: colors.primaryContainer,
                  foregroundColor: colors.primary,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: widget.onNew,
                icon: const Icon(PhosphorIconsRegular.notePencil, size: 20),
              ),
            ],
          ),
        ),
        SectionFilters(
          padding: const EdgeInsets.fromLTRB(16, 2, 16, 6),
          options: const {
            _InboxFilter.all: 'Tất cả',
            _InboxFilter.direct: 'Cá nhân',
            _InboxFilter.group: 'Nhóm',
            _InboxFilter.pinned: 'Đã ghim',
          },
          selected: filter,
          onChanged: (value) => setState(() => filter = value),
        ),
        Expanded(
          child: StreamBuilder(
            stream: rows,
            builder: (_, s) {
              if (s.hasError) {
                return StatePanel(
                  readableError(s.error),
                  icon: PhosphorIconsRegular.warningCircle,
                  action: OutlinedButton(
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
                  icon: archived
                      ? PhosphorIconsRegular.archive
                      : PhosphorIconsRegular.chatsCircle,
                  action: s.data!.isEmpty
                      ? FilledButton.tonal(
                          onPressed: widget.onNew,
                          child: const Text('Tìm bạn học'),
                        )
                      : null,
                );
              }
              return ListView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                children: [
                  AppGroupedCard(
                    dividerIndent: 70,
                    backgroundColor: cardBg,
                    children: [
                      for (final r in items) _buildConversationRow(context, r),
                    ],
                  ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildConversationRow(BuildContext context, ChatSummary r) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final hasUnread = r.unreadCount > 0;

    return Row(
      children: [
        Expanded(
          child: MergeSemantics(
            child: InkWell(
              onTap: () => Navigator.pushNamed(
                context,
                '/chat',
                arguments: ChatArgs.existing(r),
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 11, 4, 11),
                child: Row(
                  children: [
                    ChatAvatar(
                      r.title,
                      group: r.type == ChatType.group,
                      online: r.online,
                      avatar: r.avatar,
                      repo: widget.repo,
                      uid: r.peerUid,
                      roomId: r.id,
                      radius: 22,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              if (r.pinned) ...[
                                Icon(
                                  PhosphorIconsFill.pushPin,
                                  size: 13,
                                  color: colors.primary,
                                  semanticLabel: 'Đã ghim hội thoại',
                                ),
                                const SizedBox(width: 5),
                              ],
                              Expanded(
                                child: Text(
                                  r.title,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontSize: 15,
                                    fontWeight: hasUnread
                                        ? FontWeight.w600
                                        : FontWeight.w500,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _previewLastMessage(r.last),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontSize: 13.5,
                              color: hasUnread
                                  ? colors.onSurface
                                  : colors.onSurfaceVariant,
                              fontWeight: hasUnread
                                  ? FontWeight.w500
                                  : FontWeight.w400,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        if (r.time > 0)
                          Text(
                            timeLabel(r.time),
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: hasUnread
                                  ? colors.primary
                                  : colors.onSurfaceVariant,
                              fontWeight: hasUnread
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                            ),
                          ),
                        if (hasUnread) ...[
                          const SizedBox(height: 5),
                          Semantics(
                            label: '${r.unreadCount} tin nhắn chưa đọc',
                            excludeSemantics: true,
                            child: Badge(
                              backgroundColor: colors.primary,
                              textColor: colors.onPrimary,
                              label: Text(r.unreadLabel),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(right: 4),
          child: PopupMenuButton<String>(
            tooltip: 'Quản lý hội thoại',
            icon: Icon(
              PhosphorIconsRegular.dotsThreeVertical,
              size: 18,
              color: colors.onSurfaceVariant,
            ),
            onSelected: (action) async {
              try {
                if (action == 'clear') {
                  await clearChatHistory(context, widget.repo, r.id);
                } else {
                  await widget.repo.preference(
                    r.id,
                    action,
                    action == 'pinned'
                        ? (r.pinned ? null : true)
                        : (r.archived ? null : true),
                  );
                  if (action == 'archived' && !r.archived && context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: const Text('Đã lưu trữ hội thoại.'),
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
                  ScaffoldMessenger.of(context)
                      .showSnackBar(SnackBar(content: Text(readableError(e))));
                }
              }
            },
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'pinned',
                child: Row(
                  children: [
                    Icon(
                      r.pinned
                          ? PhosphorIconsRegular.pushPinSlash
                          : PhosphorIconsRegular.pushPin,
                      size: 18,
                    ),
                    const SizedBox(width: 10),
                    Text(r.pinned ? 'Bỏ ghim hội thoại' : 'Ghim hội thoại'),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'archived',
                child: Row(
                  children: [
                    Icon(
                      r.archived
                          ? PhosphorIconsRegular.tray
                          : PhosphorIconsRegular.archive,
                      size: 18,
                    ),
                    const SizedBox(width: 10),
                    Text(r.archived ? 'Đưa về hộp thư' : 'Lưu trữ hội thoại'),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'clear',
                child: Row(
                  children: [
                    Icon(
                      PhosphorIconsRegular.trash,
                      size: 18,
                      color: colors.error,
                    ),
                    const SizedBox(width: 10),
                    Text(
                      'Xóa hội thoại phía tôi',
                      style: TextStyle(color: colors.error),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

enum _InboxFilter { all, direct, group, pinned, archived }

import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../data/chat_repository.dart';
import '../domain/chat.dart';
import 'chat_widgets.dart';

class ConversationsScreen extends StatefulWidget {
  const ConversationsScreen(
    this.repo, {
    super.key,
    required this.onNew,
    this.onOpen,
    this.selectedId,
  });

  final ChatRepository repo;
  final VoidCallback onNew;
  final ValueChanged<ChatSummary>? onOpen;
  final String? selectedId;

  @override
  State<ConversationsScreen> createState() => _ConversationsScreenState();
}

class _ConversationsScreenState extends State<ConversationsScreen> {
  late var rows = widget.repo.watchConversations(widget.repo.uid);
  String keyword = '';
  ChatType? filter;
  bool archived = false, pinned = false;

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
    final searchOutline = OutlineInputBorder(
      borderRadius: BorderRadius.circular(28),
      borderSide: BorderSide(color: colors.outlineVariant),
    );
    ChoiceChip filterChip(String label, bool selected, VoidCallback select) =>
        ChoiceChip(
          label: Text(label),
          labelStyle: TextStyle(
            color: selected ? colors.onPrimary : colors.onSurfaceVariant,
            fontWeight: FontWeight.w600,
          ),
          selected: selected,
          showCheckmark: false,
          selectedColor: colors.primary,
          backgroundColor: colors.surfaceContainerLow,
          side: BorderSide.none,
          shape: const StadiumBorder(),
          onSelected: (_) => setState(select),
        );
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
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                    enabledBorder: searchOutline,
                    focusedBorder: searchOutline.copyWith(
                      borderSide: BorderSide(color: colors.primary, width: 1.5),
                    ),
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
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
          child: Wrap(
            spacing: 6,
            children: [
              for (final (value, name) in [
                (null, 'Tất cả'),
                (ChatType.direct, 'Chat riêng'),
                (ChatType.group, 'Nhóm'),
              ])
                filterChip(name, !archived && !pinned && filter == value, () {
                  filter = value;
                  archived = false;
                  pinned = false;
                }),
              filterChip('Đã ghim', pinned, () {
                pinned = true;
                archived = false;
                filter = null;
              }),
              filterChip('Lưu trữ', archived, () {
                archived = true;
                pinned = false;
                filter = null;
              }),
            ],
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
                        (!pinned || r.pinned) &&
                        (filter == null || r.type == filter) &&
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
                separatorBuilder: (_, _) => const SizedBox(height: 7),
                itemBuilder: (_, i) {
                  final r = items[i];
                  final selected = widget.selectedId == r.id;
                  return ConversationCardSurface(
                    flat: widget.onOpen != null,
                    selected: selected,
                    child: ListTile(
                      selected: selected,
                      contentPadding: const EdgeInsets.only(left: 12, right: 2),
                      leading: ChatAvatar(
                        r.title,
                        group: r.type == ChatType.group,
                        online: r.online,
                        avatar: r.avatar,
                        repo: widget.repo,
                        uid: r.peerUid,
                        roomId: r.id,
                        radius: 19,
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
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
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
                          if (r.time > 0)
                            Padding(
                              padding: const EdgeInsets.only(right: 2),
                              child: Text(
                                timeLabel(r.time),
                                style: Theme.of(context).textTheme.labelSmall
                                    ?.copyWith(color: colors.onSurfaceVariant),
                              ),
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
                                              archived = true;
                                              pinned = false;
                                              filter = null;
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
                      onTap: () {
                        final onOpen = widget.onOpen;
                        if (onOpen != null) {
                          onOpen(r);
                        } else {
                          Navigator.pushNamed(
                            context,
                            '/chat',
                            arguments: ChatArgs.existing(r),
                          );
                        }
                      },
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

/// Keeps the conversation tile clipped while painting its shadow outside it.
class ConversationCardSurface extends StatelessWidget {
  const ConversationCardSurface({
    super.key,
    required this.child,
    this.flat = false,
    this.selected = false,
  });

  final Widget child;
  final bool flat;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          if (!flat || selected)
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.16 : 0.06),
              blurRadius: isDark ? 10 : 12,
              offset: const Offset(0, 3),
            ),
        ],
      ),
      child: Material(
        color: flat && !selected
            ? Colors.transparent
            : colors.surfaceContainerLow,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: selected
                ? colors.primary.withValues(alpha: 0.35)
                : flat
                ? Colors.transparent
                : colors.outlineVariant.withValues(alpha: 0.5),
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: child,
      ),
    );
  }
}

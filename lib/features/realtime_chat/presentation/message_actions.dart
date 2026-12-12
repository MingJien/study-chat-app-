part of 'chat_screen.dart';

const _reactions = <String, String>{
  '👍': 'Thích',
  '❤️': 'Yêu thích',
  '😂': 'Haha',
  '😮': 'Bất ngờ',
  '😢': 'Buồn',
  '😡': 'Tức giận',
  '👏': 'Vỗ tay',
  '🔥': 'Quá hay',
  '🎉': 'Chúc mừng',
  '💡': 'Ý hay',
  '🙌': 'Đồng ý',
  '🤔': 'Đang suy nghĩ',
};

class _ReactionIcon extends StatelessWidget {
  const _ReactionIcon(this.emoji, {this.size = 22});

  final String emoji;
  final double size;

  @override
  Widget build(BuildContext context) {
    final code = emoji.runes.first.toRadixString(16);
    return Image.asset(
      'assets/reactions/emoji_u$code.png',
      width: size,
      height: size,
      excludeFromSemantics: true,
    );
  }
}

class _MessageCaption extends StatelessWidget {
  const _MessageCaption(
    this.icon,
    this.text, {
    this.semanticsLabel,
    this.color,
    this.iconSize = 14,
  });

  final IconData icon;
  final String text;
  final String? semanticsLabel;
  final Color? color;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final resolved = color ?? theme.colorScheme.onSurfaceVariant;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: iconSize, color: resolved),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            text,
            semanticsLabel: semanticsLabel,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelSmall?.copyWith(
              fontSize: 12,
              color: resolved,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ],
    );
  }
}

class _MessageQuote extends StatelessWidget {
  const _MessageQuote(this.label, {this.color});

  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final resolved = color ?? theme.colorScheme.onSurfaceVariant;
    return label.startsWith('↳ ')
        ? _MessageCaption(
            PhosphorIconsRegular.quotes,
            label.substring(2),
            semanticsLabel: label,
            color: resolved,
            iconSize: 13,
          )
        : Text(
            label,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelSmall?.copyWith(
              fontSize: 12,
              color: resolved,
              fontWeight: FontWeight.w500,
            ),
          );
  }
}

class _ReactionCount extends StatelessWidget {
  const _ReactionCount(this.emoji, this.count);

  final String emoji;
  final int count;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final bg = theme.brightness == Brightness.dark
        ? colors.surfaceContainer
        : colors.surfaceContainerLowest;
    return Semantics(
      container: true,
      label: '$emoji $count',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: colors.outlineVariant.withValues(alpha: 0.85),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 4,
              offset: const Offset(0, 1),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _ReactionIcon(emoji, size: 13),
            const SizedBox(width: 3),
            Text(
              '$count',
              style: theme.textTheme.labelSmall?.copyWith(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: colors.onSurface,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MessageActions extends StatefulWidget {
  const _MessageActions({
    super.key,
    required this.child,
    required this.own,
    this.alignStart = false,
    this.expanded = false,
    this.onToggleExpanded,
    this.onDismissExpanded,
    required this.enabled,
    required this.recalled,
    required this.onReply,
    required this.onForward,
    required this.onReact,
    required this.myReaction,
    required this.menu,
    this.onSelectText,
    this.textSelectionActive = false,
    this.selection,
  });

  final Widget child, menu;
  final bool own, alignStart, expanded, enabled, recalled, textSelectionActive;
  final VoidCallback onReply, onForward;
  final VoidCallback? onToggleExpanded, onDismissExpanded, onSelectText;
  final ValueChanged<String> onReact;
  final String? myReaction;
  final Widget? selection;

  @override
  State<_MessageActions> createState() => _MessageActionsState();
}

class _MessageActionsState extends State<_MessageActions> {
  final overlay = OverlayPortalController();
  final link = LayerLink();
  Timer? dismiss;
  bool hovered = false;

  void showReactions() {
    dismiss?.cancel();
    dismiss = null;
    overlay.show();
  }

  void hideReactions() {
    dismiss?.cancel();
    dismiss = null;
    if (overlay.isShowing) overlay.hide();
  }

  void leaveReactions() {
    dismiss?.cancel();
    dismiss = Timer(const Duration(milliseconds: 220), hideReactions);
  }

  @override
  void didUpdateWidget(covariant _MessageActions oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (overlay.isShowing &&
        (!widget.enabled ||
            widget.recalled ||
            widget.selection != null ||
            widget.textSelectionActive)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) hideReactions();
      });
    }
  }

  @override
  void dispose() {
    dismiss?.cancel();
    super.dispose();
  }

  Widget reactionPalette(BuildContext context, bool anchorRight) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final paletteBg = theme.brightness == Brightness.dark
        ? colors.surfaceContainer
        : colors.surfaceContainerLowest;
    return SizedBox.expand(
      child: Stack(
        children: [
          CompositedTransformFollower(
            link: link,
            showWhenUnlinked: false,
            targetAnchor: anchorRight ? Alignment.topRight : Alignment.topLeft,
            followerAnchor: anchorRight
                ? Alignment.bottomRight
                : Alignment.bottomLeft,
            offset: const Offset(0, -4),
            child: MouseRegion(
              onEnter: (_) => dismiss?.cancel(),
              onExit: (_) => leaveReactions(),
              child: Container(
                decoration: BoxDecoration(
                  color: paletteBg,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: colors.outlineVariant),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.1),
                      blurRadius: 14,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                clipBehavior: Clip.antiAlias,
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: (MediaQuery.sizeOf(context).width - 48)
                        .clamp(96, 432)
                        .toDouble(),
                  ),
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 2,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (final reaction in _reactions.entries)
                          IconButton(
                            constraints: const BoxConstraints.tightFor(
                              width: 38,
                              height: 40,
                            ),
                            padding: EdgeInsets.zero,
                            tooltip: reaction.value,
                            isSelected: widget.myReaction == reaction.key,
                            style: IconButton.styleFrom(
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              backgroundColor: widget.myReaction == reaction.key
                                  ? colors.primaryContainer
                                  : null,
                            ),
                            icon: _ReactionIcon(reaction.key),
                            onPressed: () {
                              hideReactions();
                              widget.onDismissExpanded?.call();
                              widget.onReact(reaction.key);
                            },
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.selection case final selection?) {
      return Row(
        children: [
          selection,
          Expanded(child: widget.child),
        ],
      );
    }
    if (!widget.enabled && widget.onSelectText == null) return widget.child;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final anchorRight = widget.alignStart || !widget.own;
    final showActions = hovered || widget.expanded || overlay.isShowing;
    final actionBg = theme.brightness == Brightness.dark
        ? colors.surfaceContainer
        : colors.surfaceContainerLowest;
    Widget compactAction({
      required String tooltip,
      required VoidCallback onPressed,
      required Widget icon,
    }) => IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      icon: icon,
      iconSize: 18,
      color: colors.onSurfaceVariant,
      constraints: const BoxConstraints.tightFor(width: 36, height: 34),
      padding: EdgeInsets.zero,
      visualDensity: VisualDensity.compact,
    );

    final actionBar = CompositedTransformTarget(
      link: link,
      child: OverlayPortal(
        controller: overlay,
        overlayChildBuilder: (context) => reactionPalette(context, anchorRight),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
          decoration: BoxDecoration(
            color: actionBg,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: colors.outlineVariant),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.08),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.enabled && !widget.recalled) ...[
                MouseRegion(
                  onEnter: (_) => showReactions(),
                  onExit: (_) => leaveReactions(),
                  child: compactAction(
                    tooltip: 'Thả cảm xúc',
                    onPressed: showReactions,
                    icon: widget.myReaction == null
                        ? const Icon(PhosphorIconsRegular.smiley)
                        : _ReactionIcon(widget.myReaction!, size: 18),
                  ),
                ),
                compactAction(
                  tooltip: 'Trả lời',
                  onPressed: () {
                    widget.onDismissExpanded?.call();
                    widget.onReply();
                  },
                  icon: const Icon(PhosphorIconsRegular.quotes),
                ),
                compactAction(
                  tooltip: 'Chuyển tiếp',
                  onPressed: () {
                    widget.onDismissExpanded?.call();
                    widget.onForward();
                  },
                  icon: const Icon(PhosphorIconsRegular.shareFat),
                ),
              ],
              if (!widget.recalled && widget.onSelectText != null)
                compactAction(
                  tooltip: 'Chọn đoạn chữ',
                  onPressed: widget.onSelectText!,
                  icon: const Icon(PhosphorIconsRegular.cursorText),
                ),
              if (widget.enabled) widget.menu,
            ],
          ),
        ),
      ),
    );

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onLongPress: widget.textSelectionActive ? null : widget.onToggleExpanded,
      child: MouseRegion(
        onEnter: (_) => setState(() => hovered = true),
        onExit: (_) {
          setState(() => hovered = false);
          leaveReactions();
        },
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            widget.child,
            if (showActions && !widget.textSelectionActive)
              Positioned(
                top: widget.alignStart ? -4 : -12,
                right: widget.alignStart ? 8 : (anchorRight ? 12 : null),
                left: anchorRight ? null : 12,
                child: actionBar,
              ),
          ],
        ),
      ),
    );
  }
}

extension _MessageTools on _ChatScreenState {
  Stream<ChatMessage?>? watchVisibleReplySource(
    String? id,
    Map<String, dynamic> prefs,
  ) {
    if (id == null || fields(prefs['hidden']).containsKey(id)) return null;
    final clearedAt = prefs['clearedAt'] as int? ?? 0;
    return replySources.putIfAbsent(
      '$id/$clearedAt',
      () => repo
          .value('messages/${chat.id}/$id')
          .map((value) => ChatMessage.decode(id, value))
          .map(
            (message) => message != null && message.createdAt > clearedAt
                ? message
                : null,
          ),
    );
  }

  void startReply(ChatMessage message, {bool ask = false}) {
    refresh(() {
      replying = message;
      question = ask;
      draftAnchor = null;
      retryId = null;
      error = null;
    });
    inputFocus.requestFocus();
  }

  Widget replyMention(ChatMessage message, {Color? color}) => StreamBuilder(
    stream: profiles.putIfAbsent(
      message.senderId,
      () => repo.value(profileReadPath(repo.uid, message.senderId)),
    ),
    builder: (context, snapshot) => Text(
      '@${fields(snapshot.data)['displayName'] ?? (message.senderId == repo.uid ? 'Bạn' : 'Bạn học')}',
      style: TextStyle(
        color: color ?? Theme.of(context).colorScheme.primary,
        fontWeight: FontWeight.w600,
        fontSize: 12,
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    ),
  );

  Widget messageMenu(
    ChatMessage message,
    Map<String, dynamic> info,
    ChatMessage? parent,
  ) {
    final marked = fields(currentPrefs['marked'])[message.id] == true;
    final pinned = info['pinned'] == true;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final items = <(String, IconData, String, bool)>[
      if (!message.recalled) ...[
        ('copy', PhosphorIconsRegular.copy, 'Copy tin nhắn', false),
        (
          'pin',
          pinned
              ? PhosphorIconsRegular.pushPinSlash
              : PhosphorIconsRegular.pushPin,
          pinned ? 'Bỏ ghim tin' : 'Ghim tin nhắn',
          false,
        ),
        (
          'mark',
          marked ? PhosphorIconsFill.star : PhosphorIconsRegular.star,
          marked ? 'Bỏ đánh dấu' : 'Đánh dấu tin nhắn',
          false,
        ),
      ],
      ('select', PhosphorIconsRegular.listChecks, 'Chọn nhiều tin nhắn', false),
      if (!message.recalled) ...[
        if (message.kind == 'image' || message.kind == 'file')
          (
            'anchor',
            PhosphorIconsRegular.mapPin,
            message.kind == 'image' ? 'Hỏi ngay trên ảnh' : 'Hỏi về tệp này',
            false,
          ),
        if (parent?.kind == 'question' && parent?.senderId == repo.uid)
          (
            'answer',
            PhosphorIconsRegular.checkCircle,
            'Chốt làm đáp án cho câu hỏi',
            false,
          ),
      ],
    ];
    final destructive = <(String, IconData, String, bool)>[
      if (!message.recalled && message.senderId == repo.uid)
        (
          'recall',
          PhosphorIconsRegular.arrowCounterClockwise,
          'Thu hồi với mọi người',
          true,
        ),
      ('hide', PhosphorIconsRegular.trash, 'Xóa ở phía tôi', true),
    ];

    PopupMenuItem<String> buildItem((String, IconData, String, bool) item) =>
        PopupMenuItem(
          value: item.$1,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                item.$2,
                size: 18,
                color: item.$4 ? colors.error : colors.onSurfaceVariant,
              ),
              const SizedBox(width: 10),
              Text(
                item.$3,
                style: item.$4 ? TextStyle(color: colors.error) : null,
              ),
            ],
          ),
        );

    return PopupMenuButton<String>(
      tooltip: 'Tùy chọn tin nhắn',
      icon: Icon(
        PhosphorIconsRegular.dotsThree,
        size: 18,
        color: colors.onSurfaceVariant,
      ),
      constraints: const BoxConstraints.tightFor(width: 36, height: 34),
      padding: EdgeInsets.zero,
      position: PopupMenuPosition.under,
      onSelected: (action) =>
          perform(() => messageAction(action, message, pinned, marked, parent)),
      itemBuilder: (_) => [
        PopupMenuItem<String>(
          enabled: false,
          height: 32,
          child: Text(
            'Gửi lúc ${timeLabel(message.createdAt, full: true)}',
            style: theme.textTheme.labelSmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ),
        for (final entry in items) buildItem(entry),
        if (items.isNotEmpty && destructive.isNotEmpty)
          const PopupMenuDivider(),
        for (final entry in destructive) buildItem(entry),
      ],
    );
  }

  Future<void> messageAction(
    String action,
    ChatMessage message,
    bool pinned,
    bool marked,
    ChatMessage? parent,
  ) async {
    if (activeActionMessage != null || activeTextSelectionMessage != null) {
      refresh(() {
        activeActionMessage = null;
        activeTextSelectionMessage = null;
      });
    }
    final path = 'interactions/${chat.id}/${message.id}';
    switch (action) {
      case 'copy':
        await Clipboard.setData(ClipboardData(text: message.content));
        if (mounted) messageFeedback('Đã sao chép tin nhắn');
      case 'pin':
        await repo.write('$path/pinned', pinned ? null : true);
      case 'mark':
        await repo.preference(
          chat.id,
          'marked/${message.id}',
          marked ? null : true,
        );
        if (mounted) {
          messageFeedback(
            marked ? 'Đã bỏ đánh dấu' : 'Đã đánh dấu riêng cho bạn',
          );
        }
      case 'select':
        refresh(() => selectedMessages[message.id] = message);
      case 'anchor':
        if (message.kind == 'image') {
          await openImageQuestions(message, picking: true);
        } else {
          startReply(message, ask: true);
        }
      case 'answer':
        await repo.write(
          'interactions/${chat.id}/${parent!.id}/answer',
          message.id,
        );
        if (mounted) messageFeedback('Đã chốt đáp án. Có thể mở Thẻ tự ôn.');
      case 'recall':
        if (await choose('Thu hồi tin này cho tất cả thành viên?', [
                  ('yes', 'Thu hồi'),
                  ('no', 'Hủy'),
                ]) ==
                'yes' &&
            mounted) {
          await repo.recall(chat.id, message);
        }
      case 'hide':
        await hideSelected([message]);
    }
  }

  void messageFeedback(String text) => ScaffoldMessenger.of(context)
      .showSnackBar(
        SnackBar(content: Text(text), duration: const Duration(seconds: 2)),
      );

  Future<void> hideSelected(List<ChatMessage> messages) async {
    if (await choose('Xóa ${messages.length} tin ở phía bạn?', [
              ('yes', 'Xóa'),
              ('no', 'Hủy'),
            ]) !=
            'yes' ||
        !mounted) {
      return;
    }
    await repo.hideMessages(chat.id, messages);
    if (mounted) refresh(() => selectedMessages.clear());
  }

  Widget selectionControls(bool enabled) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return SafeArea(
      top: false,
      child: Container(
        decoration: BoxDecoration(
          color: theme.brightness == Brightness.dark
              ? colors.surfaceContainerLow
              : colors.surfaceContainerLowest,
          border: Border(top: BorderSide(color: colors.outlineVariant)),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
        child: Row(
          children: [
            IconButton(
              tooltip: 'Bỏ chọn tin nhắn',
              icon: const Icon(PhosphorIconsRegular.x),
              onPressed: () => refresh(() => selectedMessages.clear()),
            ),
            Expanded(
              child: Text(
                'Đã chọn ${selectedMessages.length} tin',
                style: theme.textTheme.titleSmall,
              ),
            ),
            IconButton(
              tooltip: 'Chuyển tiếp tin đã chọn',
              icon: const Icon(PhosphorIconsRegular.shareFat),
              onPressed:
                  !enabled || selectedMessages.values.any((m) => m.recalled)
                  ? null
                  : () => perform(
                      () => forwardSelected(selectedMessages.values.toList()),
                    ),
            ),
            IconButton(
              tooltip: 'Xóa tin đã chọn ở phía tôi',
              icon: Icon(PhosphorIconsRegular.trash, color: colors.error),
              onPressed: enabled
                  ? () => perform(
                      () => hideSelected(selectedMessages.values.toList()),
                    )
                  : null,
            ),
          ],
        ),
      ),
    );
  }

  Future<void> forwardSelected(List<ChatMessage> messages) async {
    final destinations = await repo.watchConversations(repo.uid).first;
    if (!mounted) return;
    final targets = destinations.where((c) => c.id != chat.id).toList();
    final picked = <String>{};
    final result = await showModalBottomSheet<Set<String>>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheet) => StatefulBuilder(
        builder: (context, change) {
          final theme = Theme.of(context);
          final colors = theme.colorScheme;
          return SafeArea(
            child: FractionallySizedBox(
              heightFactor: .62,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                    child: Text(
                      'Chuyển tiếp ${messages.length} tin nhắn',
                      style: theme.textTheme.titleLarge,
                    ),
                  ),
                  Divider(height: 1, color: colors.outlineVariant),
                  Expanded(
                    child: targets.isEmpty
                        ? const StatePanel(
                            'Bạn chưa có hội thoại khác.',
                            icon: PhosphorIconsRegular.shareFat,
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            itemCount: targets.length,
                            separatorBuilder: (_, _) => Divider(
                              height: 1,
                              indent: 64,
                              color: colors.outlineVariant,
                            ),
                            itemBuilder: (_, i) {
                              final target = targets[i];
                              return CheckboxListTile(
                                secondary: ChatAvatar(
                                  target.title,
                                  group: target.type == ChatType.group,
                                  avatar: target.avatar,
                                  repo: repo,
                                  uid: target.peerUid,
                                  roomId: target.id,
                                  radius: 20,
                                ),
                                title: Text(target.title),
                                subtitle: target.archived
                                    ? const Text('Đã lưu trữ')
                                    : null,
                                value: picked.contains(target.id),
                                onChanged:
                                    picked.length >= 5 &&
                                        !picked.contains(target.id)
                                    ? null
                                    : (selected) => change(() {
                                        if (selected == true) {
                                          picked.add(target.id);
                                        } else {
                                          picked.remove(target.id);
                                        }
                                      }),
                              );
                            },
                          ),
                  ),
                  Container(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                    decoration: BoxDecoration(
                      border: Border(
                        top: BorderSide(color: colors.outlineVariant),
                      ),
                    ),
                    child: FilledButton.icon(
                      icon: const Icon(PhosphorIconsRegular.shareFat),
                      label: Text(
                        picked.isEmpty
                            ? 'Gửi chuyển tiếp'
                            : 'Gửi tới ${picked.length} hội thoại',
                      ),
                      onPressed: picked.isEmpty
                          ? null
                          : () => Navigator.pop(sheet, picked),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
    if (result == null || !mounted) return;
    await repo.forwardMessages(chat.id, messages, result);
    if (!mounted) return;
    refresh(() => selectedMessages.clear());
    messageFeedback('Đã chuyển tiếp ${messages.length} tin nhắn');
  }
}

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
  const _MessageCaption(this.icon, this.text, {this.semanticsLabel});

  final IconData icon;
  final String text;
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, size: 16),
      const SizedBox(width: 5),
      Flexible(
        child: Text(
          text,
          semanticsLabel: semanticsLabel,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
      ),
    ],
  );
}

class _MessageQuote extends StatelessWidget {
  const _MessageQuote(this.label);

  final String label;

  @override
  Widget build(BuildContext context) => label.startsWith('↳ ')
      ? _MessageCaption(
          PhosphorIconsRegular.quotes,
          label.substring(2),
          semanticsLabel: label,
        )
      : Text(label, maxLines: 2, overflow: TextOverflow.ellipsis);
}

class _ReactionCount extends StatelessWidget {
  const _ReactionCount(this.emoji, this.count);

  final String emoji;
  final int count;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      container: true,
      label: '$emoji $count',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
          color: colors.surfaceContainerLowest,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: colors.outlineVariant),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _ReactionIcon(emoji, size: 14),
            const SizedBox(width: 3),
            Text(
              '$count',
              style: Theme.of(context).textTheme.labelSmall
                  ?.copyWith(fontWeight: FontWeight.w600),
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
    overlay.hide();
  }

  void leaveReactions() {
    dismiss?.cancel();
    dismiss = Timer(const Duration(milliseconds: 220), hideReactions);
  }

  @override
  void didUpdateWidget(covariant _MessageActions oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (overlay.isShowing &&
        (!widget.enabled || widget.recalled || widget.selection != null)) {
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

  Widget reactionPalette(BuildContext context, Alignment edge) {
    final colors = Theme.of(context).colorScheme;
    return SizedBox.expand(
      child: Stack(
        children: [
          CompositedTransformFollower(
            link: link,
            showWhenUnlinked: false,
            targetAnchor: edge,
            followerAnchor: (widget.alignStart || widget.own)
                ? Alignment.bottomRight
                : Alignment.bottomLeft,
            offset: const Offset(0, -2),
            child: MouseRegion(
              onEnter: (_) => dismiss?.cancel(),
              onExit: (_) => leaveReactions(),
              child: Material(
                elevation: 5,
                color: colors.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(24),
                clipBehavior: Clip.antiAlias,
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: (MediaQuery.sizeOf(context).width - 48)
                        .clamp(96, 432)
                        .toDouble(),
                  ),
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (final reaction in _reactions.entries)
                          IconButton(
                            constraints: const BoxConstraints.tightFor(
                              width: 35,
                              height: 40,
                            ),
                            padding: EdgeInsets.zero,
                            tooltip: reaction.value,
                            isSelected: widget.myReaction == reaction.key,
                            style: widget.myReaction == reaction.key
                                ? IconButton.styleFrom(
                                    backgroundColor: colors.primaryContainer,
                                  )
                                : null,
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
    final colors = Theme.of(context).colorScheme;
    final leftAligned = widget.alignStart || !widget.own;
    final edge = widget.alignStart
        ? Alignment.topRight
        : (leftAligned ? Alignment.topLeft : Alignment.topRight);
    final showActions = hovered || widget.expanded || overlay.isShowing;
    Widget compactAction({
      required String tooltip,
      required VoidCallback onPressed,
      required Widget icon,
    }) => IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      icon: icon,
      iconSize: 18,
      constraints: const BoxConstraints.tightFor(width: 34, height: 34),
      padding: EdgeInsets.zero,
      visualDensity: VisualDensity.compact,
    );

    final actionBar = CompositedTransformTarget(
      link: link,
      child: OverlayPortal(
        controller: overlay,
        overlayChildBuilder: (context) => reactionPalette(context, edge),
        child: Material(
          elevation: 2,
          color: colors.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(999),
          clipBehavior: Clip.antiAlias,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: colors.outlineVariant.withValues(alpha: 0.7),
              ),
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
                    onPressed: () {
                      widget.onDismissExpanded?.call();
                      widget.onSelectText!();
                    },
                    icon: const Icon(PhosphorIconsRegular.cursorText),
                  ),
                if (widget.enabled) widget.menu,
              ],
            ),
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
                right: widget.alignStart ? 8 : (leftAligned ? 12 : null),
                left: widget.alignStart ? null : (leftAligned ? null : 12),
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

  Widget replyMention(ChatMessage message) => StreamBuilder(
    stream: profiles.putIfAbsent(
      message.senderId,
      () => repo.value(profileReadPath(repo.uid, message.senderId)),
    ),
    builder: (context, snapshot) => Text(
      '@${fields(snapshot.data)['displayName'] ?? (message.senderId == repo.uid ? 'Bạn' : 'Bạn học')}',
      style: TextStyle(
        color: Theme.of(context).colorScheme.primary,
        fontWeight: FontWeight.w700,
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
    return PopupMenuButton<String>(
      tooltip: 'Tùy chọn tin nhắn',
      icon: const Icon(PhosphorIconsRegular.dotsThree),
      position: PopupMenuPosition.under,
      onSelected: (action) =>
          perform(() => messageAction(action, message, pinned, marked, parent)),
      itemBuilder: (_) => [
        for (final (value, icon, title) in [
          if (!message.recalled) ...[
            ('copy', PhosphorIconsRegular.copy, 'Copy tin nhắn'),
            (
              'pin',
              PhosphorIconsRegular.pushPin,
              pinned ? 'Bỏ ghim tin' : 'Ghim tin nhắn',
            ),
            (
              'mark',
              PhosphorIconsRegular.star,
              marked ? 'Bỏ đánh dấu' : 'Đánh dấu tin nhắn',
            ),
          ],
          ('select', PhosphorIconsRegular.listChecks, 'Chọn nhiều tin nhắn'),
          if (!message.recalled) ...[
            if (message.kind == 'image' || message.kind == 'file')
              (
                'anchor',
                PhosphorIconsRegular.mapPin,
                message.kind == 'image'
                    ? 'Hỏi ngay trên ảnh'
                    : 'Hỏi về tệp này',
              ),
            if (parent?.kind == 'question' && parent?.senderId == repo.uid)
              (
                'answer',
                PhosphorIconsRegular.checkCircle,
                'Chốt làm đáp án cho câu hỏi',
              ),
            if (message.senderId == repo.uid)
              (
                'recall',
                PhosphorIconsRegular.arrowCounterClockwise,
                'Thu hồi với mọi người',
              ),
          ],
          ('hide', PhosphorIconsRegular.trash, 'Xóa ở phía tôi'),
        ])
          PopupMenuItem(
            value: value,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  icon,
                  size: 20,
                  color: value == 'hide'
                      ? Theme.of(context).colorScheme.error
                      : null,
                ),
                const SizedBox(width: 12),
                Text(title),
              ],
            ),
          ),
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

  Widget selectionControls(bool enabled) => SafeArea(
    top: false,
    child: ListTile(
      leading: IconButton(
        tooltip: 'Bỏ chọn tin nhắn',
        icon: const Icon(PhosphorIconsRegular.x),
        onPressed: () => refresh(() => selectedMessages.clear()),
      ),
      title: Text('Đã chọn ${selectedMessages.length} tin'),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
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
            icon: const Icon(PhosphorIconsRegular.trash),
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
        builder: (context, change) => SafeArea(
          child: FractionallySizedBox(
            heightFactor: .6,
            child: Column(
              children: [
                Text(
                  'Chuyển tiếp ${messages.length} tin nhắn',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                Expanded(
                  child: targets.isEmpty
                      ? const Center(child: Text('Bạn chưa có hội thoại khác.'))
                      : ListView(
                          children: [
                            for (final target in targets)
                              CheckboxListTile(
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
                              ),
                          ],
                        ),
                ),
                Padding(
                  padding: const EdgeInsets.all(12),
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
        ),
      ),
    );
    if (result == null || !mounted) return;
    await repo.forwardMessages(chat.id, messages, result);
    if (!mounted) return;
    refresh(() => selectedMessages.clear());
    messageFeedback('Đã chuyển tiếp ${messages.length} tin nhắn');
  }
}

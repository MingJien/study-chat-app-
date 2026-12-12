part of 'chat_screen.dart';

class _QuestionText extends StatefulWidget {
  const _QuestionText(
    this.text, {
    this.style,
    this.marks = const [],
    this.onAsk,
    this.selectable = false,
    this.selectAllOnEntry = false,
    this.showInlineAskButton = false,
    this.onExitSelection,
    this.searchTerm = '',
  });
  final String text;
  final TextStyle? style;
  final Iterable<QuestionAnchor> marks;
  final ValueChanged<QuestionAnchor>? onAsk;
  final bool selectable;
  final bool selectAllOnEntry;
  final bool showInlineAskButton;
  final VoidCallback? onExitSelection;
  final String searchTerm;

  @override
  State<_QuestionText> createState() => _QuestionTextState();
}

class _QuestionTextState extends State<_QuestionText> {
  final selection = SelectionListenerNotifier();
  final selectionKey = GlobalKey<SelectionAreaState>();
  final selectionFocus = FocusNode();
  QuestionAnchor? selected;
  int _entryRevision = 0;
  final linkTaps = <String, TapGestureRecognizer>{};

  @override
  void initState() {
    super.initState();
    selection.addListener(updateSelection);
    if (widget.selectable && widget.selectAllOnEntry) {
      _scheduleSelectAll();
    }
  }

  @override
  void didUpdateWidget(_QuestionText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.selectable && oldWidget.selectable) {
      _entryRevision++;
      selected = null;
    } else if (widget.selectable &&
        widget.selectAllOnEntry &&
        (!oldWidget.selectable ||
            !oldWidget.selectAllOnEntry ||
            widget.text != oldWidget.text)) {
      _scheduleSelectAll();
    }
  }

  static const int _maxAutoSelectAttempts = 8;

  void _scheduleSelectAll() {
    final revision = ++_entryRevision;
    _attemptSelectAll(revision, attempt: 0, requestedFocus: false);
  }

  void _attemptSelectAll(
    int revision, {
    required int attempt,
    required bool requestedFocus,
  }) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_canSelectAll(revision) || _hasSelectedRange()) return;
      if (!requestedFocus) {
        selectionFocus.requestFocus();
      }

      // Notifier.registered alone does not imply nested SelectionContainer
      // registrars have flushed their Selectables; retry across bounded
      // frames only until a non-empty selection range is observed.
      final area = selectionKey.currentState;
      if (area != null) {
        area.selectableRegion.selectAll(SelectionChangedCause.toolbar);
        if (_hasSelectedRange()) return;
      }

      if (attempt + 1 < _maxAutoSelectAttempts) {
        _attemptSelectAll(revision, attempt: attempt + 1, requestedFocus: true);
      }
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  bool _hasSelectedRange() {
    if (!selection.registered) return false;
    final range = selection.selection.range;
    return range != null && range.startOffset != range.endOffset;
  }

  bool _canSelectAll(int revision) =>
      mounted &&
      revision == _entryRevision &&
      widget.selectable &&
      widget.selectAllOnEntry;

  QuestionAnchor? _currentAnchor() {
    if (!selection.registered) return null;
    final range = selection.selection.range;
    if (range == null) return null;
    final start = range.startOffset, end = range.endOffset;
    final candidate = QuestionAnchor.text(
      start < end ? start : end,
      start < end ? end : start,
    );
    return candidate.excerpt(widget.text)?.trim().isNotEmpty == true
        ? candidate
        : null;
  }

  void updateSelection() {
    final anchor = _currentAnchor();
    if (anchor == selected) return;
    setState(() => selected = anchor);
  }

  @override
  void dispose() {
    _entryRevision++;
    selectionFocus.dispose();
    for (final gesture in linkTaps.values) {
      gesture.dispose();
    }
    selection.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final text = widget.text;
    final marks = widget.marks.where((a) => a.excerpt(text) != null).toList();
    final hits = searchRanges(text, widget.searchTerm);
    final links = chatLinks(text);
    final used = links.map((link) => link.$3).toSet();
    for (final key
        in linkTaps.keys.where((key) => !used.contains(key)).toList()) {
      linkTaps.remove(key)?.dispose();
    }
    final edges = {
      0,
      text.length,
      for (final a in marks) ...[a.first, a.second],
      for (final (start, end) in hits) ...[start, end],
      for (final (start, end, _) in links) ...[start, end],
    }.toList()..sort();
    final background = Theme.of(context).colorScheme.tertiaryContainer;
    final markedText = Theme.of(context).colorScheme.onTertiaryContainer;
    final paragraph = Text.rich(
      TextSpan(
        children: [
          for (var i = 1; i < edges.length; i++)
            for (final link in [
              links
                  .where((l) => l.$1 <= edges[i - 1] && l.$2 >= edges[i])
                  .firstOrNull,
            ])
              TextSpan(
                text: text.substring(edges[i - 1], edges[i]),
                recognizer: link == null
                    ? null
                    : linkTaps.putIfAbsent(
                        link.$3,
                        () =>
                            TapGestureRecognizer()
                              ..onTap = () => openChatLink(context, link.$3),
                      ),
                style: hits.any((h) => h.$1 <= edges[i - 1] && h.$2 >= edges[i])
                    ? TextStyle(
                        backgroundColor: background,
                        color: markedText,
                        fontWeight: FontWeight.w700,
                      )
                    : marks.any(
                        (mark) =>
                            mark.first <= edges[i - 1] &&
                            mark.second >= edges[i],
                      )
                    ? TextStyle(
                        backgroundColor: background,
                        color: markedText,
                        decoration: TextDecoration.underline,
                      )
                    : link != null
                    ? TextStyle(
                        color:
                            widget.style?.color ??
                            Theme.of(context).colorScheme.primary,
                        decoration: TextDecoration.underline,
                      )
                    : null,
              ),
        ],
      ),
      style: widget.style,
      semanticsLabel: links.isEmpty ? text : null,
    );
    if (!widget.selectable) return paragraph;
    final selectableArea = TapRegion(
      groupId: SelectableRegion,
      onTapOutside: widget.onExitSelection == null
          ? null
          : (_) => widget.onExitSelection!(),
      child: SelectionArea(
        key: selectionKey,
        focusNode: selectionFocus,
        contextMenuBuilder: (context, region) => TapRegion(
          groupId: SelectableRegion,
          child: AdaptiveTextSelectionToolbar.buttonItems(
            anchors: region.contextMenuAnchors,
            buttonItems: [
              if (widget.onAsk != null)
                if ((selected ?? _currentAnchor()) case final anchor?)
                  ContextMenuButtonItem(
                    label: 'Hỏi về đoạn này',
                    onPressed: () {
                      region.hideToolbar();
                      widget.onExitSelection?.call();
                      widget.onAsk!(anchor);
                    },
                  ),
              for (final item in region.contextMenuButtonItems)
                if (item.type == ContextMenuButtonType.copy &&
                    item.onPressed != null &&
                    widget.onExitSelection != null)
                  item.copyWith(
                    onPressed: () {
                      item.onPressed!();
                      widget.onExitSelection?.call();
                    },
                  )
                else
                  item,
            ],
          ),
        ),
        child: SelectionListener(
          selectionNotifier: selection,
          child: paragraph,
        ),
      ),
    );
    if (!widget.showInlineAskButton) return selectableArea;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        selectableArea,
        if (widget.onAsk != null)
          if (selected case final anchor?)
            TextButton.icon(
              onPressed: () => widget.onAsk!(anchor),
              icon: const Icon(PhosphorIconsRegular.chatTeardropText, size: 17),
              label: const Text('Hỏi về đoạn này'),
            ),
      ],
    );
  }
}

class _MarkedImage extends StatefulWidget {
  const _MarkedImage(
    this.bytes, {
    required this.name,
    required this.marks,
    required this.onMark,
    this.onPick,
  });
  final Uint8List bytes;
  final String name;
  final Map<String, QuestionAnchor> marks;
  final ValueChanged<String> onMark;
  final ValueChanged<QuestionAnchor>? onPick;

  @override
  State<_MarkedImage> createState() => _MarkedImageState();
}

class _MarkedImageState extends State<_MarkedImage> {
  late final provider = ResizeImage(
    MemoryImage(widget.bytes),
    width: 800,
    height: 800,
    policy: ResizeImagePolicy.fit,
    allowUpscaling: false,
  );
  late final ImageStreamListener listener;
  late final ImageStream stream;
  Size? pixels;
  bool failed = false;

  @override
  void initState() {
    super.initState();
    stream = provider.resolve(ImageConfiguration.empty);
    listener = ImageStreamListener(
      (info, _) {
        final size = Size(
          info.image.width.toDouble(),
          info.image.height.toDouble(),
        );
        info.dispose();
        if (mounted && pixels != size) setState(() => pixels = size);
      },
      onError: (error, stack) {
        if (mounted) setState(() => failed = true);
      },
    );
    stream.addListener(listener);
  }

  @override
  void dispose() {
    stream.removeListener(listener);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, box) {
      if (failed) return const Text('Không đọc được ảnh.');
      if (pixels == null) {
        return const Center(child: CircularProgressIndicator());
      }
      final frame = applyBoxFit(
        BoxFit.contain,
        pixels!,
        Size(box.maxWidth, 350),
      ).destination;
      return Center(
        child: SizedBox.fromSize(
          size: frame,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: GestureDetector(
                  onTapUp: widget.onPick == null
                      ? null
                      : (tap) {
                          final p = tap.localPosition;
                          widget.onPick!(
                            QuestionAnchor.image(
                              (p.dx / frame.width * 10000).round().clamp(
                                0,
                                10000,
                              ),
                              (p.dy / frame.height * 10000).round().clamp(
                                0,
                                10000,
                              ),
                            ),
                          );
                        },
                  child: Image(
                    image: provider,
                    fit: BoxFit.fill,
                    semanticLabel: widget.name,
                  ),
                ),
              ),
              for (final (i, item) in widget.marks.entries.indexed)
                Positioned(
                  left: item.value.first / 10000 * frame.width - 22,
                  top: item.value.second / 10000 * frame.height - 22,
                  child: IconButton.filled(
                    constraints: const BoxConstraints.tightFor(
                      width: 44,
                      height: 44,
                    ),
                    tooltip: item.key == ''
                        ? 'Điểm đang chọn'
                        : 'Mở câu hỏi tại điểm ${i + 1}',
                    onPressed: () => widget.onMark(item.key),
                    icon: Icon(
                      item.key == ''
                          ? PhosphorIconsRegular.mapPinPlus
                          : PhosphorIconsFill.mapPin,
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
    },
  );
}

Map<String, QuestionAnchor> questionMarks(
  Map<String, dynamic> raw,
  Map<String, dynamic> preferences,
) => {
  for (final e in raw.entries)
    if (!fields(preferences['hidden']).containsKey(e.key))
      e.key: ?QuestionAnchor.decode(e.value),
};

String anchorPrompt(ChatMessage source, QuestionAnchor anchor) => anchor.isImage
    ? 'Hỏi ngay trên ảnh · ${source.content}'
    : 'Hỏi về đoạn · ${anchor.excerpt(source.content) ?? ''}';

String replyLabel(
  ChatMessage message,
  ChatMessage? source,
  Map<String, dynamic> preferences,
) {
  final anchor = message.anchor;
  if (anchor == null && message.kind == 'question' && source?.kind == 'file') {
    return 'Hỏi về tệp · ${source!.content}';
  }
  if (anchor == null) return '↳ ${source?.content ?? 'Trả lời tin nhắn trước'}';
  if (source != null && !source.recalled) return anchorPrompt(source, anchor);
  if (source?.recalled == true ||
      fields(preferences['hidden']).containsKey(message.replyTo)) {
    return 'Nguồn câu hỏi không còn hiển thị';
  }
  return anchor.isImage ? 'Hỏi ngay trên ảnh' : 'Hỏi về một đoạn chữ';
}

extension _AnchoredQuestions on _ChatScreenState {
  void startAnchoredQuestion(
    ChatMessage source,
    QuestionAnchor anchor, {
    bool focusInput = true,
  }) {
    if (!mounted || sending || !repo.online || selectedMessages.isNotEmpty) {
      return;
    }
    refresh(() {
      replying = source;
      draftAnchor = anchor;
      question = true;
      retryId = null;
      error = null;
    });
    if (focusInput) inputFocus.requestFocus();
  }

  Future<void> openAnchorSource(ChatMessage question) async {
    final source = await replyTarget(
      question.replyTo!,
      await repo.getCachedMessages(chat.id),
    );
    if (source == null || source.recalled) {
      throw const ChatFailure('Nguồn câu hỏi không còn hiển thị.');
    }
    await focusMessage(source);
    if (!mounted) return;
    if (question.anchor!.isImage) {
      await openImageQuestions(source, selectedId: question.id);
    } else {
      await openTextQuestions(source, selectedId: question.id);
    }
  }

  Future<void> openImageQuestions(
    ChatMessage source, {
    bool picking = false,
    String? selectedId,
  }) async {
    final packet = await repo.rest.request(
      repo.uid,
      'GET',
      'attachments/${chat.id}/${source.id}',
    );
    if (packet is! String) throw const ChatFailure('Ảnh đã được thu hồi.');
    final bytes = base64Decode(packet);
    if (!mounted) return;
    await showQuestionSource(
      source,
      image: bytes,
      picking: picking,
      selectedId: selectedId,
    );
  }

  Future<void> openTextQuestions(ChatMessage source, {String? selectedId}) =>
      showQuestionSource(source, selectedId: selectedId);

  Future<void> showQuestionSource(
    ChatMessage source, {
    Uint8List? image,
    bool picking = false,
    String? selectedId,
  }) async {
    final sourceStream = repo.online
        ? repo.value('messages/${chat.id}/${source.id}')
        : null;
    final anchorStream = repo.online
        ? repo.value('interactions/${chat.id}/${source.id}/anchors')
        : null;
    final result = await showDialog<QuestionAnchor>(
      context: context,
      useRootNavigator: false,
      builder: (dialog) {
        var pickMode = picking;
        QuestionAnchor? picked;
        String? focused = selectedId;
        return StatefulBuilder(
          builder: (context, update) => StreamBuilder(
            stream: sourceStream,
            builder: (_, current) => StreamBuilder(
              stream: preferences,
              builder: (_, pref) {
                final settings = fields(pref.data);
                final live = current.connectionState == ConnectionState.active
                    ? ChatMessage.decode(source.id, current.data)
                    : source;
                if (current.hasError ||
                    live == null ||
                    live.recalled ||
                    repo.visible([live], settings).isEmpty) {
                  return AlertDialog(
                    title: const Text('Nguồn câu hỏi không còn hiển thị'),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(dialog),
                        child: const Text('Đóng'),
                      ),
                    ],
                  );
                }
                return StreamBuilder(
                  stream: anchorStream,
                  builder: (_, snapshot) {
                    final marks = questionMarks(
                      fields(snapshot.data),
                      settings,
                    );
                    final highlight = marks[focused];
                    final highlights = highlight == null
                        ? marks.values
                        : [highlight];
                    return AlertDialog(
                      title: Text(
                        image != null ? live.content : 'Câu hỏi tại đoạn chữ',
                      ),
                      content: SizedBox(
                        width: 540,
                        child: SingleChildScrollView(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (pickMode)
                                const Padding(
                                  padding: EdgeInsets.only(bottom: 12),
                                  child: Text(
                                    'Chạm vào vị trí trên ảnh bạn muốn hỏi.',
                                  ),
                                ),
                              if (image == null)
                                _QuestionText(
                                  live.content,
                                  marks: highlights,
                                  selectable: true,
                                  showInlineAskButton: true,
                                  onAsk: repo.online
                                      ? (value) => Navigator.pop(dialog, value)
                                      : null,
                                )
                              else
                                _MarkedImage(
                                  image,
                                  name: live.content,
                                  marks: pickMode
                                      ? {if (picked != null) '': picked!}
                                      : marks,
                                  onMark: (id) {
                                    if (id.isNotEmpty) {
                                      update(() => focused = id);
                                    }
                                  },
                                  onPick: pickMode
                                      ? (value) => update(() => picked = value)
                                      : null,
                                ),
                              if (!pickMode)
                                for (final (i, e) in marks.entries.indexed)
                                  ListTile(
                                    selected: focused == e.key,
                                    leading: const Icon(
                                      PhosphorIconsRegular.chatsCircle,
                                    ),
                                    title: Text(
                                      e.value.excerpt(live.content) ??
                                          'Câu hỏi tại điểm ${i + 1}',
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    onTap: () => update(() => focused = e.key),
                                  ),
                              if (!pickMode && marks.containsKey(focused))
                                _MarkedQuestion(
                                  repo,
                                  chat.id,
                                  focused!,
                                  settings,
                                  key: ValueKey(focused),
                                  onReply: (target) {
                                    Navigator.pop(dialog);
                                    refresh(() {
                                      replying = target;
                                      draftAnchor = null;
                                      question = false;
                                      retryId = null;
                                    });
                                    inputFocus.requestFocus();
                                  },
                                ),
                            ],
                          ),
                        ),
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(dialog),
                          child: const Text('Đóng'),
                        ),
                        if (image != null && repo.online)
                          FilledButton(
                            onPressed: pickMode && picked == null
                                ? null
                                : () {
                                    if (pickMode) {
                                      Navigator.pop(dialog, picked);
                                    } else {
                                      update(() => pickMode = true);
                                    }
                                  },
                            child: Text(
                              pickMode
                                  ? 'Hỏi tại điểm này'
                                  : 'Hỏi ngay trên ảnh',
                            ),
                          ),
                      ],
                    );
                  },
                );
              },
            ),
          ),
        );
      },
    );
    if (result != null && mounted) startAnchoredQuestion(source, result);
  }
}

class _MarkedQuestion extends StatefulWidget {
  const _MarkedQuestion(
    this.repo,
    this.cid,
    this.mid,
    this.preferences, {
    required this.onReply,
    super.key,
  });
  final ChatRepository repo;
  final String cid, mid;
  final Map<String, dynamic> preferences;
  final ValueChanged<ChatMessage> onReply;

  @override
  State<_MarkedQuestion> createState() => _MarkedQuestionState();
}

class _MarkedQuestionState extends State<_MarkedQuestion> {
  late final question = widget.repo.value(
    'messages/${widget.cid}/${widget.mid}',
  );
  late final info = widget.repo.value(
    'interactions/${widget.cid}/${widget.mid}',
  );
  String? answerId;
  Stream<Object?>? answer;

  @override
  Widget build(BuildContext context) => StreamBuilder(
    stream: question,
    builder: (_, q) {
      final item = ChatMessage.decode(widget.mid, q.data);
      if (q.connectionState == ConnectionState.waiting) {
        return const LinearProgressIndicator();
      }
      if (item == null ||
          item.recalled ||
          widget.repo.visible([item], widget.preferences).isEmpty) {
        return const Text('Câu hỏi không còn hiển thị.');
      }
      return StreamBuilder(
        stream: info,
        builder: (_, snapshot) {
          final meta = fields(snapshot.data);
          final accepted = meta['answer'] as String?;
          if (answerId != accepted) {
            answerId = accepted;
            answer = accepted == null
                ? null
                : widget.repo.value('messages/${widget.cid}/$accepted');
          }
          final followers = fields(meta['followers']);
          final following = followers[widget.repo.uid] == true;
          final theme = Theme.of(context);
          final colors = theme.colorScheme;
          return Container(
            margin: const EdgeInsets.only(top: 10),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: theme.brightness == Brightness.dark
                  ? colors.surfaceContainerLow
                  : colors.surfaceContainerLowest,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: colors.outlineVariant),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.content,
                  style: theme.textTheme.titleMedium?.copyWith(fontSize: 15),
                ),
                if (answer != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: StreamBuilder(
                      stream: answer,
                      builder: (_, snap) {
                        final reply = ChatMessage.decode(accepted!, snap.data);
                        return reply != null &&
                                !reply.recalled &&
                                widget.repo.visible([
                                  reply,
                                ], widget.preferences).isNotEmpty
                            ? Text(
                                'Lời giải đã chốt · ${reply.content}',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: colors.primary,
                                  fontWeight: FontWeight.w600,
                                ),
                              )
                            : const SizedBox.shrink();
                      },
                    ),
                  ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    TextButton(
                      onPressed: () => widget.onReply(item),
                      child: const Text('Trả lời câu hỏi'),
                    ),
                    if (item.senderId != widget.repo.uid)
                      _FollowQuestionButton(
                        repo: widget.repo,
                        cid: widget.cid,
                        mid: item.id,
                        following: following,
                        enabled: widget.repo.online,
                      ),
                  ],
                ),
              ],
            ),
          );
        },
      );
    },
  );
}

class _FollowQuestionButton extends StatefulWidget {
  const _FollowQuestionButton({
    super.key,
    required this.repo,
    required this.cid,
    required this.mid,
    required this.following,
    required this.enabled,
  });

  final ChatRepository repo;
  final String cid, mid;
  final bool following, enabled;

  @override
  State<_FollowQuestionButton> createState() => _FollowQuestionButtonState();
}

class _FollowQuestionButtonState extends State<_FollowQuestionButton> {
  bool _saving = false;
  bool? _saved;
  bool get _following => _saved ?? widget.following;

  @override
  void didUpdateWidget(covariant _FollowQuestionButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.following != widget.following) _saved = null;
  }

  Future<void> _toggle() async {
    final next = !_following;
    setState(() => _saving = true);
    try {
      await widget.repo.followQuestion(widget.cid, widget.mid, next);
      if (!mounted) return;
      setState(() => _saved = widget.following == next ? null : next);
      final messenger = ScaffoldMessenger.of(context);
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            next ? 'Đã theo dõi câu hỏi' : 'Đã bỏ theo dõi câu hỏi',
          ),
          action: next
              ? SnackBarAction(
                  label: 'Xem câu theo dõi',
                  onPressed: () {
                    if (mounted) {
                      FollowedQuestionsPage.open(
                        context,
                        widget.repo,
                        cid: widget.cid,
                      );
                    }
                  },
                )
              : null,
        ),
      );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(readableError(error))));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final activeBg = colors.primaryContainer;
    final idleBg = theme.brightness == Brightness.dark
        ? colors.surfaceContainerLow
        : colors.surfaceContainerLowest;
    return Material(
      color: _following ? activeBg : idleBg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(999),
        side: BorderSide(
          color: _following
              ? colors.primary.withValues(alpha: 0.35)
              : colors.outlineVariant,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: widget.enabled && !_saving ? _toggle : null,
        borderRadius: BorderRadius.circular(999),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_saving)
                const SizedBox.square(
                  dimension: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              else
                Icon(
                  _following
                      ? PhosphorIconsFill.bookmarkSimple
                      : PhosphorIconsRegular.handWaving,
                  size: 14,
                  color: _following ? colors.primary : colors.onSurfaceVariant,
                ),
              const SizedBox(width: 5),
              Text(
                _following ? 'Đang theo dõi' : 'Mình cũng thắc mắc',
                style: theme.textTheme.labelSmall?.copyWith(
                  fontSize: 12,
                  color: _following ? colors.primary : colors.onSurface,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

part of 'chat_screen.dart';

extension _CatchUpTools on _ChatScreenState {
  String get unreadLabel =>
      '$unreadCount${unreadLimited ? '+' : ''} tin chưa đọc';

  bool get canMarkRead =>
      repo.online &&
      WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed &&
      _routeIsCurrent;

  void trackReading(ChatPageData? data, ChatReadPoint? stored, bool inView) {
    if (data != null &&
        inView &&
        widget.initialMessageId != null &&
        !initialTargetHandled &&
        !searching &&
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
      locatingUnread = true;
    }
    if (!inView || data == null || data.cached || !canMarkRead) {
      wasAway = true;
      readCandidate = null;
      return;
    }
    if (stored != null && (lastRead == null || lastRead!.isBefore(stored))) {
      lastRead = stored;
    }
    final start = lastRead ?? const ChatReadPoint(0, '');
    final unread = data.messages
        .where(
          (message) =>
              !message.recalled &&
              message.senderId != repo.uid &&
              start.isBefore(ChatReadPoint.message(message)),
        )
        .toList();
    updateUnreadCount(data, start, unread.length);
    if (wasAway) {
      if (!showCatchUp && unread.isNotEmpty) {
        catchUpStart = start;
        showCatchUp = true;
      }
      wasAway = false;
    }
    if (!openedLive &&
        !searching &&
        unread.isNotEmpty &&
        focusedMessage == null) {
      unreadEntry = unread.first;
      locatingUnread = true;
    }
    openedLive = true;
    readCandidate = focusedMessage == null && history == null && !searching
        ? data.messages.lastOrNull
        : null;
    WidgetsBinding.instance.addPostFrameCallback((_) => saveReadPoint());
  }

  void updateUnreadCount(
    ChatPageData page,
    ChatReadPoint start,
    int recentCount,
  ) {
    final rows = page.messages;
    final first = rows.firstOrNull;
    final needsHistory =
        page.mayHaveOlder &&
        first != null &&
        start.isBefore(ChatReadPoint.message(first));
    final key = needsHistory
        ? (start.time, start.id, first.id, rows.last.id, recentCount)
        : null;
    if (key != unreadQuery) {
      unreadQuery = key;
      unreadPage = null;
      if (key != null) {
        repo.catchUp(chat.id, start).then((page) {
          if (!mounted || unreadQuery != key) return;
          refresh(() => unreadPage = page);
        }, onError: (Object _) {});
      }
    }
    unreadCount = unreadPage?.messages.length ?? recentCount;
    unreadLimited = unreadPage?.limited ?? false;
  }

  void saveReadPoint() {
    final candidate = readCandidate;
    if (!mounted ||
        candidate == null ||
        locatingUnread ||
        focusedMessage != null ||
        history != null ||
        searching ||
        !canMarkRead ||
        !scroll.hasClients ||
        !scroll.position.hasContentDimensions ||
        scroll.position.extentBefore >= 96) {
      return;
    }
    final point = ChatReadPoint.message(candidate);
    if ((lastRead?.isBefore(point) == false) ||
        (requestedRead?.isBefore(point) == false)) {
      return;
    }
    requestedRead = point;
    repo
        .markRead(chat.id, point)
        .then(
          (_) {
            if (mounted && lastRead?.isBefore(point) != false) {
              refresh(() => lastRead = point);
            }
          },
          onError: (Object _) {
            if (identical(requestedRead, point)) requestedRead = null;
          },
        );
  }

  Future<void> openCatchUp(Map<String, dynamic> interactions) async {
    final start = catchUpStart;
    final result = start == null ? null : await repo.catchUp(chat.id, start);
    if (!mounted) return;
    final entries = result?.highlights(interactions) ?? const [];
    final accepted = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheet) {
        final theme = Theme.of(sheet);
        final colors = theme.colorScheme;
        return SafeArea(
          child: FractionallySizedBox(
            heightFactor: .78,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: Row(
                          children: [
                            const AppIconBadge(
                              icon: PhosphorIconsRegular.sparkle,
                              size: 38,
                              iconSize: 19,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Tóm tắt đoạn chat',
                                    style: theme.textTheme.titleLarge?.copyWith(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  if (start != null)
                                    Text(
                                      start.time == 0
                                          ? 'Tin bạn chưa đọc'
                                          : 'Tin mới sau ${timeLabel(start.time, full: true)}',
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                            color: colors.onSurfaceVariant,
                                          ),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      if (start == null)
                        const StatePanel(
                          'Sau lần đọc đầu tiên, Study Chat sẽ ghi nhớ bạn đã xem đến đâu.',
                          icon: PhosphorIconsRegular.sparkle,
                        )
                      else ...[
                        if (result!.limited)
                          Container(
                            margin: const EdgeInsets.only(bottom: 12),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: colors.surfaceContainerLow,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: colors.outlineVariant),
                            ),
                            child: Text(
                              'Đang tóm tắt tối đa 120 tin mới nhất trong khoảng này.',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                          ),
                        if (result.messages.isEmpty)
                          const StatePanel(
                            'Chưa có tin mới từ người khác.',
                            icon: PhosphorIconsRegular.chatCircle,
                          )
                        else ...[
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: colors.primaryContainer.withValues(
                                alpha: 0.45,
                              ),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  PhosphorIconsRegular.chatsCircle,
                                  size: 18,
                                  color: colors.primary,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    '${result.messages.length} tin từ ${result.messages.map((m) => m.senderId).toSet().length} người',
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      color: colors.onPrimaryContainer,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),
                          if (entries.isEmpty)
                            const StatePanel(
                              'Các tin mới trong khoảng này đều là sticker.',
                              icon: PhosphorIconsRegular.smiley,
                            )
                          else
                            AppGroupedCard(
                              dividerIndent: 62,
                              children: [
                                for (final (label, m) in entries)
                                  ListTile(
                                    leading: const AppIconBadge(
                                      icon: PhosphorIconsRegular.chatCircle,
                                      size: 34,
                                      iconSize: 17,
                                    ),
                                    title: Text(
                                      label,
                                      style: theme.textTheme.bodyMedium
                                          ?.copyWith(
                                            fontWeight: FontWeight.w600,
                                          ),
                                    ),
                                    subtitle: StreamBuilder(
                                      stream: profiles.putIfAbsent(
                                        m.senderId,
                                        () => repo.value(
                                          profileReadPath(repo.uid, m.senderId),
                                        ),
                                      ),
                                      builder: (_, s) => Text(
                                        '${fields(s.data)['displayName'] ?? 'Bạn học'} · ${timeLabel(m.createdAt, full: true)}\n${m.content}',
                                        maxLines: 4,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                              color: colors.onSurfaceVariant,
                                            ),
                                      ),
                                    ),
                                    trailing: Icon(
                                      PhosphorIconsRegular.caretRight,
                                      size: 16,
                                      color: colors.onSurfaceVariant,
                                    ),
                                    onTap: () => perform(
                                      () => m.anchor != null
                                          ? openAnchorSource(m)
                                          : showOriginal(
                                              m.id,
                                              const [],
                                              title: 'Tin nhắn gốc',
                                            ),
                                    ),
                                  ),
                              ],
                            ),
                        ],
                      ],
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
                  child: FilledButton(
                    onPressed: () => Navigator.pop(sheet, true),
                    child: const Text('Đã xem tóm tắt'),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
    if (accepted == true && mounted) {
      refresh(() {
        showCatchUp = false;
        catchUpStart = lastRead;
      });
    }
  }
}

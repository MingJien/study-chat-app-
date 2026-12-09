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
      builder: (sheet) => SafeArea(
        child: FractionallySizedBox(
          heightFactor: .78,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 2, 20, 20),
            children: [
              Text(
                'Tóm tắt đoạn chat',
                style: Theme.of(sheet).textTheme.headlineSmall,
              ),
              if (start == null)
                const Text(
                  'Sau lần đọc đầu tiên, Study Chat sẽ ghi nhớ bạn đã xem đến đâu.',
                )
              else ...[
                Text(
                  start.time == 0
                      ? 'Tin bạn chưa đọc'
                      : 'Tin mới sau ${timeLabel(start.time, full: true)}',
                ),
                if (result!.limited)
                  const Text(
                    'Đang tóm tắt tối đa 120 tin mới nhất trong khoảng này.',
                  ),
                if (result.messages.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 16),
                    child: Text('Chưa có tin mới từ người khác.'),
                  )
                else ...[
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text(
                      '${result.messages.length} tin từ ${result.messages.map((m) => m.senderId).toSet().length} người',
                    ),
                  ),
                  if (entries.isEmpty)
                    const Text('Các tin mới trong khoảng này đều là sticker.'),
                  for (final (label, m) in entries)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(PhosphorIconsRegular.chatCircle),
                      title: Text(label),
                      subtitle: StreamBuilder(
                        stream: profiles.putIfAbsent(
                          m.senderId,
                          () =>
                              repo.value(profileReadPath(repo.uid, m.senderId)),
                        ),
                        builder: (_, s) => Text(
                          '${fields(s.data)['displayName'] ?? 'Bạn học'} · ${timeLabel(m.createdAt, full: true)}\n${m.content}',
                          maxLines: 4,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      trailing: const Icon(PhosphorIconsRegular.caretRight),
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
              ],
              const SizedBox(height: 12),
              FilledButton(
                onPressed: () => Navigator.pop(sheet, true),
                child: const Text('Đã xem tóm tắt'),
              ),
            ],
          ),
        ),
      ),
    );
    if (accepted == true && mounted) {
      refresh(() {
        showCatchUp = false;
        catchUpStart = lastRead;
      });
    }
  }
}

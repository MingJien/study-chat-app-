part of 'chat_screen.dart';

extension _ChatNavigation on _ChatScreenState {
  void openSearch() {
    refresh(() => searching = true);
    searchFocus.requestFocus();
  }

  void closeSearch() {
    searchDelay?.cancel();
    searchRevision++;
    searchInput.clear();
    refresh(() {
      searching = false;
      searchLoading = false;
      searchError = null;
      matches = [];
    });
    returnToLatest();
  }

  Widget searchField() {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Container(
      margin: const EdgeInsets.only(right: 12),
      child: TextField(
        controller: searchInput,
        focusNode: searchFocus,
        autofocus: true,
        maxLength: 100,
        textInputAction: TextInputAction.search,
        style: theme.textTheme.bodyMedium?.copyWith(fontSize: 15),
        decoration: InputDecoration(
          hintText: 'Tìm trong cuộc trò chuyện',
          counterText: '',
          isDense: true,
          filled: true,
          fillColor: colors.surfaceContainer,
          prefixIcon: Icon(
            PhosphorIconsRegular.magnifyingGlass,
            size: 18,
            color: colors.onSurfaceVariant,
          ),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(22),
            borderSide: BorderSide.none,
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(22),
            borderSide: BorderSide.none,
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(22),
            borderSide: BorderSide(
              color: colors.primary.withValues(alpha: 0.55),
            ),
          ),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 9,
          ),
          suffixIcon: IconButton(
            tooltip: 'Thoát tìm kiếm',
            onPressed: closeSearch,
            icon: const Icon(PhosphorIconsRegular.x, size: 18),
          ),
        ),
        onChanged: queueSearch,
      ),
    );
  }

  Widget searchControls() {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Material(
      color: theme.brightness == Brightness.dark
          ? colors.surfaceContainerLow
          : colors.surfaceContainerLowest,
      shape: Border(bottom: BorderSide(color: colors.outlineVariant)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 2, 8, 2),
        child: Row(
          children: [
            Expanded(
              child: Text(
                searchError ??
                    (searchLoading
                        ? 'Đang tìm…'
                        : searchInput.text.trim().isEmpty
                        ? 'Nhập chữ cần tìm'
                        : matches.isEmpty
                        ? 'Không tìm thấy tin nhắn'
                        : '${matchIndex + 1}/${matches.length}${matches.length == 100 ? '+' : ''} kết quả'),
                maxLines: 2,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: searchError != null
                      ? colors.error
                      : colors.onSurfaceVariant,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            IconButton(
              tooltip: 'Tin khớp cũ hơn',
              onPressed: !searchLoading && matchIndex + 1 < matches.length
                  ? () => perform(() => selectMatch(matchIndex + 1))
                  : null,
              icon: const Icon(PhosphorIconsRegular.caretUp, size: 19),
            ),
            IconButton(
              tooltip: 'Tin khớp mới hơn',
              onPressed: !searchLoading && matchIndex > 0
                  ? () => perform(() => selectMatch(matchIndex - 1))
                  : null,
              icon: const Icon(PhosphorIconsRegular.caretDown, size: 19),
            ),
          ],
        ),
      ),
    );
  }

  void queueSearch(String value) {
    searchDelay?.cancel();
    final revision = ++searchRevision;
    focusRevision++;
    final term = value.trim();
    final local = liveMessages.reversed
        .where((m) => !m.recalled && searchRanges(m.content, term).isNotEmpty)
        .toList();
    refresh(() {
      searchError = null;
      searchLoading = term.isNotEmpty && repo.online;
      matches = term.isEmpty ? [] : local;
      matchIndex = 0;
    });
    if (term.isEmpty) {
      returnToLatest();
      return;
    }
    if (local.isNotEmpty) {
      unawaited(focusMessage(local.first));
    } else {
      refresh(() {
        history = null;
        focusedMessage = null;
      });
    }
    if (!repo.online) return;
    searchDelay = Timer(const Duration(milliseconds: 240), () async {
      try {
        final rows = await repo.search(
          chat.id,
          term,
          cancelled: () => !mounted || revision != searchRevision,
        );
        if (!mounted || revision != searchRevision) return;
        refresh(() {
          matches = rows;
          matchIndex = 0;
          searchLoading = false;
        });
        if (rows.isNotEmpty && rows.first.id != focusedMessage) {
          await selectMatch(0);
        }
      } catch (e) {
        if (!mounted || revision != searchRevision) return;
        refresh(() {
          searchLoading = false;
          searchError = readableError(e);
        });
      }
    });
  }

  Future<void> selectMatch(int index) async {
    final entry = matches[index];
    refresh(() => matchIndex = index);
    await focusMessage(entry);
  }

  Widget messageList(
    ({List<ChatMessage> rows, bool hasOlder}) window,
    bool eager,
    Widget Function(int) buildRow,
  ) {
    final rows = window.rows;
    const padding = EdgeInsets.fromLTRB(16, 16, 16, 76);
    // A bounded window is rendered in full when locating a message so the
    // scroll target exists even when its row starts outside the viewport.
    if (eager) {
      return SingleChildScrollView(
        controller: scroll,
        padding: padding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [for (var i = 0; i < rows.length; i++) buildRow(i)],
        ),
      );
    }
    return ListView.builder(
      controller: scroll,
      reverse: true,
      padding: const EdgeInsets.all(16),
      itemCount: rows.length + (window.hasOlder ? 1 : 0),
      findChildIndexCallback: (key) {
        final i = rows.indexWhere((row) => ValueKey(row.id) == key);
        return i == -1 ? null : rows.length - i - 1;
      },
      itemBuilder: (_, i) => i == rows.length
          ? Center(
              child: TextButton.icon(
                onPressed: loadingOlder
                    ? null
                    : () => perform(() => loadOlder(rows.first)),
                icon: const Icon(PhosphorIconsRegular.clockCounterClockwise),
                label: Text(
                  loadingOlder ? 'Đang tải tin cũ…' : 'Xem tin cũ hơn',
                ),
              ),
            )
          : buildRow(rows.length - i - 1),
    );
  }

  void onTimelineScroll() {
    if (activeActionMessage != null) {
      refresh(() => activeActionMessage = null);
    }
    saveReadPoint();
  }

  Future<void> loadOlder(ChatMessage firstVisible) async {
    if (loadingOlder || oldestReached) return;
    refresh(() => loadingOlder = true);
    try {
      var cursor = olderCursor ?? firstVisible;
      for (var i = 0; i < 3; i++) {
        final page = await repo.historyBefore(chat.id, cursor);
        if (!mounted) return;
        final clearedAt = currentPrefs['clearedAt'] as int? ?? 0;
        final reachedEnd =
            !page.mayHaveOlder ||
            (page.messages.firstOrNull?.createdAt ?? 0) <= clearedAt;
        final visible = repo.visible(page.messages, currentPrefs);
        refresh(() {
          olderCursor = page.messages.firstOrNull ?? cursor;
          oldestReached = reachedEnd;
          for (final message in visible) {
            olderMessages[message.id] = message;
          }
        });
        if (visible.isNotEmpty || reachedEnd) break;
        cursor = olderCursor!;
      }
    } finally {
      if (mounted) refresh(() => loadingOlder = false);
    }
  }

  Future<void> jumpToOriginal(String id, List<ChatMessage> messages) async {
    final original = await replyTarget(id, messages);
    if (original == null) {
      throw const ChatFailure('Tin gốc hiện không có trong lịch sử của bạn.');
    }
    if (mounted) await focusMessage(original);
  }

  Future<void> openInitialTarget(
    String id,
    ChatMessage? firstUnread,
    int revision,
  ) async {
    try {
      ChatMessage? target;
      try {
        target = await replyTarget(id, liveMessages);
      } catch (_) {
        // The notification may refer to a message no longer available.
      }
      if (!mounted || revision != focusRevision) return;
      bool stillVisible(ChatMessage? message) =>
          message != null &&
          !message.recalled &&
          repo
              .visible([message], currentPrefs)
              .any((row) => row.id == message.id);
      final visibleTarget = stillVisible(target) ? target : null;
      final fallback = stillVisible(firstUnread) ? firstUnread : null;
      final chosen = visibleTarget ?? fallback;
      if (chosen != null) {
        try {
          await focusMessage(chosen);
        } catch (_) {
          if (visibleTarget != null &&
              stillVisible(fallback) &&
              mounted &&
              focusRevision == revision + 1) {
            try {
              await focusMessage(fallback!);
            } catch (_) {
              // The unread message may also have disappeared meanwhile.
            }
          }
        }
      }
    } finally {
      if (mounted) locatingUnread = false;
    }
  }

  Future<void> focusMessage(ChatMessage target) async {
    final revision = ++focusRevision;
    final latest = liveMessages.any((row) => row.id == target.id);
    final loaded = latest ? null : await repo.historyAround(chat.id, target);
    if (!mounted || revision != focusRevision) return;
    if (loaded != null &&
        !repo.visible(loaded, currentPrefs).any((m) => m.id == target.id)) {
      throw const ChatFailure('Tin này hiện không có trong lịch sử của bạn.');
    }
    refresh(() {
      history = loaded;
      focusedMessage = target.id;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final row = focusRow.currentContext;
      if (mounted && revision == focusRevision && row != null) {
        Scrollable.ensureVisible(row, alignment: .32);
      }
    });
  }

  void returnToLatest() {
    focusRevision++;
    refresh(() {
      history = null;
      focusedMessage = null;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && scroll.hasClients && focusedMessage == null) jump();
    });
  }
}

List<(int, int)> searchRanges(String text, String term) {
  if (term.isEmpty) return const [];
  return [
    for (final match in RegExp(
      RegExp.escape(term),
      caseSensitive: false,
      unicode: true,
    ).allMatches(text))
      (match.start, match.end),
  ];
}

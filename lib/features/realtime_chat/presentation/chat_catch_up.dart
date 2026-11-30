part of 'chat_screen.dart';

extension _CatchUpTools on _ChatScreenState {
  bool get canMarkRead =>
      repo.online &&
      WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed &&
      ModalRoute.of(context)?.isCurrent == true;

  void trackReading(ChatPageData? data, ChatReadPoint? stored, bool inView) {
    if (!inView || data == null || data.cached || !canMarkRead) {
      wasAway = true;
      readCandidate = null;
      return;
    }
    if (stored != null && (lastRead == null || lastRead!.isBefore(stored))) {
      lastRead = stored;
    }
    if (wasAway) {
      if (!showCatchUp) {
        catchUpStart = lastRead;
        final start = catchUpStart;
        showCatchUp =
            start != null &&
            data.messages.any(
              (m) =>
                  !m.recalled &&
                  m.senderId != repo.uid &&
                  start.isBefore(ChatReadPoint.message(m)),
            );
      }
      wasAway = false;
    }
    readCandidate = data.messages.lastOrNull;
    WidgetsBinding.instance.addPostFrameCallback((_) => saveReadPoint());
  }

  void saveReadPoint() {
    final candidate = readCandidate;
    if (!mounted ||
        candidate == null ||
        !canMarkRead ||
        !scroll.hasClients ||
        !scroll.position.hasContentDimensions ||
        scroll.position.extentAfter >= 96) {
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
            if (lastRead?.isBefore(point) != false) lastRead = point;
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
                'Trong lúc bạn vắng',
                style: Theme.of(sheet).textTheme.headlineSmall,
              ),
              if (start == null)
                const Text(
                  'Sau lần đọc đầu tiên, Study Chat sẽ ghi nhớ bạn đã xem đến đâu.',
                )
              else ...[
                Text('Tin mới sau ${timeLabel(start.time, full: true)}'),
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
                      leading: const Icon(Icons.chat_bubble_outline),
                      title: Text(label),
                      subtitle: StreamBuilder(
                        stream: profiles.putIfAbsent(
                          m.senderId,
                          () => repo.value('profiles/${m.senderId}'),
                        ),
                        builder: (_, s) => Text(
                          '${fields(s.data)['displayName'] ?? 'Bạn học'} · ${timeLabel(m.createdAt, full: true)}\n${m.content}',
                          maxLines: 4,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      trailing: const Icon(Icons.chevron_right),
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

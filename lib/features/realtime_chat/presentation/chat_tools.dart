part of 'chat_screen.dart';

class _ImagePreview extends StatefulWidget {
  const _ImagePreview({
    super.key,
    required this.repo,
    required this.cid,
    required this.message,
    required this.onTap,
  });
  final ChatRepository repo;
  final String cid;
  final ChatMessage message;
  final VoidCallback onTap;
  @override
  State<_ImagePreview> createState() => _ImagePreviewState();
}

class _ImagePreviewState extends State<_ImagePreview> {
  late final bytes = widget.repo.rest
      .request(
        widget.repo.uid,
        'GET',
        'attachments/${widget.cid}/${widget.message.id}',
      )
      .then((v) => base64Decode(v as String));
  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: bytes,
    builder: (_, s) {
      if (!s.hasData) return const SizedBox.shrink();
      return InkWell(
        onTap: widget.onTap,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: Image.memory(
            s.requireData,
            semanticLabel: widget.message.content,
            width: 180,
            height: 140,
            fit: BoxFit.contain,
            cacheWidth: 360,
            errorBuilder: (_, e, stack) =>
                const Icon(Icons.broken_image_outlined),
          ),
        ),
      );
    },
  );
}

extension _ChatTools on _ChatScreenState {
  Future<void> perform(Future<void> Function() action) async {
    try {
      await action();
    } catch (e) {
      if (mounted) refresh(() => error = readableError(e));
    }
  }

  Future<String?> choose(String title, List<(String, String)> options) =>
      showModalBottomSheet<String>(
        context: context,
        showDragHandle: true,
        builder: (sheet) => SafeArea(
          child: ListView(
            shrinkWrap: true,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 8,
                ),
                child: Text(title, style: Theme.of(sheet).textTheme.titleLarge),
              ),
              for (final (key, label) in options)
                ListTile(
                  title: Text(label),
                  onTap: () => Navigator.pop(sheet, key),
                ),
            ],
          ),
        ),
      );

  Future<void> composeTool(String action) async {
    if (action == 'poll' || action == 'reminder') {
      final created = action == 'poll'
          ? await GroupBoard.createPoll(context, repo, chat)
          : await GroupBoard.createReminder(context, repo, chat);
      if (mounted && created == true) {
        await openGroupBoard(action == 'poll' ? 'polls' : 'reminders');
      }
      return;
    }
    if (action == 'question') {
      refresh(() {
        question = true;
        replying = null;
        draftAnchor = null;
      });
      return;
    }
    if (action == 'stickers') {
      final choice = await stickerShelf();
      if (choice == null) return;
      final id = choice.startsWith('custom:') ? choice.substring(7) : null;
      final stored = id == null
          ? null
          : await repo.rest.request(
              repo.uid,
              'GET',
              'stickers/${repo.uid}/$id',
            );
      if (id != null && stored == null) {
        throw const ChatFailure('Sticker đã được xóa khỏi bộ của bạn.');
      }
      if (choice == '+art' || stored is Map) {
        String encoded, label;
        if (choice == '+art') {
          final file = await FilePicker.pickFile(
            type: FileType.custom,
            allowedExtensions: ['png', 'jpg', 'jpeg', 'webp', 'gif'],
          );
          if (file == null) return;
          final size = await file.length();
          if (size == null || size == 0 || size > 131072) {
            throw const ChatFailure('Sticker ảnh tối đa 128 KiB.');
          }
          encoded = base64Encode(await file.readAsBytes());
          label = file.name;
          if (label.length > 80) {
            throw const ChatFailure('Tên ảnh tối đa 80 ký tự.');
          }
          final id = repo.db.ref().push().key!;
          await repo.rest.request(repo.uid, 'PATCH', '', {
            'stickers/${repo.uid}/$id': {'label': label},
            'stickerArt/${repo.uid}/$id': encoded,
          });
          if (mounted) messageFeedback('Đã thêm sticker vào bộ của bạn');
          return;
        } else {
          label = fields(stored)['label'] as String;
          encoded = await repo.rest.request(
            repo.uid,
            'GET',
            'stickerArt/${repo.uid}/$id',
          ) as String;
        }
        await repo.sendMessage(
          chat.id,
          label,
          kind: 'image',
          attachment: encoded,
          replyTo: replying?.id,
        );
        if (mounted) {
          refresh(() {
            replying = null;
            question = false;
            draftAnchor = null;
          });
        }
        return;
      }
      final sticker = stored is String ? stored : choice;
      if (choice == '+') {
        if (!mounted) return;
        final label = await askText(context, 'Nội dung sticker riêng', 40);
        if (label == null || label.isEmpty) return;
        await repo.write(
          'stickers/${repo.uid}/${repo.db.ref().push().key}',
          label,
        );
        if (mounted) messageFeedback('Đã thêm sticker vào bộ của bạn');
        return;
      }
      await repo.sendMessage(
        chat.id,
        sticker,
        kind: 'sticker',
        replyTo: replying?.id,
      );
    } else {
      final file = await FilePicker.pickFile();
      if (file == null) return;
      final length = await file.length();
      if (length == null || length < 1 || length > 1048576) {
        throw const ChatFailure('Chọn tệp từ 1 byte đến 1 MiB.');
      }
      final bytes = await file.readAsBytes();
      if (bytes.length != length) {
        throw const ChatFailure('Tệp đã thay đổi. Hãy chọn lại.');
      }
      final isImage = {
        'png',
        'jpg',
        'jpeg',
        'webp',
        'gif',
      }.contains(file.extension?.toLowerCase());
      await repo.sendMessage(
        chat.id,
        file.name,
        kind: isImage ? 'image' : 'file',
        attachment: base64Encode(bytes),
        replyTo: replying?.id,
      );
    }
    if (mounted) {
      refresh(() {
        replying = null;
        question = false;
        draftAnchor = null;
      });
    }
  }

  Future<void> openAttachment(ChatMessage m) async {
    final encoded = await repo.rest.request(
      repo.uid,
      'GET',
      'attachments/${chat.id}/${m.id}',
    );
    if (encoded is! String) throw const ChatFailure('Tệp đã được thu hồi.');
    final bytes = base64Decode(encoded);
    if (!mounted) return;
    if (m.kind == 'image') {
      final save = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(m.content),
          content: Image.memory(
            bytes,
            cacheWidth: 800,
            errorBuilder: (_, e, s) =>
                const Text('Trình duyệt chưa đọc được ảnh này.'),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c),
              child: const Text('Đóng'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Tải ảnh'),
            ),
          ],
        ),
      );
      if (save != true) return;
    }
    final name = m.content.replaceAll(RegExp(r'[/\\:*?"<>|]'), '_');
    final hasExtension = name.lastIndexOf('.') > 0 && !name.endsWith('.');
    await FilePicker.saveFile(
      fileName: hasExtension ? name : '$name.bin',
      bytes: bytes,
    );
  }

  Future<ChatMessage?> replyTarget(String id, List<ChatMessage> rows) async {
    final recent = rows.where((r) => r.id == id).firstOrNull;
    if (recent != null || !repo.online) return recent;
    final raw = await repo.rest.request(
      repo.uid,
      'GET',
      'messages/${chat.id}/$id',
    );
    final message = ChatMessage.decode(id, raw);
    if (message == null) return null;
    final prefs = fields(
      await repo.rest.request(
        repo.uid,
        'GET',
        'chatPrefs/${repo.uid}/${chat.id}',
      ),
    );
    return repo.visible([message], prefs).firstOrNull;
  }

  Future<void> showOriginal(
    String id,
    List<ChatMessage> rows, {
    String title = 'Tin nhắn được trả lời',
  }) async {
    final original = await replyTarget(id, rows);
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(title),
        content: SelectableText(
          original?.content ?? 'Tin gốc không có trong lịch sử hiện tại.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Đóng'),
          ),
        ],
      ),
    );
  }

  Future<void> chatTool(
    String key,
    Map<String, dynamic> meta,
    Map<String, dynamic> prefs,
  ) async {
    switch (key) {
      case 'members':
        await Navigator.push(
          context,
          MaterialPageRoute<void>(builder: (_) => GroupMembersPage(repo, chat)),
        );
        return;
      case 'reminders':
        await openGroupBoard('reminders');
        return;
      case 'clear':
        if (await clearChatHistory(context, repo, chat.id) && mounted) {
          refresh(() {
            olderMessages.clear();
            olderCursor = null;
            oldestReached = false;
            selectedMessages.clear();
            replying = null;
            draftAnchor = null;
            question = false;
          });
          returnToLatest();
          messageFeedback('Đã xóa lịch sử ở phía bạn');
        }
        return;
      case 'unfriend':
        if (chat.peerUid case final peer?) {
          if (await unfriend(context, repo, peer) && mounted) {
            messageFeedback('Đã hủy kết bạn');
          }
        }
        return;
      case 'leave':
        final role = fields(
          await repo.rest.request(
            repo.uid,
            'GET',
            'roomMembers/${chat.id}/${repo.uid}',
          ),
        )['role'];
        if (!mounted) return;
        if (role == 'owner') {
          throw const ChatFailure(
            'Hãy chuyển quyền trưởng nhóm trong mục Thành viên nhóm trước khi rời.',
          );
        }
        if (await confirmChatAction(
          context,
          'Rời nhóm?',
          'Bạn có thể tham gia lại qua danh sách phòng hoặc liên kết nhóm.',
          'Rời nhóm',
        )) {
          await repo.leaveRoom(chat.id);
          if (mounted) Navigator.pop(context);
        }
        return;
    }
    if (!mounted) return;
    if (key == 'catchup') {
      await openCatchUp(meta);
      return;
    }
    if (key == 'following') {
      FollowedQuestionsPage.open(context, repo, cid: chat.id);
      return;
    }
    if (key == 'profile') {
      await Navigator.pushNamed(context, '/profile', arguments: chat.peerUid);
      return;
    }
    if (key == 'nick' || key == 'self') {
      final name = await askText(
        context,
        'Biệt danh riêng · để trống để đặt lại',
        50,
        initial:
            prefs[key == 'self' ? 'selfName' : 'nickname'] as String? ?? '',
      );
      if (name != null) {
        await repo.preference(
          chat.id,
          key == 'self' ? 'selfName' : 'nickname',
          name.isEmpty ? null : name,
        );
      }
      return;
    }
    final cached = await repo.getCachedMessages(chat.id);
    final marked = fields(prefs['marked']);
    final saved = key == 'pins' || key == 'marked';
    bool isSaved(String id) => key == 'marked'
        ? marked[id] == true
        : fields(meta[id])['pinned'] == true;
    final List<ChatMessage> found;
    if (saved && repo.online) {
      found = [];
      for (final id in (key == 'marked' ? marked.keys : meta.keys).where(
        isSaved,
      )) {
        final msg = ChatMessage.decode(
          id,
          await repo.rest.request(repo.uid, 'GET', 'messages/${chat.id}/$id'),
        );
        if (msg != null && !msg.recalled) {
          found.addAll(repo.visible([msg], prefs));
        }
      }
      found.sort((a, b) => ChatMessage.compare(b, a));
    } else {
      found = saved
          ? cached.reversed.where((m) => !m.recalled && isSaved(m.id)).toList()
          : await repo.studyQuestions(chat.id, prefs);
    }
    if (!mounted) return;
    final answers = <String, String>{};
    if (key == 'study' || key == 'review') {
      for (final m in found.where((r) => r.kind == 'question')) {
        final id = fields(meta[m.id])['answer'];
        if (id is! String) continue;
        var a = cached.where((r) => r.id == id).firstOrNull;
        if (repo.online) {
          a = ChatMessage.decode(
            id,
            await repo.rest.request(repo.uid, 'GET', 'messages/${chat.id}/$id'),
          );
        }
        if (a != null &&
            !a.recalled &&
            a.replyTo == m.id &&
            repo.visible([a], prefs).isNotEmpty) {
          answers[m.id] = a.content;
        }
      }
    }
    if (!mounted) return;
    if (key == 'review') {
      final cards = found.where((m) => answers.containsKey(m.id)).toList();
      if (cards.isEmpty) {
        await showDialog<void>(
          context: context,
          builder: (c) => AlertDialog(
            title: const Text('Thẻ tự ôn'),
            content: const Text(
              'Tạo câu hỏi, trả lời câu đó rồi chọn Chốt làm đáp án trên tin trả lời để có thẻ ôn.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(c),
                child: const Text('Đóng'),
              ),
            ],
          ),
        );
        return;
      }
      var index = 0, known = 0, revealed = false;
      await showDialog<void>(
        context: context,
        builder: (d) => StatefulBuilder(
          builder: (c, change) => AlertDialog(
            title: Text(
              index == cards.length
                  ? 'Hoàn thành lượt ôn'
                  : 'Thẻ tự ôn · ${index + 1}/${cards.length}',
            ),
            content: SingleChildScrollView(
              child: Text(
                index == cards.length
                    ? 'Bạn nhớ $known/${cards.length} đáp án.'
                    : revealed
                    ? answers[cards[index].id]!
                    : cards[index].content,
              ),
            ),
            actions: index == cards.length
                ? [
                    FilledButton(
                      onPressed: () => Navigator.pop(c),
                      child: const Text('Hoàn tất'),
                    ),
                  ]
                : revealed
                ? [
                    for (final (label, score) in [
                      ('Cần ôn lại', 0),
                      ('Đã nhớ', 1),
                    ])
                      TextButton(
                        onPressed: () => change(() {
                          index++;
                          known += score;
                          revealed = false;
                        }),
                        child: Text(label),
                      ),
                  ]
                : [
                    FilledButton(
                      onPressed: () => change(() => revealed = true),
                      child: const Text('Lật xem đáp án'),
                    ),
                  ],
          ),
        ),
      );
      return;
    }
    final shown = found.where((m) => key != 'study' || m.kind == 'question');
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.all(16),
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(switch (key) {
                    'study' => 'Sổ đáp án',
                    'marked' => 'Tin nhắn đã đánh dấu',
                    _ => 'Tin đã ghim',
                  }, style: Theme.of(c).textTheme.titleLarge),
                ),
                IconButton(
                  tooltip: 'Đóng danh sách',
                  onPressed: () => Navigator.pop(c),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            if (shown.isEmpty)
              ListTile(
                title: Text(switch (key) {
                  'study' =>
                    'Chưa có câu hỏi. Mở nút + để đặt câu hỏi học tập.',
                  'marked' => 'Chưa có tin nhắn được đánh dấu.',
                  _ => 'Chưa có tin đã ghim.',
                }),
              ),
            for (final m in shown)
              ListTile(
                title: Text(m.content),
                subtitle: Text(
                  key == 'study'
                      ? (answers[m.id] ?? 'Chưa có đáp án hiển thị')
                      : timeLabel(m.createdAt, full: true),
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () {
                  Navigator.pop(c);
                  perform(() => focusMessage(m));
                },
              ),
          ],
        ),
      ),
    );
  }

  Future<void> openGroupBoard([String tab = 'all']) => Navigator.push<void>(
    context,
    MaterialPageRoute<void>(
      builder: (_) => GroupBoard(
        repo,
        chat,
        initial: tab,
        openMessage: (message) => perform(() => focusMessage(message)),
      ),
    ),
  );

  Future<String?> stickerShelf() => showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (sheet) => SafeArea(
      child: StreamBuilder(
        stream: repo.value('stickers/${repo.uid}'),
        builder: (context, snapshot) {
          final entries = fields(snapshot.data).entries;
          Future<void> remove(String id) async {
            if (!await confirmChatAction(
              context,
              'Xóa sticker?',
              'Sticker sẽ được gỡ khỏi bộ của bạn. Các sticker đã gửi vẫn xem được trong chat.',
              'Xóa sticker',
            )) {
              return;
            }
            try {
              await repo.deleteSticker(id);
            } catch (e) {
              if (context.mounted) {
                ScaffoldMessenger.of(context)
                    .showSnackBar(SnackBar(content: Text(readableError(e))));
              }
            }
          }

          return ListView(
            shrinkWrap: true,
            children: [
              const ListTile(title: Text('Bộ sticker')),
              if (snapshot.hasError)
                ListTile(title: Text(readableError(snapshot.error))),
              for (final text in [
                '📚 Đang ôn bài',
                '💡 Hiểu rồi!',
                '☕ Nghỉ 5 phút',
                '🎯 Chốt đáp án',
              ])
                ListTile(
                  title: Text(text),
                  onTap: () => Navigator.pop(sheet, text),
                ),
              for (final e in entries)
                ListTile(
                  title: Text(
                    e.value is String
                        ? e.value as String
                        : fields(e.value)['label'] as String? ?? 'Sticker ảnh',
                  ),
                  leading: const Icon(Icons.emoji_emotions_outlined),
                  onTap: () => Navigator.pop(sheet, 'custom:${e.key}'),
                  onLongPress: () => remove(e.key),
                  trailing: IconButton(
                    tooltip: 'Xóa sticker',
                    onPressed: () => remove(e.key),
                    icon: const Icon(Icons.more_horiz),
                  ),
                ),
              const Divider(),
              ListTile(
                leading: const Icon(Icons.add),
                title: const Text('Tạo sticker chữ và emoji'),
                onTap: () => Navigator.pop(sheet, '+'),
              ),
              ListTile(
                leading: const Icon(Icons.add_photo_alternate_outlined),
                title: const Text('Tạo sticker từ ảnh'),
                onTap: () => Navigator.pop(sheet, '+art'),
              ),
            ],
          );
        },
      ),
    ),
  );
}

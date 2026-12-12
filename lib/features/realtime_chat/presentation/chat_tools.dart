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
      final colors = Theme.of(context).colorScheme;
      if (s.connectionState == ConnectionState.waiting) {
        return Container(
          width: 220,
          height: 160,
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: BorderRadius.circular(12),
          ),
          alignment: Alignment.center,
          child: const SizedBox.square(
            dimension: 24,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        );
      }
      if (s.hasError || !s.hasData) {
        return InkWell(
          onTap: widget.onTap,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            width: 220,
            height: 120,
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(12),
            ),
            padding: const EdgeInsets.all(12),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  PhosphorIconsRegular.imageBroken,
                  color: colors.onSurfaceVariant,
                ),
                const SizedBox(height: 6),
                Text(
                  'Không tải được ảnh',
                  style: Theme.of(context).textTheme.labelSmall
                      ?.copyWith(color: colors.onSurfaceVariant),
                ),
              ],
            ),
          ),
        );
      }
      return InkWell(
        onTap: widget.onTap,
        borderRadius: BorderRadius.circular(13),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(13),
          child: Image.memory(
            s.requireData,
            semanticLabel: widget.message.content,
            width: 220,
            height: 160,
            fit: BoxFit.cover,
            cacheWidth: 440,
            errorBuilder: (_, e, stack) =>
                const Icon(PhosphorIconsRegular.imageBroken),
          ),
        ),
      );
    },
  );
}

extension _ChatWallpaper on _ChatScreenState {
  Future<void> restoreWallpaper() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(wallpaperKey);
      if (raw != null && mounted && !wallpaperBusy) {
        refresh(() => wallpaper = base64Decode(raw));
      }
    } catch (_) {
      // A corrupt local preference falls back to the default background.
    }
  }

  Future<void> chooseWallpaper() async {
    if (wallpaperBusy) return;
    wallpaperBusy = true;
    try {
      final colors = Theme.of(context).colorScheme;
      final theme = Theme.of(context);
      final action = await showModalBottomSheet<String>(
        context: context,
        showDragHandle: true,
        builder: (sheet) => SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 0, 4, 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Ảnh nền cuộc trò chuyện',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Chỉ hiển thị với bạn trên thiết bị này.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                AppGroupedCard(
                  dividerIndent: 62,
                  children: [
                    ListTile(
                      leading: const AppIconBadge(
                        icon: PhosphorIconsRegular.images,
                        size: 36,
                        iconSize: 18,
                      ),
                      title: const Text('Chọn ảnh từ thiết bị'),
                      trailing: Icon(
                        PhosphorIconsRegular.caretRight,
                        size: 16,
                        color: colors.onSurfaceVariant,
                      ),
                      onTap: () => Navigator.pop(sheet, 'pick'),
                    ),
                    if (wallpaper != null)
                      ListTile(
                        leading: AppIconBadge(
                          icon: PhosphorIconsRegular.trash,
                          size: 36,
                          iconSize: 18,
                          backgroundColor: colors.error.withValues(alpha: 0.1),
                          foregroundColor: colors.error,
                        ),
                        title: Text(
                          'Dùng ảnh nền mặc định',
                          style: TextStyle(color: colors.error),
                        ),
                        onTap: () => Navigator.pop(sheet, 'remove'),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
      if (action == null || !mounted) return;
      final prefs = await SharedPreferences.getInstance();
      Uint8List? bytes;
      if (action == 'pick') {
        final photo = await ImagePicker().pickImage(
          source: ImageSource.gallery,
          maxWidth: 960,
          maxHeight: 1600,
          imageQuality: 80,
          requestFullMetadata: false,
        );
        if (photo == null || !mounted) return;
        if (await photo.length() > 1500000) {
          throw const ChatFailure('Ảnh nền quá lớn. Hãy chọn ảnh dưới 1,5 MB.');
        }
        bytes = await photo.readAsBytes();
        final codec = await ui.instantiateImageCodec(
          bytes,
          targetWidth: 960,
          targetHeight: 1600,
          allowUpscaling: false,
        );
        try {
          final frame = await codec.getNextFrame();
          frame.image.dispose();
        } finally {
          codec.dispose();
        }
        if (!mounted || !await previewWallpaper(bytes)) return;
      }
      final saved = bytes == null
          ? await prefs.remove(wallpaperKey)
          : await prefs.setString(wallpaperKey, base64Encode(bytes));
      if (!saved) {
        throw const ChatFailure('Không thể lưu ảnh nền trên thiết bị.');
      }
      if (mounted) refresh(() => wallpaper = bytes);
    } on ChatFailure {
      rethrow;
    } catch (_) {
      throw const ChatFailure('Không thể dùng ảnh này. Hãy chọn ảnh khác.');
    } finally {
      wallpaperBusy = false;
    }
  }

  Future<bool> previewWallpaper(Uint8List bytes) async {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return await showDialog<bool>(
          context: context,
          builder: (dialog) => AlertDialog(
            backgroundColor: colors.surfaceContainerLowest,
            surfaceTintColor: Colors.transparent,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            title: Text(
              'Xem trước ảnh nền',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            scrollable: true,
            content: SizedBox(
              width: 280,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Ảnh được phủ lớp dịu nhẹ để tin nhắn luôn dễ đọc.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: colors.outlineVariant.withValues(alpha: 0.75),
                      ),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: AspectRatio(
                      aspectRatio: 4 / 5,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          ChatWallpaperImage(bytes, scrimOpacity: 0.42),
                          Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: colors.surfaceContainerLowest
                                        .withValues(alpha: 0.85),
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Text(
                                    'Hôm nay',
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: colors.onSurfaceVariant,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 12),
                                Align(
                                  alignment: Alignment.centerLeft,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 9,
                                    ),
                                    decoration: BoxDecoration(
                                      color: colors.surfaceContainerLowest,
                                      borderRadius: const BorderRadius.only(
                                        topLeft: Radius.circular(6),
                                        topRight: Radius.circular(16),
                                        bottomLeft: Radius.circular(16),
                                        bottomRight: Radius.circular(16),
                                      ),
                                    ),
                                    child: Text(
                                      'Tối nay học nhóm nhé?',
                                      style: theme.textTheme.bodyMedium
                                          ?.copyWith(color: colors.onSurface),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Align(
                                  alignment: Alignment.centerRight,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 9,
                                    ),
                                    decoration: BoxDecoration(
                                      color: colors.primary,
                                      borderRadius: const BorderRadius.only(
                                        topLeft: Radius.circular(16),
                                        topRight: Radius.circular(16),
                                        bottomLeft: Radius.circular(16),
                                        bottomRight: Radius.circular(6),
                                      ),
                                    ),
                                    child: Text(
                                      'Được, hẹn gặp bạn!',
                                      style: theme.textTheme.bodyMedium
                                          ?.copyWith(color: colors.onPrimary),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialog, false),
                child: const Text('Hủy'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialog, true),
                child: const Text('Áp dụng'),
              ),
            ],
          ),
        ) ==
        true;
  }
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
    if (action == 'note') {
      final note = await askText(context, 'Viết ghi chú', 1000);
      if (note == null || note.isEmpty || !mounted) return;
      await repo.createRoomNote(chat.id, note);
      return;
    }
    if (action == 'poll' || action == 'reminder') {
      if (action == 'poll') {
        await GroupBoard.createPoll(context, repo, chat);
      } else {
        await GroupBoard.createReminder(context, repo, chat);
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
          backgroundColor: Theme.of(c).colorScheme.surfaceContainerLowest,
          surfaceTintColor: Colors.transparent,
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
      case 'groupPhoto':
        await changeGroupPhoto();
        return;
      case 'members':
        await Navigator.push(
          context,
          MaterialPageRoute<void>(builder: (_) => GroupMembersPage(repo, chat)),
        );
        return;
      case 'reminders':
        await openGroupBoard('reminders');
        return;
      case 'board':
        await openGroupBoard();
        return;
      case 'poll':
      case 'note':
      case 'reminder':
        await composeTool(key);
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
      case 'wallpaper':
        await chooseWallpaper();
        return;
      case 'disband':
        if (disbanding) return;
        refresh(() => disbanding = true);
        try {
          final confirmed = await confirmChatAction(
            context,
            'Giải tán nhóm?',
            'Sau khi giải tán, tất cả thành viên sẽ không thể tiếp tục trò chuyện trong nhóm này. Mã và lời mời cũng hết hiệu lực.',
            'Giải tán nhóm',
            destructive: true,
          );
          if (!confirmed || !mounted) return;
          await repo.disbandRoom(chat.id);
          if (mounted) {
            messageFeedback('Đã giải tán nhóm');
            Navigator.of(context).pop();
          }
        } finally {
          if (mounted) refresh(() => disbanding = false);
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
    final cached = repo.online
        ? const <ChatMessage>[]
        : await repo.getCachedMessages(chat.id);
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
      final interactions = repo.online
          ? fields(
              await repo.rest.request(
                repo.uid,
                'GET',
                'interactions/${chat.id}',
              ),
            )
          : meta;
      for (final m in found.where((r) => r.kind == 'question')) {
        final id = fields(interactions[m.id])['answer'];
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
      final theme = Theme.of(context);
      final colors = theme.colorScheme;
      final cards = found.where((m) => answers.containsKey(m.id)).toList();
      if (cards.isEmpty) {
        await showDialog<void>(
          context: context,
          builder: (c) => AlertDialog(
            backgroundColor: colors.surfaceContainerLowest,
            surfaceTintColor: Colors.transparent,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            title: Row(
              children: [
                const AppIconBadge(
                  icon: Icons.style_outlined,
                  size: 36,
                  iconSize: 18,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Thẻ tự ôn',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            content: Text(
              'Chưa có câu nào được chốt đáp án trong cuộc trò chuyện này. '
              'Trả lời trực tiếp một câu hỏi, sau đó người đặt câu bấm dấu ba chấm trên tin trả lời và chọn “Chốt làm đáp án cho câu hỏi”.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colors.onSurfaceVariant,
                height: 1.45,
              ),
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
            backgroundColor: colors.surfaceContainerLowest,
            surfaceTintColor: Colors.transparent,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            title: Text(
              index == cards.length
                  ? 'Hoàn thành lượt ôn'
                  : 'Thẻ tự ôn · ${index + 1}/${cards.length}',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            content: ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 260, maxWidth: 340),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: LinearProgressIndicator(
                        value: index == cards.length
                            ? 1.0
                            : (index + (revealed ? 0.5 : 0.0)) / cards.length,
                        minHeight: 5,
                        backgroundColor: colors.surfaceContainerHigh,
                      ),
                    ),
                    const SizedBox(height: 14),
                    if (index == cards.length)
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: colors.primaryContainer.withValues(alpha: 0.45),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: colors.primary.withValues(alpha: 0.25),
                          ),
                        ),
                        child: Column(
                          children: [
                            const AppIconBadge(
                              icon: PhosphorIconsRegular.checkCircle,
                              size: 40,
                              iconSize: 22,
                            ),
                            const SizedBox(height: 10),
                            Text(
                              'Bạn nhớ $known/${cards.length} đáp án.',
                              textAlign: TextAlign.center,
                              style: theme.textTheme.bodyLarge?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      )
                    else
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: revealed
                              ? colors.primaryContainer.withValues(alpha: 0.35)
                              : colors.surfaceContainer,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: revealed
                                ? colors.primary.withValues(alpha: 0.3)
                                : colors.outlineVariant.withValues(alpha: 0.7),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: revealed
                                    ? colors.primary
                                    : colors.surfaceContainerHighest,
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                revealed ? 'Đáp án đã chốt' : 'Câu hỏi',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: revealed
                                      ? colors.onPrimary
                                      : colors.onSurfaceVariant,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            const SizedBox(height: 10),
                            Text(
                              revealed
                                  ? answers[cards[index].id]!
                                  : cards[index].content,
                              style: theme.textTheme.bodyLarge?.copyWith(
                                height: 1.45,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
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
                      if (score == 0)
                        TextButton(
                          onPressed: () => change(() {
                            index++;
                            known += score;
                            revealed = false;
                          }),
                          child: Text(label),
                        )
                      else
                        FilledButton(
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
    final shown = found
        .where((m) => key != 'study' || m.kind == 'question')
        .toList();
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (c) {
        final sheetTheme = Theme.of(c);
        final sheetColors = sheetTheme.colorScheme;
        final sheetTitle = switch (key) {
          'study' => 'Sổ đáp án',
          'marked' => 'Tin nhắn đã đánh dấu',
          _ => 'Tin đã ghim',
        };
        final sheetIcon = switch (key) {
          'study' => PhosphorIconsRegular.bookOpen,
          'marked' => PhosphorIconsRegular.star,
          _ => PhosphorIconsRegular.pushPin,
        };
        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(c).height * 0.72,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 12, 10),
                  child: Row(
                    children: [
                      Expanded(
                        child: Row(
                          children: [
                            Flexible(
                              child: Text(
                                sheetTitle,
                                overflow: TextOverflow.ellipsis,
                                style: sheetTheme.textTheme.titleLarge
                                    ?.copyWith(fontWeight: FontWeight.w600),
                              ),
                            ),
                            if (shown.isNotEmpty) ...[
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: sheetColors.surfaceContainerHigh,
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  '${shown.length}',
                                  style: sheetTheme.textTheme.labelSmall
                                      ?.copyWith(
                                        color: sheetColors.onSurfaceVariant,
                                        fontWeight: FontWeight.w600,
                                      ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Đóng danh sách',
                        onPressed: () => Navigator.pop(c),
                        icon: const Icon(PhosphorIconsRegular.x),
                      ),
                    ],
                  ),
                ),
                if (shown.isEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                    child: StatePanel(
                      switch (key) {
                        'study' =>
                          'Chưa có câu hỏi. Mở nút + để đặt câu hỏi học tập.',
                        'marked' => 'Chưa có tin nhắn được đánh dấu.',
                        _ => 'Chưa có tin đã ghim.',
                      },
                      icon: sheetIcon,
                    ),
                  )
                else
                  Flexible(
                    child: ListView(
                      shrinkWrap: true,
                      padding: const EdgeInsets.fromLTRB(16, 2, 16, 20),
                      children: [
                        AppGroupedCard(
                          dividerIndent: 62,
                          children: [
                            for (final m in shown)
                              ListTile(
                                leading: AppIconBadge(
                                  icon: sheetIcon,
                                  size: 34,
                                  iconSize: 17,
                                  backgroundColor:
                                      key == 'study' &&
                                          answers.containsKey(m.id)
                                      ? sheetColors.primaryContainer
                                      : sheetColors.surfaceContainerHigh,
                                  foregroundColor:
                                      key == 'study' &&
                                          answers.containsKey(m.id)
                                      ? sheetColors.primary
                                      : sheetColors.onSurfaceVariant,
                                ),
                                title: Text(
                                  m.content,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: sheetTheme.textTheme.bodyMedium
                                      ?.copyWith(fontWeight: FontWeight.w600),
                                ),
                                subtitle: Padding(
                                  padding: const EdgeInsets.only(top: 2),
                                  child: Text(
                                    key == 'study'
                                        ? (answers[m.id] ??
                                              'Chưa có đáp án hiển thị')
                                        : timeLabel(m.createdAt, full: true),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: sheetTheme.textTheme.bodySmall
                                        ?.copyWith(
                                          color:
                                              key == 'study' &&
                                                  answers.containsKey(m.id)
                                              ? sheetColors.primary
                                              : sheetColors.onSurfaceVariant,
                                        ),
                                  ),
                                ),
                                trailing: Icon(
                                  PhosphorIconsRegular.caretRight,
                                  size: 16,
                                  color: sheetColors.onSurfaceVariant,
                                ),
                                onTap: () {
                                  Navigator.pop(c);
                                  perform(() => focusMessage(m));
                                },
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> changeGroupPhoto() async {
    final String? encoded;
    try {
      encoded = await pickStudentAvatar();
    } on AuthContactsException catch (e) {
      throw ChatFailure(e.message);
    }
    if (encoded == null) return;
    try {
      await repo.write('roomPhotos/${chat.id}', encoded);
    } on FirebaseException catch (e) {
      if (e.code == 'permission-denied') {
        throw const ChatFailure(
          'Chưa cấp quyền lưu ảnh nhóm (roomPhotos) trên Firebase Database Rules.',
        );
      }
      rethrow;
    }
    if (mounted) messageFeedback('Đã cập nhật ảnh đại diện nhóm');
  }

  Future<void> openConversationInfo(
    Map<String, dynamic> meta,
    Map<String, dynamic> prefs,
  ) async {
    final info = chat.type == ChatType.group
        ? members
        : repo.value('contacts/${repo.uid}/${chat.peerUid}');
    final action = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (context) => conversationInfo(context, prefs, info),
      ),
    );
    if (action != null && mounted) {
      await perform(() => chatTool(action, meta, prefs));
    }
  }

  Widget conversationInfo(
    BuildContext context,
    Map<String, dynamic> prefs,
    Stream<Object?> info,
  ) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final group = chat.type == ChatType.group;
    return Scaffold(
      backgroundColor: colors.surface,
      appBar: AppBar(title: const Text('Thông tin hội thoại')),
      body: SafeArea(
        top: false,
        child: StreamBuilder(
          stream: info,
          builder: (context, snapshot) {
            final groupMembers = group
                ? fields(snapshot.data)
                : const <String, dynamic>{};
            final role = fields(groupMembers[repo.uid])['role'];
            final canManage = role == 'owner' || role == 'deputy';
            final canCreate = repo.online && (!group || role != null);

            Widget tile(
              String key,
              IconData icon,
              String title, {
              bool highlight = false,
              bool danger = false,
            }) {
              final iconFg = danger
                  ? colors.error
                  : highlight
                  ? colors.primary
                  : colors.onSurfaceVariant;
              final iconBg = danger
                  ? colors.error.withValues(alpha: 0.1)
                  : highlight
                  ? colors.primaryContainer
                  : colors.surfaceContainerHigh;
              return ListTile(
                leading: AppIconBadge(
                  icon: icon,
                  size: 34,
                  iconSize: 17,
                  radius: 10,
                  backgroundColor: iconBg,
                  foregroundColor: iconFg,
                ),
                title: Text(
                  title,
                  style: danger
                      ? TextStyle(
                          color: colors.error,
                          fontWeight: FontWeight.w500,
                        )
                      : null,
                ),
                trailing: danger
                    ? null
                    : Icon(
                        PhosphorIconsRegular.caretRight,
                        size: 16,
                        color: colors.onSurfaceVariant,
                      ),
                onTap: () => Navigator.of(context).pop(key),
              );
            }

            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 680),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
                  children: [
                    Material(
                      color: theme.brightness == Brightness.dark
                          ? colors.surfaceContainerLow
                          : colors.surfaceContainerLowest,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                        side: BorderSide(color: colors.outlineVariant),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 20, 16, 18),
                        child: Column(
                          children: [
                            ChatAvatar(
                              chat.title,
                              group: group,
                              avatar: chat.avatar,
                              repo: repo,
                              uid: chat.peerUid,
                              roomId: chat.id,
                              radius: 34,
                            ),
                            const SizedBox(height: 12),
                            StreamBuilder(
                              stream: conversationName,
                              builder: (_, name) => Text(
                                prefs['nickname'] as String? ??
                                    name.data as String? ??
                                    chat.title,
                                maxLines: 2,
                                textAlign: TextAlign.center,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleLarge?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            const SizedBox(height: 4),
                            if (group)
                              Text(
                                groupMembers.isEmpty
                                    ? 'Phòng thảo luận'
                                    : '${groupMembers.length} thành viên',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: colors.onSurfaceVariant,
                                ),
                              )
                            else
                              StreamBuilder(
                                stream: presence,
                                builder: (_, status) {
                                  final online = status.data?.online == true;
                                  final label = status.data == null
                                      ? 'Chat riêng'
                                      : online
                                      ? 'Đang trực tuyến'
                                      : 'Ngoại tuyến';
                                  return Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      if (online) ...[
                                        Container(
                                          width: 8,
                                          height: 8,
                                          decoration: BoxDecoration(
                                            color: colors.primary,
                                            shape: BoxShape.circle,
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                      ],
                                      Text(
                                        label,
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                              color: online
                                                  ? colors.primary
                                                  : colors.onSurfaceVariant,
                                              fontWeight: online
                                                  ? FontWeight.w600
                                                  : FontWeight.w400,
                                            ),
                                      ),
                                    ],
                                  );
                                },
                              ),
                            if (!group) ...[
                              const SizedBox(height: 14),
                              FilledButton.tonalIcon(
                                onPressed: () =>
                                    Navigator.of(context).pop('profile'),
                                icon: const Icon(
                                  PhosphorIconsRegular.user,
                                  size: 17,
                                ),
                                label: const Text('Hồ sơ sinh viên'),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    _ConversationInfoSection('Học tập', [
                      tile(
                        'catchup',
                        PhosphorIconsRegular.sparkle,
                        'Tóm tắt đoạn chat',
                        highlight: true,
                      ),
                      tile(
                        'study',
                        PhosphorIconsRegular.bookOpen,
                        'Sổ đáp án',
                        highlight: true,
                      ),
                      tile(
                        'following',
                        PhosphorIconsRegular.bookmarks,
                        'Câu mình đang theo dõi',
                        highlight: true,
                      ),
                      tile(
                        'review',
                        Icons.style_outlined,
                        'Thẻ tự ôn',
                        highlight: true,
                      ),
                    ]),
                    _ConversationInfoSection('Nội dung hội thoại', [
                      tile(
                        'board',
                        PhosphorIconsRegular.squaresFour,
                        'Bảng tin hội thoại',
                      ),
                      tile(
                        'marked',
                        PhosphorIconsRegular.star,
                        'Tin nhắn đã đánh dấu',
                      ),
                      if (canCreate) ...[
                        tile(
                          'poll',
                          PhosphorIconsRegular.chartBar,
                          'Tạo bình chọn',
                        ),
                        tile('note', PhosphorIconsRegular.note, 'Viết ghi chú'),
                        tile(
                          'reminder',
                          PhosphorIconsRegular.alarm,
                          'Tạo nhắc hẹn',
                        ),
                      ],
                    ]),
                    _ConversationInfoSection('Tùy chỉnh', [
                      if (canManage)
                        tile(
                          'groupPhoto',
                          PhosphorIconsRegular.camera,
                          'Đổi ảnh đại diện nhóm',
                        ),
                      tile(
                        'nick',
                        PhosphorIconsRegular.pencilSimple,
                        group ? 'Biệt danh phòng' : 'Biệt danh đối phương',
                      ),
                      tile(
                        'self',
                        Icons.badge_outlined,
                        'Biệt danh của tôi',
                      ),
                      tile(
                        'wallpaper',
                        PhosphorIconsRegular.image,
                        'Ảnh nền cuộc trò chuyện',
                      ),
                    ]),
                    _ConversationInfoSection(
                      group ? 'Quản lý nhóm' : 'Quản lý và kết nối',
                      [
                        if (group)
                          tile(
                            'members',
                            PhosphorIconsRegular.users,
                            'Thành viên nhóm',
                          ),
                        if (!group && snapshot.data == 'friends')
                          tile(
                            'unfriend',
                            Icons.person_remove_outlined,
                            'Hủy kết bạn',
                            danger: true,
                          ),
                        tile(
                          'clear',
                          PhosphorIconsRegular.trash,
                          'Xóa lịch sử trò chuyện',
                          danger: true,
                        ),
                        if (role == 'owner' && !disbanding)
                          tile(
                            'disband',
                            PhosphorIconsRegular.warning,
                            'Giải tán nhóm',
                            danger: true,
                          )
                        else if (group && role != null && role != 'owner')
                          tile(
                            'leave',
                            PhosphorIconsRegular.signOut,
                            'Rời nhóm',
                            danger: true,
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Future<void> openAttachmentTools() async {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
                child: Text(
                  'Thêm vào tin nhắn',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              AppGroupedCard(
                dividerIndent: 64,
                children: [
                  for (final (key, icon, title, subtitle, bg, fg) in [
                    (
                      'question',
                      PhosphorIconsRegular.question,
                      'Đặt câu hỏi học tập',
                      'Gửi câu hỏi để bạn học theo dõi và chốt đáp án',
                      colors.primaryContainer,
                      colors.primary,
                    ),
                    (
                      'stickers',
                      PhosphorIconsRegular.smiley,
                      'Bộ sticker',
                      'Sticker học tập nhanh hoặc sticker bạn tự tạo',
                      colors.surfaceContainerHigh,
                      colors.onSurfaceVariant,
                    ),
                    (
                      'file',
                      PhosphorIconsRegular.paperclip,
                      'Gửi tệp hoặc ảnh · tối đa 1 MiB',
                      'Ảnh bài làm, tài liệu học tập hoặc tệp đính kèm',
                      colors.surfaceContainerHigh,
                      colors.onSurfaceVariant,
                    ),
                  ])
                    ListTile(
                      leading: AppIconBadge(
                        icon: icon,
                        size: 38,
                        iconSize: 19,
                        backgroundColor: bg,
                        foregroundColor: fg,
                      ),
                      title: Text(
                        title,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: Text(
                        subtitle,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                      trailing: Icon(
                        PhosphorIconsRegular.caretRight,
                        size: 16,
                        color: colors.onSurfaceVariant,
                      ),
                      onTap: () => Navigator.of(sheet).pop(key),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (action != null && mounted) await perform(() => composeTool(action));
  }

  Future<void> openActivity(ChatTimelineActivity activity) =>
      openGroupBoard(activity.tab ?? 'all', activity.boardId);

  Future<void> openGroupBoard([String tab = 'all', String? pollId]) =>
      Navigator.push<void>(
        context,
        MaterialPageRoute<void>(
          builder: (_) => GroupBoard(
            repo,
            chat,
            initial: tab,
            initialPollId: pollId,
            openMessage: (message) => perform(() => focusMessage(message)),
          ),
        ),
      );

  Future<String?> stickerShelf() => showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheet) {
      final theme = Theme.of(sheet);
      final colors = theme.colorScheme;
      return SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(sheet).height * 0.72,
          ),
          child: StreamBuilder(
            stream: repo.value('stickers/${repo.uid}'),
            builder: (context, snapshot) {
              final entries = fields(snapshot.data).entries.toList();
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
                    ScaffoldMessenger.of(
                      context,
                    ).showSnackBar(SnackBar(content: Text(readableError(e))));
                  }
                }
              }

              return ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 0, 0, 12),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Bộ sticker',
                            style: theme.textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Đóng',
                          onPressed: () => Navigator.pop(sheet),
                          icon: const Icon(PhosphorIconsRegular.x),
                        ),
                      ],
                    ),
                  ),
                  if (snapshot.hasError)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(
                        readableError(snapshot.error),
                        style: TextStyle(color: colors.error),
                      ),
                    ),
                  const AppSectionHeader(
                    title: 'Sticker nhanh',
                    padding: EdgeInsets.fromLTRB(4, 0, 4, 8),
                  ),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final text in const [
                        '📚 Đang ôn bài',
                        '💡 Hiểu rồi!',
                        '☕ Nghỉ 5 phút',
                        '🎯 Chốt đáp án',
                      ])
                        Material(
                          color: theme.brightness == Brightness.dark
                              ? colors.surfaceContainerLow
                              : colors.surfaceContainerLowest,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                            side: BorderSide(color: colors.outlineVariant),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            onTap: () => Navigator.pop(sheet, text),
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(minHeight: 44),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 10,
                                ),
                                child: Text(
                                  text,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  if (entries.isNotEmpty) ...[
                    const SizedBox(height: 18),
                    const AppSectionHeader(
                      title: 'Sticker của bạn',
                      padding: EdgeInsets.fromLTRB(4, 0, 4, 8),
                    ),
                    AppGroupedCard(
                      dividerIndent: 60,
                      children: [
                        for (final e in entries)
                          ListTile(
                            leading: const AppIconBadge(
                              icon: PhosphorIconsRegular.smiley,
                              size: 34,
                              iconSize: 17,
                            ),
                            title: Text(
                              e.value is String
                                  ? e.value as String
                                  : fields(e.value)['label'] as String? ??
                                        'Sticker ảnh',
                            ),
                            onTap: () => Navigator.pop(sheet, 'custom:${e.key}'),
                            onLongPress: () => remove(e.key),
                            trailing: IconButton(
                              tooltip: 'Xóa sticker',
                              onPressed: () => remove(e.key),
                              icon: const Icon(
                                PhosphorIconsRegular.dotsThree,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 18),
                  AppGroupedCard(
                    dividerIndent: 60,
                    children: [
                      ListTile(
                        leading: AppIconBadge(
                          icon: PhosphorIconsRegular.plus,
                          size: 34,
                          iconSize: 17,
                          backgroundColor: colors.primaryContainer,
                          foregroundColor: colors.primary,
                        ),
                        title: const Text('Tạo sticker chữ và emoji'),
                        trailing: Icon(
                          PhosphorIconsRegular.caretRight,
                          size: 16,
                          color: colors.onSurfaceVariant,
                        ),
                        onTap: () => Navigator.pop(sheet, '+'),
                      ),
                      ListTile(
                        leading: AppIconBadge(
                          icon: PhosphorIconsRegular.imageSquare,
                          size: 34,
                          iconSize: 17,
                          backgroundColor: colors.surfaceContainerHigh,
                          foregroundColor: colors.onSurfaceVariant,
                        ),
                        title: const Text('Tạo sticker từ ảnh'),
                        trailing: Icon(
                          PhosphorIconsRegular.caretRight,
                          size: 16,
                          color: colors.onSurfaceVariant,
                        ),
                        onTap: () => Navigator.pop(sheet, '+art'),
                      ),
                    ],
                  ),
                ],
              );
            },
          ),
        ),
      );
    },
  );
}

class _ConversationInfoSection extends StatelessWidget {
  const _ConversationInfoSection(this.title, this.children);
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
            child: Text(
              title,
              style: theme.textTheme.labelLarge?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          AppGroupedCard(dividerIndent: 60, children: children),
        ],
      ),
    );
  }
}

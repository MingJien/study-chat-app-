import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' show PointerDeviceKind;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart'
    show
        Clipboard,
        ClipboardData,
        HardwareKeyboard,
        KeyDownEvent,
        LogicalKeyboardKey;
import 'package:shared_preferences/shared_preferences.dart';

import '../../../app/chat_directory.dart' show askText;
import '../../../app/contacts.dart' show unfriend;

import 'package:rxdart/rxdart.dart';

import '../data/chat_repository.dart';
import '../domain/chat.dart';
import 'chat_widgets.dart';
import 'followed_questions.dart';
import 'group_board.dart';
import 'group_members.dart';

part 'chat_tools.dart';
part 'anchored_questions.dart';
part 'chat_catch_up.dart';
part 'chat_navigation.dart';
part 'message_actions.dart';
part 'chat_composer.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen(this.repo, this.chat, {super.key});
  final ChatRepository repo;
  final ChatSummary chat;
  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  static final drafts = _LocalChatDrafts();
  final input = TextEditingController(), scroll = ScrollController();
  late final String draftKey =
      'study-chat-draft/${Uri.encodeComponent(repo.uid)}/${Uri.encodeComponent(chat.id)}';
  String savedInput = '';
  bool draftEdited = false;
  late Stream<ChatPageData> feed;
  late final Stream<Object?>? notice;
  late final Stream<ChatPresence>? presence;
  late final members = repo.value('roomMembers/${chat.id}');
  late final groupPolls = repo.value('roomPolls/${chat.id}');
  late final contact = repo.value('contacts/${repo.uid}/${chat.peerUid}');
  late final StreamSubscription<bool> connection;
  final profiles = <String, Stream<Object?>>{};
  final replySources = <String, Stream<ChatMessage?>>{};
  late final details = repo.value('interactions/${chat.id}');
  late final preferences = repo.value('chatPrefs/${repo.uid}/${chat.id}');
  late final readPoint = repo.watchReadPoint(chat.id);
  late final AppLifecycleListener lifecycle;
  late final Stream<Object?> conversationName;
  final searchInput = TextEditingController();
  final searchFocus = FocusNode();
  Timer? searchDelay;
  int searchRevision = 0, focusRevision = 0, matchIndex = 0;
  bool searching = false, searchLoading = false;
  String? searchError, focusedMessage;
  final focusRow = GlobalKey();
  List<ChatMessage> matches = [], liveMessages = [];
  List<ChatMessage>? history;
  final olderMessages = <String, ChatMessage>{};
  ChatMessage? olderCursor;
  bool loadingOlder = false, oldestReached = false;
  Map<String, dynamic> currentPrefs = {};
  final inputFocus = FocusNode();
  final selectedMessages = <String, ChatMessage>{};
  ChatReadPoint? catchUpStart, lastRead, requestedRead;
  bool wasAway = true, showCatchUp = false;
  bool openedLive = false, locatingUnread = false;
  ChatMessage? unreadEntry;
  int unreadCount = 0;
  bool unreadLimited = false;
  (int, String, String, String, int)? unreadQuery;
  ChatCatchUp? unreadPage;
  ChatMessage? readCandidate;
  ChatMessage? replying;
  QuestionAnchor? draftAnchor;
  bool question = false;
  bool sending = false, showJump = false;
  String? error, lastId, retryId, retryText, scrollToSentId;
  ChatRepository get repo => widget.repo;
  ChatSummary get chat => widget.chat;
  @override
  void initState() {
    super.initState();
    input.addListener(saveDraft);
    unawaited(restoreDraft());
    lifecycle = AppLifecycleListener(
      onStateChange: (_) {
        if (mounted) setState(() {});
      },
    );
    scroll.addListener(onTimelineScroll);
    connection = repo.connection.listen((_) {
      if (mounted) setState(() {});
    }, onError: (Object _) {});
    feed = repo.watchMessages(chat.id, chat.type);
    conversationName = repo.value(
      chat.peerUid == null
          ? 'rooms/${chat.id}/roomName'
          : 'profiles/${chat.peerUid}/displayName',
    );
    notice = chat.type == ChatType.group
        ? repo.value('roomNotices/${chat.id}')
        : null;
    presence = chat.peerUid == null ? null : repo.watchPresence(chat.peerUid!);
  }

  @override
  void dispose() {
    input.dispose();
    searchDelay?.cancel();
    searchInput.dispose();
    searchFocus.dispose();
    inputFocus.dispose();
    lifecycle.dispose();
    unawaited(connection.cancel());
    scroll.dispose();
    super.dispose();
  }

  void refresh(VoidCallback change) => setState(change);
  void jump() {
    if (history != null || focusedMessage != null) {
      returnToLatest();
      return;
    }
    if (scroll.hasClients) scroll.jumpTo(scroll.position.minScrollExtent);
    if (showJump) setState(() => showJump = false);
  }

  void arrived(List<ChatMessage> rows) {
    final next = rows.lastOrNull?.id;
    if (unreadEntry case final target?) {
      unreadEntry = null;
      lastId = next;
      final revision = focusRevision;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        locatingUnread = false;
        if (revision == focusRevision && !searching) {
          perform(() => focusMessage(target));
        }
      });
      return;
    }
    final sent =
        !searching &&
        scrollToSentId != null &&
        rows.any((row) => row.id == scrollToSentId);
    if (next == null || (next == lastId && !sent)) return;
    if (focusedMessage != null || history != null) {
      lastId = next;
      return;
    }
    if (sent) scrollToSentId = null;
    final near =
        sent ||
        lastId == null ||
        !scroll.hasClients ||
        scroll.position.extentBefore < 96;
    lastId = next;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (near) {
        jump();
      } else {
        setState(() => showJump = true);
      }
    });
  }

  Future<void> send() async {
    if (sending || !repo.online || input.text.trim().isEmpty) return;
    final content = input.text;
    try {
      validateContent(content);
      if (retryId == null || retryText != content) {
        retryId = repo.newMessageId(chat.id);
        retryText = content;
      }
      setState(() {
        sending = true;
        error = null;
        scrollToSentId = searching ? null : retryId;
      });
      await repo.sendMessage(
        chat.id,
        content,
        messageId: retryId,
        kind: question ? 'question' : null,
        replyTo: replying?.id,
        anchor: draftAnchor,
      );
      if (!mounted) {
        unawaited(
          drafts
              .write(draftKey, '', matching: content)
              .catchError((Object _) {}),
        );
        return;
      }
      if (input.text == content) input.clear();
      if (!searching && (focusedMessage != null || history != null)) {
        returnToLatest();
      }
      replying = null;
      draftAnchor = null;
      question = false;
      retryId = null;
      retryText = null;
    } catch (e) {
      if (mounted) {
        setState(() {
          scrollToSentId = null;
          error = readableError(e);
        });
      }
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  @override
  Widget build(BuildContext context) => StreamBuilder(
    stream: details,
    builder: (_, d) => StreamBuilder(
      stream: preferences,
      builder: (_, p) => buildChat(context, fields(d.data), fields(p.data)),
    ),
  );
  Widget buildChat(
    BuildContext context,
    Map<String, dynamic> meta,
    Map<String, dynamic> prefs,
  ) {
    final colors = Theme.of(context).colorScheme;
    currentPrefs = prefs;
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        actions: searching
            ? []
            : [
                IconButton(
                  tooltip: 'Tìm tin nhắn',
                  onPressed: openSearch,
                  icon: const Icon(Icons.search),
                ),
                if (chat.type == ChatType.group)
                  IconButton(
                    tooltip: 'Bảng tin nhóm',
                    icon: const Icon(Icons.dashboard_outlined),
                    onPressed: () => openGroupBoard(),
                  ),
                StreamBuilder(
                  stream: chat.peerUid == null ? null : contact,
                  builder: (_, relationship) => PopupMenuButton<String>(
                    tooltip: 'Công cụ hội thoại',
                    onSelected: (v) => perform(() => chatTool(v, meta, prefs)),
                    itemBuilder: (_) => [
                      for (final (key, label) in [
                        ('catchup', 'Tóm tắt đoạn chat'),
                        ('pins', 'Tin nhắn đã ghim'),
                        ('marked', 'Tin nhắn đã đánh dấu'),
                        ('study', 'Sổ đáp án'),
                        ('following', 'Câu mình đang theo dõi'),
                        ('review', 'Thẻ tự ôn'),
                        ('nick', 'Biệt danh đối phương / phòng'),
                        ('self', 'Biệt danh của tôi'),
                        if (chat.peerUid != null) ('profile', 'Xem hồ sơ'),
                        if (relationship.data == 'friends')
                          ('unfriend', 'Hủy kết bạn'),
                        if (chat.type == ChatType.group)
                          ('members', 'Thành viên nhóm'),
                        ('reminders', 'Lịch nhắc hẹn'),
                        ('clear', 'Xóa lịch sử trò chuyện'),
                        if (chat.type == ChatType.group) ('leave', 'Rời nhóm'),
                      ])
                        PopupMenuItem(value: key, child: Text(label)),
                    ],
                  ),
                ),
              ],
        title: searching
            ? searchField()
            : Row(
                children: [
                  ChatAvatar(
                    chat.title,
                    group: chat.type == ChatType.group,
                    avatar: chat.avatar,
                    repo: repo,
                    uid: chat.peerUid,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        StreamBuilder(
                          stream: conversationName,
                          builder: (_, s) => Row(
                            children: [
                              if (prefs['pinned'] == true)
                                const Padding(
                                  padding: EdgeInsets.only(right: 4),
                                  child: Icon(
                                    Icons.push_pin,
                                    size: 14,
                                    semanticLabel: 'Đã ghim hội thoại',
                                  ),
                                ),
                              Flexible(
                                child: Text(
                                  prefs['nickname'] as String? ??
                                      s.data as String? ??
                                      chat.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.titleMedium
                                      ?.copyWith(fontWeight: FontWeight.bold),
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (presence != null)
                          StreamBuilder(
                            stream: presence,
                            builder: (_, s) {
                              final p = s.data;
                              return Text(
                                p == null
                                    ? 'Chat riêng'
                                    : p.online
                                    ? 'Đang trực tuyến'
                                    : p.lastSeen == null
                                    ? 'Ngoại tuyến'
                                    : 'Hoạt động ${timeLabel(p.lastSeen!, full: true)}',
                                style: Theme.of(context).textTheme.labelSmall,
                              );
                            },
                          )
                        else
                          StreamBuilder(
                            stream: members,
                            builder: (_, snapshot) {
                              final count = fields(snapshot.data).length;
                              return Text(
                                count == 0
                                    ? 'Phòng thảo luận'
                                    : '$count thành viên',
                                style: Theme.of(context).textTheme.labelSmall,
                              );
                            },
                          ),
                      ],
                    ),
                  ),
                ],
              ),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 850),
            child: StreamBuilder(
              stream: readPoint,
              builder: (context, checkpoint) => StreamBuilder(
                stream: feed,
                builder: (context, s) {
                  final data = s.data;
                  final cached = data != null && (data.cached || !repo.online);
                  final recent = data?.messages ?? const <ChatMessage>[];
                  if (!cached && olderCursor != null && recent.isNotEmpty) {
                    for (final message in liveMessages) {
                      if (ChatMessage.compare(message, recent.first) < 0) {
                        olderMessages[message.id] = message;
                      }
                    }
                  }
                  liveMessages = recent;
                  final continuous = cached || olderMessages.isEmpty
                      ? recent
                      : (repo.visible([
                          ...olderMessages.values,
                          ...recent.where(
                            (message) => !olderMessages.containsKey(message.id),
                          ),
                        ], prefs)..sort(ChatMessage.compare));
                  final timeline = history == null
                      ? continuous
                      : repo.visible(history!, prefs);
                  trackReading(
                    data,
                    checkpoint.data,
                    ModalRoute.isCurrentOf(context) == true &&
                        !s.hasError &&
                        checkpoint.connectionState != ConnectionState.waiting,
                  );
                  final enabled =
                      !s.hasError &&
                      data != null &&
                      !cached &&
                      repo.online &&
                      !sending;
                  return Column(
                    children: [
                      if (searching) searchControls(),
                      if (!searching &&
                          showCatchUp &&
                          repo.online &&
                          !cached &&
                          !s.hasError)
                        ListTile(
                          dense: true,
                          leading: const Icon(Icons.summarize_outlined),
                          title: const Text('Tóm tắt đoạn chat'),
                          subtitle: Text(
                            unreadCount > 0
                                ? '$unreadLabel · Xem nhanh nội dung chính'
                                : 'Xem nhanh những tin mới trong cuộc trò chuyện',
                          ),
                          onTap: () => perform(() => openCatchUp(meta)),
                        ),
                      if (cached)
                        const ListTile(
                          dense: true,
                          leading: Icon(Icons.cloud_off),
                          title: Text('Ngoại tuyến · Đang xem tin đã lưu'),
                        ),
                      if (notice != null && !cached && !s.hasError)
                        StreamBuilder(
                          stream: notice,
                          builder: (_, snap) {
                            final text = fields(snap.data)['content'];
                            return text is String
                                ? ListTile(
                                    leading: const Icon(
                                      Icons.push_pin_outlined,
                                    ),
                                    tileColor: colors.tertiaryContainer,
                                    title: Text(
                                      text,
                                      maxLines: 3,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  )
                                : const SizedBox.shrink();
                          },
                        ),
                      if (chat.type == ChatType.group &&
                          !searching &&
                          !cached &&
                          !s.hasError)
                        StreamBuilder(
                          stream: groupPolls,
                          builder: (_, snapshot) {
                            final pinned =
                                fields(snapshot.data).values
                                    .map(fields)
                                    .where((poll) => poll['pinned'] == true)
                                    .toList()
                                  ..sort(
                                    (a, b) => (b['createdAt'] as int).compareTo(
                                      a['createdAt'] as int,
                                    ),
                                  );
                            if (pinned.isEmpty) return const SizedBox.shrink();
                            return ListTile(
                              dense: true,
                              leading: const Icon(Icons.poll_outlined),
                              title: Text(
                                pinned.first['text'] as String,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              subtitle: const Text('Bình chọn đã ghim'),
                              onTap: () => openGroupBoard('polls'),
                            );
                          },
                        ),
                      Expanded(
                        child: s.hasError
                            ? StatePanel(
                                readableError(s.error),
                                icon: Icons.lock_outline,
                                action: TextButton(
                                  onPressed: () => setState(
                                    () => feed = repo.watchMessages(
                                      chat.id,
                                      chat.type,
                                    ),
                                  ),
                                  child: const Text('Thử lại'),
                                ),
                              )
                            : data == null
                            ? const Center(child: CircularProgressIndicator())
                            : data.messages.isEmpty
                            ? StatePanel(
                                cached
                                    ? 'Chưa có tin đã lưu trên thiết bị này.'
                                    : 'Chưa có tin nhắn. Hãy bắt đầu cuộc thảo luận.',
                              )
                            : Builder(
                                builder: (_) {
                                  arrived(liveMessages);
                                  final focused = focusedMessage != null;
                                  final window = (
                                    rows: timeline,
                                    hasOlder:
                                        !cached &&
                                        !oldestReached &&
                                        (data.mayHaveOlder ||
                                            olderCursor != null),
                                  );
                                  return Stack(
                                    children: [
                                      messageList(window, focused, (i) {
                                        final m = timeline[i];
                                        final own = m.senderId == repo.uid;
                                        final stream = profiles.putIfAbsent(
                                          m.senderId,
                                          () => repo
                                              .value('profiles/${m.senderId}')
                                              .shareReplay(maxSize: 1),
                                        );
                                        // Share a profile subscription through a single header per sender run.
                                        final first =
                                            i == 0 ||
                                            timeline[i - 1].senderId !=
                                                m.senderId;
                                        final info = fields(meta[m.id]);
                                        final marks = questionMarks(
                                          fields(info['anchors']),
                                          prefs,
                                        );
                                        final followers = fields(
                                          info['followers'],
                                        );
                                        final answered = info['answer'] != null;
                                        final following =
                                            followers[repo.uid] == true;
                                        final target = timeline
                                            .where((row) => row.id == m.replyTo)
                                            .firstOrNull;
                                        final olderTarget =
                                            target == null && !cached
                                            ? watchVisibleReplySource(
                                                m.replyTo,
                                                prefs,
                                              )
                                            : null;
                                        final reactions = fields(
                                          info['reactions'],
                                        );
                                        final selecting =
                                            selectedMessages.isNotEmpty;
                                        final bubble = Column(
                                          crossAxisAlignment: own
                                              ? CrossAxisAlignment.end
                                              : CrossAxisAlignment.start,
                                          children: [
                                            if (chat.type == ChatType.group &&
                                                !cached &&
                                                (target != null ||
                                                    olderTarget != null))
                                              Padding(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 12,
                                                    ),
                                                child: StreamBuilder(
                                                  stream: olderTarget,
                                                  initialData: target,
                                                  builder: (_, snapshot) {
                                                    final source =
                                                        target ?? snapshot.data;
                                                    return source == null ||
                                                            source.recalled
                                                        ? const SizedBox.shrink()
                                                        : replyMention(source);
                                                  },
                                                ),
                                              ),
                                            if (m.replyTo != null)
                                              TextButton(
                                                onPressed: () => perform(
                                                  () => m.anchor != null
                                                      ? openAnchorSource(m)
                                                      : jumpToOriginal(
                                                          m.replyTo!,
                                                          timeline,
                                                        ),
                                                ),
                                                child: _MessageQuote(
                                                  replyLabel(m, target, prefs),
                                                ),
                                              ),
                                            if (m.kind == 'question')
                                              _MessageCaption(
                                                answered
                                                    ? Icons.check_circle_outline
                                                    : Icons.help_outline,
                                                answered
                                                    ? 'Đã chốt đáp án'
                                                    : 'Câu hỏi đang mở',
                                              ),
                                            if (info['pinned'] == true &&
                                                !m.recalled)
                                              const _MessageCaption(
                                                Icons.push_pin_outlined,
                                                'Đã ghim',
                                              ),
                                            if (fields(prefs['marked'])[m.id] ==
                                                    true &&
                                                !m.recalled)
                                              const Icon(
                                                Icons.star_rounded,
                                                size: 18,
                                                semanticLabel:
                                                    'Đã đánh dấu riêng',
                                              ),
                                            if (!cached &&
                                                m.kind == 'image' &&
                                                !m.recalled)
                                              _ImagePreview(
                                                key: ValueKey(m.id),
                                                repo: repo,
                                                cid: chat.id,
                                                message: m,
                                                onTap: () => perform(
                                                  () => openImageQuestions(m),
                                                ),
                                              ),
                                            MessageBubble(
                                              message: m,
                                              repo: cached ? null : repo,
                                              highlighted:
                                                  m.id == focusedMessage,
                                              searchTerm:
                                                  m.id == focusedMessage &&
                                                      searching
                                                  ? searchInput.text.trim()
                                                  : '',
                                              marks: marks.values,
                                              onAsk:
                                                  enabled &&
                                                      !m.recalled &&
                                                      m.kind != 'image' &&
                                                      m.kind != 'file'
                                                  ? (anchor) =>
                                                        startAnchoredQuestion(
                                                          m,
                                                          anchor,
                                                          focusInput: false,
                                                        )
                                                  : null,
                                              nickname:
                                                  (own
                                                          ? prefs['selfName']
                                                          : (m.senderId ==
                                                                    chat.peerUid
                                                                ? prefs['nickname']
                                                                : null))
                                                      as String?,
                                              own: own,
                                              showAuthor: first,
                                              profile: first && !cached
                                                  ? stream
                                                  : null,
                                              fallback: own
                                                  ? 'Bạn'
                                                  : chat.peerUid == m.senderId
                                                  ? chat.title
                                                  : 'Bạn học',
                                              onProfile: () =>
                                                  Navigator.pushNamed(
                                                    context,
                                                    '/profile',
                                                    arguments: m.senderId,
                                                  ),
                                            ),
                                            if (marks.isNotEmpty &&
                                                !m.recalled &&
                                                !cached)
                                              TextButton.icon(
                                                onPressed: () => perform(
                                                  () => m.kind == 'image'
                                                      ? openImageQuestions(m)
                                                      : openTextQuestions(m),
                                                ),
                                                icon: const Icon(
                                                  Icons.location_on_outlined,
                                                ),
                                                label: Text(
                                                  '${marks.length} câu hỏi tại đây',
                                                ),
                                              ),
                                            if (m.kind == 'question' &&
                                                !m.recalled &&
                                                !cached)
                                              Wrap(
                                                crossAxisAlignment:
                                                    WrapCrossAlignment.center,
                                                children: [
                                                  if (!own)
                                                    TextButton.icon(
                                                      onPressed: enabled
                                                          ? () => perform(
                                                              () => repo
                                                                  .followQuestion(
                                                                    chat.id,
                                                                    m.id,
                                                                    !following,
                                                                  ),
                                                            )
                                                          : null,
                                                      icon: Icon(
                                                        following
                                                            ? Icons
                                                                  .bookmark_added
                                                            : Icons
                                                                  .pan_tool_alt_outlined,
                                                      ),
                                                      label: Text(
                                                        following
                                                            ? 'Đang theo dõi'
                                                            : 'Thắc mắc',
                                                      ),
                                                    ),
                                                  if (followers.isNotEmpty)
                                                    Text(
                                                      '${followers.length} bạn cũng thắc mắc',
                                                    ),
                                                ],
                                              ),
                                            Wrap(
                                              crossAxisAlignment:
                                                  WrapCrossAlignment.center,
                                              children: [
                                                if (!m.recalled)
                                                  for (final emoji
                                                      in reactions.values
                                                          .whereType<String>()
                                                          .toSet())
                                                    _ReactionCount(
                                                      emoji,
                                                      reactions.values
                                                          .where(
                                                            (value) =>
                                                                value == emoji,
                                                          )
                                                          .length,
                                                    ),
                                                if (!cached &&
                                                    !m.recalled &&
                                                    (m.kind == 'file' ||
                                                        m.kind == 'image'))
                                                  TextButton.icon(
                                                    onPressed: () => perform(
                                                      () => openAttachment(m),
                                                    ),
                                                    icon: const Icon(
                                                      Icons.download,
                                                    ),
                                                    label: Text(
                                                      m.kind == 'image'
                                                          ? 'Xem ảnh'
                                                          : 'Tải tệp',
                                                    ),
                                                  ),
                                              ],
                                            ),
                                          ],
                                        );
                                        return Semantics(
                                          key: ValueKey(m.id),
                                          container: true,
                                          explicitChildNodes: true,
                                          label: 'Tin nhắn ${m.content}',
                                          child: _MessageActions(
                                            key: m.id == focusedMessage
                                                ? focusRow
                                                : ValueKey(m.id),
                                            own: own,
                                            enabled: enabled,
                                            recalled: m.recalled,
                                            onReply: () => startReply(m),
                                            onForward: () => perform(
                                              () => forwardSelected([m]),
                                            ),
                                            onReact: (emoji) => perform(
                                              () => repo.write(
                                                'interactions/${chat.id}/${m.id}/reactions/${repo.uid}',
                                                reactions[repo.uid] == emoji
                                                    ? null
                                                    : emoji,
                                              ),
                                            ),
                                            myReaction:
                                                reactions[repo.uid] as String?,
                                            menu: olderTarget == null
                                                ? messageMenu(m, info, target)
                                                : StreamBuilder(
                                                    stream: olderTarget,
                                                    builder: (_, snapshot) =>
                                                        messageMenu(
                                                          m,
                                                          info,
                                                          snapshot.data,
                                                        ),
                                                  ),
                                            selection: selecting
                                                ? Checkbox(
                                                    semanticLabel:
                                                        'Chọn tin nhắn ${m.content}',
                                                    value: selectedMessages
                                                        .containsKey(m.id),
                                                    onChanged: (checked) =>
                                                        setState(() {
                                                          if (checked == true) {
                                                            selectedMessages[m
                                                                    .id] =
                                                                m;
                                                          } else {
                                                            selectedMessages
                                                                .remove(m.id);
                                                          }
                                                        }),
                                                  )
                                                : null,
                                            child: bubble,
                                          ),
                                        );
                                      }),
                                      if (showJump ||
                                          history != null ||
                                          focused ||
                                          (!searching && unreadCount > 0))
                                        Positioned(
                                          bottom: 8,
                                          right: 12,
                                          child: FilledButton.tonalIcon(
                                            onPressed: jump,
                                            icon: const Icon(
                                              Icons.arrow_downward,
                                            ),
                                            label: Text(
                                              !searching && unreadCount > 0
                                                  ? unreadLabel
                                                  : 'Tin mới',
                                            ),
                                          ),
                                        ),
                                    ],
                                  );
                                },
                              ),
                      ),
                      if (selectedMessages.isEmpty &&
                          (replying != null || question))
                        ListTile(
                          dense: true,
                          leading: Icon(
                            replying == null
                                ? Icons.help_outline
                                : Icons.format_quote_rounded,
                          ),
                          title: Text(
                            draftAnchor != null
                                ? anchorPrompt(replying!, draftAnchor!)
                                : replying != null
                                ? replying!.content
                                : 'Đặt câu hỏi cho sổ đáp án',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle:
                              chat.type == ChatType.group && replying != null
                              ? replyMention(replying!)
                              : null,
                          trailing: IconButton(
                            tooltip: 'Bỏ trích dẫn hoặc câu hỏi',
                            icon: const Icon(Icons.close),
                            onPressed: () => setState(() {
                              replying = null;
                              draftAnchor = null;
                              question = false;
                            }),
                          ),
                        ),
                      if (error != null)
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: Text(
                            error!,
                            style: TextStyle(color: colors.error),
                          ),
                        ),
                      if (selectedMessages.isNotEmpty)
                        selectionControls(enabled)
                      else
                        Padding(
                          padding: const EdgeInsets.fromLTRB(12, 6, 12, 8),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              PopupMenuButton<String>(
                                enabled: enabled,
                                tooltip: 'Thêm vào tin nhắn',
                                icon: const Icon(Icons.add_circle_outline),
                                onSelected: (v) =>
                                    perform(() => composeTool(v)),
                                itemBuilder: (_) => [
                                  const PopupMenuItem(
                                    value: 'question',
                                    child: Text('Đặt câu hỏi học tập'),
                                  ),
                                  const PopupMenuItem(
                                    value: 'stickers',
                                    child: Text('Bộ sticker'),
                                  ),
                                  const PopupMenuItem(
                                    value: 'file',
                                    child: Text(
                                      'Gửi tệp hoặc ảnh · tối đa 1 MiB',
                                    ),
                                  ),
                                  if (chat.type == ChatType.group)
                                    const PopupMenuItem(
                                      value: 'poll',
                                      child: Text('Tạo bình chọn'),
                                    ),
                                  const PopupMenuItem(
                                    value: 'reminder',
                                    child: Text('Tạo nhắc hẹn'),
                                  ),
                                ],
                              ),
                              Expanded(
                                child: composerField(
                                  data != null && !s.hasError,
                                  enabled,
                                  cached,
                                ),
                              ),
                              const SizedBox(width: 8),
                              ValueListenableBuilder(
                                valueListenable: input,
                                builder: (_, value, _) => IconButton.filled(
                                  tooltip: 'Gửi tin nhắn',
                                  onPressed:
                                      enabled && value.text.trim().isNotEmpty
                                      ? send
                                      : null,
                                  icon: sending
                                      ? const SizedBox.square(
                                          dimension: 20,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                          ),
                                        )
                                      : const Icon(Icons.send_rounded),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class MessageBubble extends StatelessWidget {
  const MessageBubble({
    super.key,
    required this.message,
    required this.own,
    required this.showAuthor,
    required this.profile,
    required this.fallback,
    required this.onProfile,
    this.nickname,
    this.onAsk,
    this.marks = const [],
    this.highlighted = false,
    this.searchTerm = '',
    this.repo,
  });
  final ChatMessage message;
  final bool own, showAuthor;
  final Stream<Object?>? profile;
  final String fallback;
  final String? nickname;
  final VoidCallback onProfile;
  final ValueChanged<QuestionAnchor>? onAsk;
  final Iterable<QuestionAnchor> marks;
  final bool highlighted;
  final String searchTerm;
  final ChatRepository? repo;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Align(
      alignment: own ? Alignment.centerRight : Alignment.centerLeft,
      child: FractionallySizedBox(
        widthFactor: .86,
        alignment: own ? Alignment.centerRight : Alignment.centerLeft,
        child: Column(
          crossAxisAlignment: own
              ? CrossAxisAlignment.end
              : CrossAxisAlignment.start,
          children: [
            if (showAuthor)
              StreamBuilder(
                stream: profile,
                builder: (_, s) {
                  final p = fields(s.data),
                      name = p['displayName'] as String? ?? fallback;
                  return TextButton.icon(
                    onPressed: onProfile,
                    icon: ChatAvatar(
                      name,
                      avatar: p['avatarId'] as String? ?? '',
                      repo: repo,
                      uid: message.senderId,
                    ),
                    label: Text(nickname ?? (own ? 'Bạn' : name)),
                  );
                },
              ),
            Container(
              margin: const EdgeInsets.only(bottom: 4),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
              decoration: BoxDecoration(
                color: highlighted
                    ? colors.tertiaryContainer
                    : own
                    ? colors.primaryContainer
                    : colors.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(16),
                border: highlighted
                    ? Border.all(color: colors.tertiary, width: 2)
                    : null,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  _QuestionText(
                    message.content,
                    style: message.kind == 'sticker'
                        ? Theme.of(context).textTheme.headlineMedium
                        : null,
                    marks: message.recalled ? const [] : marks,
                    searchTerm: searchTerm,
                    onAsk: onAsk,
                    askOnSelection: true,
                  ),
                  const SizedBox(height: 3),
                  Text(
                    timeLabel(message.createdAt, full: true),
                    style: Theme.of(context).textTheme.labelSmall
                        ?.copyWith(color: colors.onSurfaceVariant),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

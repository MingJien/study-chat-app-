import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart' show TapGestureRecognizer;
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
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
import '../../auth_contacts/domain/models.dart' show AuthContactsException;
import '../../auth_contacts/presentation/avatar_picker.dart'
    show pickStudentAvatar;

import 'package:rxdart/rxdart.dart';

import '../data/chat_repository.dart';
import '../data/device_speech_input.dart';
import '../domain/chat.dart';
import '../domain/speech_input.dart';
import 'chat_activity.dart';
import 'chat_widgets.dart';
import 'chat_links.dart';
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
  const ChatScreen(
    this.repo,
    this.chat, {
    super.key,
    this.speechInput,
    this.initialMessageId,
  });
  final ChatRepository repo;
  final ChatSummary chat;
  final SpeechInputGateway? speechInput;
  final String? initialMessageId;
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
  String? searchError,
      focusedMessage,
      activeActionMessage,
      activeTextSelectionMessage;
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
  bool openedLive = false, locatingUnread = false, initialTargetHandled = false;
  bool _routeIsCurrent = true;
  ChatMessage? unreadEntry;
  int unreadCount = 0;
  bool unreadLimited = false;
  (int, String, String, String, int)? unreadQuery;
  ChatCatchUp? unreadPage;
  ChatMessage? readCandidate;
  ChatMessage? replying;
  QuestionAnchor? draftAnchor;
  bool question = false;
  bool sending = false;
  String? error, lastId, retryId, retryText, scrollToSentId;
  late SpeechInputGateway speech = widget.speechInput ?? DeviceSpeechInput();
  bool speechInitializing = false,
      speechListening = false,
      speechProcessing = false,
      speechStopping = false,
      speechCanceling = false,
      speechHadResult = false,
      speechTruncated = false,
      speechLocaleResolved = false;
  int speechSession = 0, speechCancelEpoch = 0;
  Completer<void>? speechSessionDone;
  Timer? speechFinalTimer;
  String? speechLocaleId;
  String speechPreSessionDraft = '',
      speechUtteranceBase = '',
      lastAppliedSpeechText = '';
  ChatRepository get repo => widget.repo;
  ChatSummary get chat => widget.chat;
  @override
  void initState() {
    super.initState();
    input.addListener(saveDraft);
    unawaited(restoreDraft());
    lifecycle = AppLifecycleListener(
      onStateChange: (state) {
        if (state == AppLifecycleState.hidden ||
            state == AppLifecycleState.paused ||
            state == AppLifecycleState.detached) {
          if (speechInitializing || speechListening || speechProcessing) {
            unawaited(cancelSpeechInput(restoreDraft: false));
          }
        }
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
          : profileReadPath(repo.uid, chat.peerUid!, field: 'displayName'),
    );
    notice = chat.type == ChatType.group
        ? repo.value('roomNotices/${chat.id}')
        : null;
    presence = chat.peerUid == null ? null : repo.watchPresence(chat.peerUid!);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _routeIsCurrent = ModalRoute.isCurrentOf(context) ?? true;
  }

  @override
  void didUpdateWidget(ChatScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.speechInput != widget.speechInput) {
      finishSpeechSession(notify: false);
      speechStopping = false;
      speechCanceling = false;
      speechLocaleResolved = false;
      speechLocaleId = null;
      unawaited(speech.dispose());
      speech = widget.speechInput ?? DeviceSpeechInput();
    }
  }

  @override
  void dispose() {
    finishSpeechSession(notify: false);
    unawaited(speech.dispose());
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
  }

  void arrived(List<ChatMessage> rows, {required bool cached}) {
    final next = rows.lastOrNull?.id;
    final initialId = widget.initialMessageId;
    if (initialId != null && !initialTargetHandled) {
      // Wait until trackReading has a visible page ready to focus.
      if (!locatingUnread) return;
      // A cached page can omit older messages. Keep the target for the live page.
      if (cached && !rows.any((row) => row.id == initialId && !row.recalled)) {
        locatingUnread = false;
        return;
      }
      initialTargetHandled = true;
      final fallback = unreadEntry;
      unreadEntry = null;
      lastId = next;
      final revision = focusRevision;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && revision == focusRevision) {
          unawaited(openInitialTarget(initialId, fallback, revision));
        } else {
          locatingUnread = false;
        }
      });
      return;
    }
    if (unreadEntry case final target?) {
      unreadEntry = null;
      lastId = next;
      final revision = focusRevision;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        locatingUnread = false;
        if (revision == focusRevision && !searching) {
          if (scroll.hasClients &&
              scroll.position.hasContentDimensions &&
              scroll.position.maxScrollExtent <= 1) {
            saveReadPoint();
          } else {
            perform(() => focusMessage(target));
          }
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
      if (near) jump();
    });
  }

  Future<void> send() async {
    if (sending || !repo.online || input.text.trim().isEmpty) return;
    setState(() => sending = true);
    final cancelEpoch = speechCancelEpoch;
    try {
      if (speechListening || speechProcessing) {
        await stopSpeechInput();
        if (!mounted || cancelEpoch != speechCancelEpoch) return;
      }
      final content = input.text;
      if (content.trim().isEmpty) return;
      validateContent(content);
      if (retryId == null || retryText != content) {
        retryId = repo.newMessageId(chat.id);
        retryText = content;
      }
      setState(() {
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
    return PopScope(
      canPop: activeTextSelectionMessage == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && activeTextSelectionMessage != null) {
          setState(() => activeTextSelectionMessage = null);
        }
      },
      child: Scaffold(
        appBar: AppBar(
          titleSpacing: 0,
          toolbarHeight: 64,
          backgroundColor: colors.surfaceContainerLow,
          shape: Border(bottom: BorderSide(color: colors.outlineVariant)),
          actions: searching
              ? []
              : [
                  IconButton(
                    tooltip: 'Tìm tin nhắn',
                    onPressed: openSearch,
                    icon: const Icon(PhosphorIconsRegular.magnifyingGlass),
                  ),
                  IconButton(
                    tooltip: chat.type == ChatType.group
                        ? 'Bảng tin nhóm'
                        : 'Bảng tin hội thoại',
                    icon: const Icon(PhosphorIconsRegular.squaresFour),
                    onPressed: openGroupBoard,
                  ),
                  IconButton(
                    tooltip: 'Công cụ hội thoại',
                    icon: const Icon(PhosphorIconsRegular.dotsThreeVertical),
                    onPressed: () => openChatToolsSheet(meta, prefs),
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
                      roomId: chat.id,
                      radius: 20,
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
                                      PhosphorIconsFill.pushPin,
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
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium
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
                    final cached =
                        data != null && (data.cached || !repo.online);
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
                              (message) =>
                                  !olderMessages.containsKey(message.id),
                            ),
                          ], prefs)..sort(ChatMessage.compare));
                    final timeline = history == null
                        ? continuous
                        : repo.visible(history!, prefs);
                    trackReading(
                      data,
                      checkpoint.data,
                      _routeIsCurrent &&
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
                          Material(
                            color: colors.surfaceContainerLow,
                            shape: Border(
                              bottom: BorderSide(color: colors.outlineVariant),
                            ),
                            child: ListTile(
                              dense: true,
                              leading: const Icon(PhosphorIconsRegular.sparkle),
                              title: const Text('Tóm tắt đoạn chat'),
                              subtitle: Text(
                                unreadCount > 0
                                    ? '$unreadLabel · Xem nhanh nội dung chính'
                                    : 'Xem nhanh những tin mới trong cuộc trò chuyện',
                              ),
                              trailing: IconButton(
                                tooltip: 'Ẩn tóm tắt',
                                icon: const Icon(
                                  PhosphorIconsRegular.x,
                                  size: 18,
                                ),
                                onPressed: () =>
                                    setState(() => showCatchUp = false),
                              ),
                              onTap: () => perform(() => openCatchUp(meta)),
                            ),
                          ),
                        if (cached)
                          const ListTile(
                            dense: true,
                            leading: Icon(PhosphorIconsRegular.cloudSlash),
                            title: Text('Ngoại tuyến · Đang xem tin đã lưu'),
                          ),
                        if (!searching &&
                            !cached &&
                            data != null &&
                            !s.hasError)
                          ChatActivity(
                            key: ValueKey(chat.id),
                            repo: repo,
                            cid: chat.id,
                            clearedAt: prefs['clearedAt'] as int? ?? 0,
                            onBoard: openGroupBoard,
                          ),
                        if (notice != null && !cached && !s.hasError)
                          StreamBuilder(
                            stream: notice,
                            builder: (_, snap) {
                              final text = fields(snap.data)['content'];
                              return text is String
                                  ? Material(
                                      color: colors.tertiaryContainer,
                                      shape: Border(
                                        bottom: BorderSide(
                                          color: colors.outlineVariant,
                                        ),
                                      ),
                                      child: ListTile(
                                        dense: true,
                                        leading: Icon(
                                          PhosphorIconsRegular.pushPin,
                                          color: colors.onTertiaryContainer,
                                        ),
                                        title: Text(
                                          text,
                                          maxLines: 3,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            color: colors.onTertiaryContainer,
                                          ),
                                        ),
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
                                      (a, b) => (b['createdAt'] as int)
                                          .compareTo(a['createdAt'] as int),
                                    );
                              if (pinned.isEmpty) {
                                return const SizedBox.shrink();
                              }
                              return Material(
                                color: colors.surfaceContainerLow,
                                shape: Border(
                                  bottom: BorderSide(
                                    color: colors.outlineVariant,
                                  ),
                                ),
                                child: ListTile(
                                  dense: true,
                                  leading: Icon(
                                    PhosphorIconsRegular.chartBar,
                                    color: colors.primary,
                                  ),
                                  title: Text(
                                    pinned.first['text'] as String,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  subtitle: const Text('Bình chọn đã ghim'),
                                  onTap: () => openGroupBoard('polls'),
                                ),
                              );
                            },
                          ),
                        Expanded(
                          child: s.hasError
                              ? StatePanel(
                                  readableError(s.error),
                                  icon: PhosphorIconsRegular.lockSimple,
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
                                    arrived(liveMessages, cached: cached);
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
                                      fit: StackFit.expand,
                                      children: [
                                        GestureDetector(
                                          behavior: HitTestBehavior.translucent,
                                          onTap: () {
                                            if (activeActionMessage != null) {
                                              setState(
                                                () =>
                                                    activeActionMessage = null,
                                              );
                                            }
                                          },
                                          child: messageList(window, focused, (
                                            i,
                                          ) {
                                            final m = timeline[i];
                                            final own = m.senderId == repo.uid;
                                            final stream = profiles.putIfAbsent(
                                              m.senderId,
                                              () => repo
                                                  .value(
                                                    profileReadPath(
                                                      repo.uid,
                                                      m.senderId,
                                                    ),
                                                  )
                                                  .shareReplay(maxSize: 1),
                                            );
                                            final currentDay =
                                                DateTime.fromMillisecondsSinceEpoch(
                                                  m.createdAt,
                                                );
                                            final prevDay = i > 0
                                                ? DateTime.fromMillisecondsSinceEpoch(
                                                    timeline[i - 1].createdAt,
                                                  )
                                                : null;
                                            final nextDay =
                                                i < timeline.length - 1
                                                ? DateTime.fromMillisecondsSinceEpoch(
                                                    timeline[i + 1].createdAt,
                                                  )
                                                : null;
                                            final showDateDivider =
                                                i == 0 ||
                                                !DateUtils.isSameDay(
                                                  prevDay,
                                                  currentDay,
                                                );
                                            // Share a profile subscription through a single header per sender run.
                                            final first =
                                                i == 0 ||
                                                timeline[i - 1].senderId !=
                                                    m.senderId ||
                                                !DateUtils.isSameDay(
                                                  prevDay,
                                                  currentDay,
                                                ) ||
                                                (m.createdAt -
                                                            timeline[i - 1]
                                                                .createdAt)
                                                        .abs() >
                                                    180000 ||
                                                m.replyTo != null;
                                            final lastInRun =
                                                i == timeline.length - 1 ||
                                                timeline[i + 1].senderId !=
                                                    m.senderId ||
                                                !DateUtils.isSameDay(
                                                  currentDay,
                                                  nextDay,
                                                ) ||
                                                (timeline[i + 1].createdAt -
                                                            m.createdAt)
                                                        .abs() >
                                                    180000 ||
                                                timeline[i + 1].replyTo != null;
                                            final info = fields(meta[m.id]);
                                            final marks = questionMarks(
                                              fields(info['anchors']),
                                              prefs,
                                            );
                                            final followers = fields(
                                              info['followers'],
                                            );
                                            final answered =
                                                info['answer'] != null;
                                            final following =
                                                followers[repo.uid] == true;
                                            final target = timeline
                                                .where(
                                                  (row) => row.id == m.replyTo,
                                                )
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
                                            final replyBlock =
                                                (m.replyTo != null ||
                                                    (chat.type ==
                                                            ChatType.group &&
                                                        !cached &&
                                                        (target != null ||
                                                            olderTarget !=
                                                                null)))
                                                ? InkWell(
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          8,
                                                        ),
                                                    onTap: m.replyTo == null
                                                        ? null
                                                        : () => perform(
                                                            () =>
                                                                m.anchor != null
                                                                ? openAnchorSource(
                                                                    m,
                                                                  )
                                                                : jumpToOriginal(
                                                                    m.replyTo!,
                                                                    timeline,
                                                                  ),
                                                          ),
                                                    child: Container(
                                                      padding:
                                                          const EdgeInsets.symmetric(
                                                            horizontal: 8,
                                                            vertical: 4,
                                                          ),
                                                      decoration: BoxDecoration(
                                                        color: colors
                                                            .surfaceContainerHigh,
                                                        borderRadius:
                                                            BorderRadius.circular(
                                                              8,
                                                            ),
                                                        border: Border(
                                                          left: BorderSide(
                                                            color:
                                                                Theme.of(
                                                                      context,
                                                                    )
                                                                    .colorScheme
                                                                    .primary,
                                                            width: 2,
                                                          ),
                                                        ),
                                                      ),
                                                      child: Row(
                                                        mainAxisSize:
                                                            MainAxisSize.min,
                                                        children: [
                                                          if (chat.type ==
                                                                  ChatType
                                                                      .group &&
                                                              !cached &&
                                                              (target != null ||
                                                                  olderTarget !=
                                                                      null))
                                                            StreamBuilder(
                                                              stream:
                                                                  olderTarget,
                                                              initialData:
                                                                  target,
                                                              builder: (_, snapshot) {
                                                                final source =
                                                                    target ??
                                                                    snapshot
                                                                        .data;
                                                                return source ==
                                                                            null ||
                                                                        source
                                                                            .recalled
                                                                    ? const SizedBox.shrink()
                                                                    : Padding(
                                                                        padding: const EdgeInsets.only(
                                                                          right:
                                                                              6,
                                                                        ),
                                                                        child: replyMention(
                                                                          source,
                                                                        ),
                                                                      );
                                                              },
                                                            ),
                                                          if (m.replyTo != null)
                                                            Flexible(
                                                              child:
                                                                  _MessageQuote(
                                                                    replyLabel(
                                                                      m,
                                                                      target,
                                                                      prefs,
                                                                    ),
                                                                  ),
                                                            ),
                                                        ],
                                                      ),
                                                    ),
                                                  )
                                                : null;
                                            final subIndent = own
                                                ? const EdgeInsets.only(
                                                    right: 12,
                                                  )
                                                : EdgeInsets.only(
                                                    left:
                                                        chat.type ==
                                                            ChatType.group
                                                        ? 50
                                                        : 12,
                                                    right: 12,
                                                  );
                                            final mediaCard =
                                                !cached &&
                                                    m.kind == 'image' &&
                                                    !m.recalled
                                                ? _ImagePreview(
                                                    key: ValueKey(
                                                      'img_${m.id}',
                                                    ),
                                                    repo: repo,
                                                    cid: chat.id,
                                                    message: m,
                                                    onTap: () => perform(
                                                      () => openAttachment(m),
                                                    ),
                                                  )
                                                : null;
                                            final bubble = Column(
                                              crossAxisAlignment: own
                                                  ? CrossAxisAlignment.end
                                                  : CrossAxisAlignment.start,
                                              children: [
                                                if (m.kind == 'question')
                                                  Padding(
                                                    padding: subIndent,
                                                    child: _MessageCaption(
                                                      answered
                                                          ? Icons
                                                                .check_circle_outline
                                                          : PhosphorIconsRegular
                                                                .question,
                                                      answered
                                                          ? 'Đã chốt đáp án'
                                                          : 'Câu hỏi đang mở',
                                                    ),
                                                  ),
                                                if (info['pinned'] == true &&
                                                    !m.recalled)
                                                  Padding(
                                                    padding: subIndent,
                                                    child:
                                                        const _MessageCaption(
                                                          PhosphorIconsRegular
                                                              .pushPin,
                                                          'Đã ghim',
                                                        ),
                                                  ),
                                                if (fields(
                                                          prefs['marked'],
                                                        )[m.id] ==
                                                        true &&
                                                    !m.recalled)
                                                  Padding(
                                                    padding: subIndent,
                                                    child: const Icon(
                                                      PhosphorIconsFill.star,
                                                      size: 18,
                                                      semanticLabel:
                                                          'Đã đánh dấu riêng',
                                                    ),
                                                  ),
                                                MessageBubble(
                                                  message: m,
                                                  repo: cached ? null : repo,
                                                  isGroup:
                                                      chat.type ==
                                                      ChatType.group,
                                                  showTime: lastInRun,
                                                  replyHeader: replyBlock,
                                                  mediaContent: mediaCard,
                                                  highlighted:
                                                      m.id == focusedMessage,
                                                  searchTerm:
                                                      m.id == focusedMessage &&
                                                          searching
                                                      ? searchInput.text.trim()
                                                      : '',
                                                  marks: marks.values,
                                                  textSelectionEnabled:
                                                      !selecting &&
                                                      activeTextSelectionMessage ==
                                                          m.id &&
                                                      !m.recalled &&
                                                      mediaCard == null &&
                                                      m.kind != 'image' &&
                                                      m.kind != 'file',
                                                  onExitTextSelection: () {
                                                    if (activeTextSelectionMessage ==
                                                        m.id) {
                                                      setState(
                                                        () =>
                                                            activeTextSelectionMessage =
                                                                null,
                                                      );
                                                    }
                                                  },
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
                                                  showAuthor:
                                                      chat.type ==
                                                          ChatType.group &&
                                                      first,
                                                  profile:
                                                      chat.type ==
                                                              ChatType.group &&
                                                          first &&
                                                          !cached
                                                      ? stream
                                                      : null,
                                                  fallback: own
                                                      ? 'Bạn'
                                                      : chat.peerUid ==
                                                            m.senderId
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
                                                  Padding(
                                                    padding: subIndent,
                                                    child: TextButton.icon(
                                                      onPressed: () => perform(
                                                        () => m.kind == 'image'
                                                            ? openImageQuestions(
                                                                m,
                                                              )
                                                            : openTextQuestions(
                                                                m,
                                                              ),
                                                      ),
                                                      icon: const Icon(
                                                        Icons
                                                            .location_on_outlined,
                                                      ),
                                                      label: Text(
                                                        '${marks.length} câu hỏi tại đây',
                                                      ),
                                                    ),
                                                  ),
                                                if (m.kind == 'question' &&
                                                    !m.recalled &&
                                                    !cached)
                                                  Padding(
                                                    padding: subIndent,
                                                    child: Wrap(
                                                      crossAxisAlignment:
                                                          WrapCrossAlignment
                                                              .center,
                                                      children: [
                                                        if (!own)
                                                          TextButton.icon(
                                                            onPressed: enabled
                                                                ? () => perform(
                                                                    () => repo.followQuestion(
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
                                                        if (followers
                                                            .isNotEmpty)
                                                          Text(
                                                            '${followers.length} bạn cũng thắc mắc',
                                                          ),
                                                      ],
                                                    ),
                                                  ),
                                                if ((!m.recalled &&
                                                        reactions.values
                                                            .whereType<String>()
                                                            .isNotEmpty) ||
                                                    (!cached &&
                                                        !m.recalled &&
                                                        m.kind == 'file'))
                                                  Padding(
                                                    padding: subIndent,
                                                    child: Wrap(
                                                      spacing: 4,
                                                      runSpacing: 4,
                                                      crossAxisAlignment:
                                                          WrapCrossAlignment
                                                              .center,
                                                      children: [
                                                        if (!m.recalled)
                                                          for (final emoji
                                                              in reactions
                                                                  .values
                                                                  .whereType<
                                                                    String
                                                                  >()
                                                                  .toSet())
                                                            _ReactionCount(
                                                              emoji,
                                                              reactions.values
                                                                  .where(
                                                                    (value) =>
                                                                        value ==
                                                                        emoji,
                                                                  )
                                                                  .length,
                                                            ),
                                                        if (!cached &&
                                                            !m.recalled &&
                                                            m.kind == 'file')
                                                          TextButton.icon(
                                                            onPressed: () =>
                                                                perform(
                                                                  () =>
                                                                      openAttachment(
                                                                        m,
                                                                      ),
                                                                ),
                                                            icon: const Icon(
                                                              PhosphorIconsRegular
                                                                  .downloadSimple,
                                                            ),
                                                            label: const Text(
                                                              'Tải tệp',
                                                            ),
                                                          ),
                                                      ],
                                                    ),
                                                  ),
                                              ],
                                            );
                                            final rowWidget = Semantics(
                                              key: ValueKey(m.id),
                                              container: true,
                                              explicitChildNodes: true,
                                              label: 'Tin nhắn ${m.content}',
                                              child: _MessageActions(
                                                key: m.id == focusedMessage
                                                    ? focusRow
                                                    : ValueKey(m.id),
                                                own: own,
                                                alignStart: false,
                                                expanded:
                                                    activeActionMessage == m.id,
                                                textSelectionActive:
                                                    !selecting &&
                                                    activeTextSelectionMessage ==
                                                        m.id,
                                                onToggleExpanded: () => setState(
                                                  () {
                                                    activeTextSelectionMessage =
                                                        null;
                                                    activeActionMessage =
                                                        activeActionMessage ==
                                                            m.id
                                                        ? null
                                                        : m.id;
                                                  },
                                                ),
                                                onDismissExpanded: () {
                                                  if (activeActionMessage ==
                                                      m.id) {
                                                    setState(
                                                      () =>
                                                          activeActionMessage =
                                                              null,
                                                    );
                                                  }
                                                },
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
                                                    reactions[repo.uid]
                                                        as String?,
                                                onSelectText:
                                                    !m.recalled &&
                                                        mediaCard == null &&
                                                        m.kind != 'image' &&
                                                        m.kind != 'file'
                                                    ? () {
                                                        inputFocus.unfocus();
                                                        setState(() {
                                                          activeActionMessage =
                                                              null;
                                                          activeTextSelectionMessage =
                                                              m.id;
                                                        });
                                                      }
                                                    : null,
                                                menu: olderTarget == null
                                                    ? messageMenu(
                                                        m,
                                                        info,
                                                        target,
                                                      )
                                                    : StreamBuilder(
                                                        stream: olderTarget,
                                                        builder:
                                                            (_, snapshot) =>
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
                                                              if (checked ==
                                                                  true) {
                                                                selectedMessages[m
                                                                        .id] =
                                                                    m;
                                                              } else {
                                                                selectedMessages
                                                                    .remove(
                                                                      m.id,
                                                                    );
                                                              }
                                                            }),
                                                      )
                                                    : null,
                                                child: bubble,
                                              ),
                                            );
                                            if (!showDateDivider) {
                                              return rowWidget;
                                            }
                                            final now = DateTime.now();
                                            final yesterday = now.subtract(
                                              const Duration(days: 1),
                                            );
                                            final dayLabel =
                                                DateUtils.isSameDay(
                                                  currentDay,
                                                  now,
                                                )
                                                ? 'Hôm nay'
                                                : DateUtils.isSameDay(
                                                    currentDay,
                                                    yesterday,
                                                  )
                                                ? 'Hôm qua'
                                                : '${currentDay.day}/${currentDay.month}/${currentDay.year}';
                                            return Column(
                                              key: ValueKey('day_${m.id}'),
                                              mainAxisSize: MainAxisSize.min,
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.stretch,
                                              children: [
                                                Center(
                                                  child: Padding(
                                                    padding:
                                                        const EdgeInsets.symmetric(
                                                          vertical: 10,
                                                        ),
                                                    child: Container(
                                                      padding:
                                                          const EdgeInsets.symmetric(
                                                            horizontal: 12,
                                                            vertical: 4,
                                                          ),
                                                      decoration: BoxDecoration(
                                                        color: colors
                                                            .surfaceContainerHighest
                                                            .withValues(
                                                              alpha: 0.7,
                                                            ),
                                                        borderRadius:
                                                            BorderRadius.circular(
                                                              999,
                                                            ),
                                                      ),
                                                      child: Text(
                                                        dayLabel,
                                                        style: Theme.of(context)
                                                            .textTheme
                                                            .labelSmall
                                                            ?.copyWith(
                                                              color: colors
                                                                  .onSurfaceVariant,
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w600,
                                                            ),
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                                rowWidget,
                                              ],
                                            );
                                          }),
                                        ),
                                        if (!searching &&
                                            (unreadCount > 0 ||
                                                history != null ||
                                                focused))
                                          Positioned(
                                            bottom: 8,
                                            right: 12,
                                            child: FilledButton.tonalIcon(
                                              onPressed: jump,
                                              icon: const Icon(
                                                PhosphorIconsRegular.arrowDown,
                                              ),
                                              label: Text(
                                                !searching && unreadCount > 0
                                                    ? unreadLabel
                                                    : 'Về cuối chat',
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
                                  ? PhosphorIconsRegular.question
                                  : PhosphorIconsRegular.quotes,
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
                              icon: const Icon(PhosphorIconsRegular.x),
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
                        else ...[
                          if (speechListening || speechProcessing)
                            speechStatusBar(colors),
                          Container(
                            padding: const EdgeInsets.fromLTRB(10, 8, 12, 10),
                            decoration: BoxDecoration(
                              color: colors.surfaceContainerLow,
                              border: Border(
                                top: BorderSide(color: colors.outlineVariant),
                              ),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                PopupMenuButton<String>(
                                  enabled: enabled,
                                  tooltip: 'Thêm vào tin nhắn',
                                  icon: const Icon(PhosphorIconsRegular.plus),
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
                                    const PopupMenuItem(
                                      value: 'poll',
                                      child: Text('Tạo bình chọn'),
                                    ),
                                    const PopupMenuItem(
                                      value: 'note',
                                      child: Text('Viết ghi chú'),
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
                                const SizedBox(width: 4),
                                speechMicButton(
                                  data != null && !s.hasError && !sending,
                                  colors,
                                ),
                                const SizedBox(width: 4),
                                ValueListenableBuilder(
                                  valueListenable: input,
                                  builder: (_, value, _) => IconButton.filled(
                                    tooltip: 'Gửi tin nhắn',
                                    style: IconButton.styleFrom(
                                      backgroundColor: colors.primary,
                                      foregroundColor: colors.onPrimary,
                                    ),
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
                                        : const Icon(
                                            PhosphorIconsFill.paperPlaneRight,
                                          ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    );
                  },
                ),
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
    this.isGroup = false,
    this.showTime = true,
    this.showDivider = false,
    this.replyHeader,
    this.mediaContent,
    this.nickname,
    this.onAsk,
    this.textSelectionEnabled = false,
    this.onExitTextSelection,
    this.marks = const [],
    this.highlighted = false,
    this.searchTerm = '',
    this.repo,
  });
  final ChatMessage message;
  final bool own, showAuthor, isGroup, showTime, showDivider;
  final Widget? replyHeader;
  final Widget? mediaContent;
  final Stream<Object?>? profile;
  final String fallback;
  final String? nickname;
  final VoidCallback onProfile;
  final ValueChanged<QuestionAnchor>? onAsk;
  final bool textSelectionEnabled;
  final VoidCallback? onExitTextSelection;
  final Iterable<QuestionAnchor> marks;
  final bool highlighted;
  final String searchTerm;
  final ChatRepository? repo;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) =>
        _buildBubble(context, (constraints.maxWidth * 0.78).clamp(0.0, 540.0)),
  );

  Widget _buildBubble(BuildContext context, double maxBubbleWidth) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final outgoing = own && !message.recalled && !highlighted;
    final foreground = outgoing
        ? (isDark ? colors.onPrimaryContainer : colors.onPrimary)
        : highlighted
        ? colors.onTertiaryContainer
        : null;
    final baseStyle = message.recalled
        ? theme.textTheme.bodyMedium?.copyWith(
            fontStyle: FontStyle.italic,
            color: colors.onSurfaceVariant,
          )
        : message.kind == 'sticker'
        ? theme.textTheme.headlineMedium
        : theme.textTheme.bodyLarge?.copyWith(height: 1.38, color: foreground);

    final radius = own
        ? BorderRadius.only(
            topLeft: const Radius.circular(16),
            bottomLeft: const Radius.circular(16),
            topRight: Radius.circular(showAuthor ? 16 : 6),
            bottomRight: Radius.circular(showTime ? 16 : 6),
          )
        : BorderRadius.only(
            topRight: const Radius.circular(16),
            bottomRight: const Radius.circular(16),
            topLeft: Radius.circular(showAuthor ? 16 : 6),
            bottomLeft: Radius.circular(showTime ? 16 : 6),
          );

    final bubbleSurface = ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxBubbleWidth),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: highlighted
              ? colors.tertiaryContainer
              : message.recalled
              ? colors.surfaceContainerLow
              : own
              ? (isDark
                    ? colors.primaryContainer
                    : Color.alphaBlend(const Color(0x26000000), colors.primary))
              : (isDark
                    ? colors.surfaceContainerLow
                    : colors.surfaceContainerLowest),
          borderRadius: radius,
          border: highlighted
              ? Border.all(color: colors.tertiary, width: 1.5)
              : message.recalled || !own
              ? Border.all(color: colors.outlineVariant)
              : null,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (replyHeader != null) ...[
              replyHeader!,
              const SizedBox(height: 6),
            ],
            if (mediaContent != null)
              mediaContent!
            else
              _QuestionText(
                message.content,
                style: baseStyle,
                marks: message.recalled ? const [] : marks,
                searchTerm: searchTerm,
                onAsk: onAsk,
                selectable: textSelectionEnabled && !message.recalled,
                selectAllOnEntry: true,
                onExitSelection: onExitTextSelection,
              ),
            if (showTime) ...[
              const SizedBox(height: 4),
              Builder(
                builder: (_) {
                  final d = DateTime.fromMillisecondsSinceEpoch(
                    message.createdAt,
                  );
                  final hm =
                      '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
                  return Text(
                    hm,
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontSize: 11,
                      color:
                          foreground?.withValues(alpha: 0.82) ??
                          colors.onSurfaceVariant,
                    ),
                  );
                },
              ),
            ],
          ],
        ),
      ),
    );

    if (own) {
      return Padding(
        padding: EdgeInsets.fromLTRB(
          12,
          showAuthor ? 8 : 2,
          12,
          showTime ? 4 : 1,
        ),
        child: Align(alignment: Alignment.centerRight, child: bubbleSurface),
      );
    }

    final nameLabel = showAuthor
        ? StreamBuilder(
            stream: profile,
            builder: (_, s) {
              final p = fields(s.data);
              final name = p['displayName'] as String? ?? fallback;
              return InkWell(
                onTap: onProfile,
                borderRadius: BorderRadius.circular(6),
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 3, left: 2),
                  child: Text(
                    nickname ?? name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ),
              );
            },
          )
        : null;

    if (!isGroup) {
      return Padding(
        padding: EdgeInsets.fromLTRB(
          12,
          showAuthor ? 8 : 2,
          12,
          showTime ? 4 : 1,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [?nameLabel, bubbleSurface],
        ),
      );
    }

    return Padding(
      padding: EdgeInsets.fromLTRB(
        12,
        showAuthor ? 8 : 2,
        12,
        showTime ? 4 : 1,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 38,
            child: showAuthor
                ? StreamBuilder(
                    stream: profile,
                    builder: (_, s) {
                      final p = fields(s.data);
                      final name = p['displayName'] as String? ?? fallback;
                      return GestureDetector(
                        onTap: onProfile,
                        child: Align(
                          alignment: Alignment.topLeft,
                          child: ChatAvatar(
                            name,
                            avatar: p['avatarId'] as String? ?? '',
                            repo: repo,
                            uid: message.senderId,
                            radius: 15,
                          ),
                        ),
                      );
                    },
                  )
                : null,
          ),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [?nameLabel, bubbleSurface],
            ),
          ),
        ],
      ),
    );
  }
}

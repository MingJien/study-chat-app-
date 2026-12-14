import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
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

import '../../../core/widgets/app_surfaces.dart';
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
part 'chat_attention.dart';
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
  final String? initialMessageId;
  final ChatSummary chat;
  final SpeechInputGateway? speechInput;
  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  static final drafts = _LocalChatDrafts();
  final input = TextEditingController(), scroll = ScrollController();
  late final String draftKey =
      'study-chat-draft/${Uri.encodeComponent(repo.uid)}/${Uri.encodeComponent(chat.id)}';
  late final String wallpaperKey = 'chat-wallpaper:$draftKey';
  Uint8List? wallpaper;
  bool wallpaperBusy = false, disbanding = false;
  String savedInput = '';
  bool draftEdited = false;
  late Stream<ChatPageData> feed;
  late final Stream<ChatPresence>? presence;
  late final members = Rx.defer(
    () => repo.value('roomMembers/${chat.id}'),
    reusable: true,
  );
  late final StreamSubscription<bool> connection;
  final profiles = <String, Stream<Object?>>{};
  final replySources = <String, Stream<ChatMessage?>>{};
  late final details = repo.value('interactions/${chat.id}');
  late final preferences = repo.value('chatPrefs/${repo.uid}/${chat.id}');
  late final readPoint = repo.watchReadPoint(chat.id);
  late final Stream<Object?>? contactStatus =
      chat.type == ChatType.direct && chat.peerUid != null
      ? repo.value('contacts/${repo.uid}/${chat.peerUid}').onErrorReturn(null)
      : null;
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
  int? speechSelectionStart, speechSelectionEnd;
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
    unawaited(restoreWallpaper());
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
    conversationName = Rx.defer(
      () => repo.value(
        chat.peerUid == null
            ? 'rooms/${chat.id}/roomName'
            : profileReadPath(repo.uid, chat.peerUid!, field: 'displayName'),
      ),
      reusable: true,
    );
    presence = chat.peerUid == null
        ? null
        : Rx.defer(() => repo.watchPresence(chat.peerUid!), reusable: true);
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
      if (!locatingUnread) return;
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
        if (!mounted) return;
        if (revision == focusRevision) {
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
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final headerBg = isDark
        ? colors.surfaceContainerLow
        : colors.surfaceContainerLowest;
    final canvasBg = isDark ? const Color(0xFF0E1412) : const Color(0xFFF3F6F4);
    currentPrefs = prefs;
    final scaffold = Scaffold(
      backgroundColor: canvasBg,
      appBar: AppBar(
        titleSpacing: 0,
        toolbarHeight: 56,
        backgroundColor: headerBg,
        shape: Border(
          bottom: BorderSide(
            color: colors.outlineVariant.withValues(alpha: 0.85),
          ),
        ),
        actions: searching
            ? []
            : [
                IconButton(
                  tooltip: 'Tìm tin nhắn',
                  onPressed: openSearch,
                  icon: const Icon(
                    PhosphorIconsRegular.magnifyingGlass,
                    size: 21,
                  ),
                ),
                IconButton(
                  tooltip: chat.type == ChatType.group
                      ? 'Bảng tin nhóm'
                      : 'Bảng tin hội thoại',
                  icon: const Icon(PhosphorIconsRegular.squaresFour, size: 21),
                  onPressed: openGroupBoard,
                ),
                IconButton(
                  tooltip: 'Công cụ hội thoại',
                  icon: const Icon(
                    PhosphorIconsRegular.dotsThreeVertical,
                    size: 21,
                  ),
                  onPressed: disbanding
                      ? null
                      : () => openConversationInfo(meta, prefs),
                ),
              ],
        title: searching
            ? searchField()
            : Row(
                children: [
                  if (presence != null)
                    StreamBuilder(
                      stream: presence,
                      builder: (_, s) => ChatAvatar(
                        chat.title,
                        group: false,
                        online: s.data?.online == true,
                        avatar: chat.avatar,
                        repo: repo,
                        uid: chat.peerUid,
                        roomId: chat.id,
                        radius: 18,
                      ),
                    )
                  else
                    ChatAvatar(
                      chat.title,
                      group: chat.type == ChatType.group,
                      avatar: chat.avatar,
                      repo: repo,
                      uid: chat.peerUid,
                      roomId: chat.id,
                      radius: 18,
                    ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        StreamBuilder(
                          stream: conversationName,
                          builder: (_, s) => Row(
                            children: [
                              if (prefs['pinned'] == true)
                                Padding(
                                  padding: const EdgeInsets.only(right: 4),
                                  child: Icon(
                                    PhosphorIconsFill.pushPin,
                                    size: 13,
                                    color: colors.primary,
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
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w600,
                                  ),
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
                              final isOnline = p?.online == true;
                              return Text(
                                p == null
                                    ? 'Chat riêng'
                                    : isOnline
                                    ? 'Đang trực tuyến'
                                    : p.lastSeen == null
                                    ? 'Ngoại tuyến'
                                    : 'Hoạt động ${timeLabel(p.lastSeen!, full: true)}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  fontSize: 11.5,
                                  color: isOnline
                                      ? colors.primary
                                      : colors.onSurfaceVariant,
                                  fontWeight: isOnline
                                      ? FontWeight.w600
                                      : FontWeight.w400,
                                ),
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
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  fontSize: 11.5,
                                  color: colors.onSurfaceVariant,
                                ),
                              );
                            },
                          ),
                      ],
                    ),
                  ),
                ],
              ),
      ),
      body: _ChatCanvas(
        wallpaper: wallpaper,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 850),
            child: StreamBuilder<Object?>(
              stream: contactStatus ?? const Stream<Object?>.empty(),
              initialData: chat.type == ChatType.direct ? 'friends' : null,
              builder: (context, contactSnap) => StreamBuilder(
                stream: readPoint,
                builder: (context, checkpoint) => StreamBuilder(
                  stream: feed,
                  builder: (context, s) {
                    final contactState = chat.type == ChatType.direct
                        ? contactSnap.data as String?
                        : null;
                    final isFriend =
                        chat.type != ChatType.direct ||
                        contactState == 'friends';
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
                        !sending &&
                        isFriend;
                    Widget thread(List<ChatTimelineActivity> activity) {
                      final hasLiveContent =
                          !cached && !s.hasError && data != null;
                      final timelineEvents = hasLiveContent && !searching
                          ? activity.where((entry) => !entry.due).toList()
                          : const <ChatTimelineActivity>[];
                      final canSummarize =
                          !searching &&
                          showCatchUp &&
                          repo.online &&
                          hasLiveContent;
                      final knownMessages = <String, ChatMessage>{
                        for (final msg in olderMessages.values) msg.id: msg,
                        for (final msg in timeline) msg.id: msg,
                      };
                      final pinnedEntries = <({int time, _AttentionItem item})>[
                        for (final entry in meta.entries)
                          if (fields(entry.value)['pinned'] == true)
                            () {
                              final msg = knownMessages[entry.key];
                              final validMsg = msg != null && !msg.recalled
                                  ? msg
                                  : null;
                              return (
                                time: validMsg?.createdAt ?? 0,
                                item: (
                                  icon: PhosphorIconsRegular.pushPin,
                                  label:
                                      validMsg?.content ?? 'Tin nhắn đã ghim',
                                  detail: null,
                                  onTap: () => validMsg != null
                                      ? perform(() => focusMessage(validMsg))
                                      : openGroupBoard('pins'),
                                ),
                              );
                            }(),
                        for (final entry in activity.where((e) => e.pinned))
                          (
                            time: entry.time,
                            item: (
                              icon: switch (entry.tab) {
                                'polls' => PhosphorIconsRegular.chartBar,
                                'reminders' => PhosphorIconsRegular.alarm,
                                'notes' => PhosphorIconsRegular.note,
                                _ =>
                                  entry.title == 'Thông báo nhóm'
                                      ? PhosphorIconsRegular.megaphone
                                      : PhosphorIconsRegular.pushPin,
                              },
                              label: entry.detail ?? entry.title,
                              detail: null,
                              onTap: () => openActivity(entry),
                            ),
                          ),
                      ]..sort((a, b) => b.time.compareTo(a.time));
                      final attention = <_AttentionItem>[
                        for (final entry in activity.reversed.where(
                          (entry) => entry.due,
                        ))
                          (
                            icon: PhosphorIconsRegular.alarm,
                            label: entry.title,
                            detail: entry.detail,
                            onTap: () => openGroupBoard('reminders'),
                          ),
                        for (final entry in pinnedEntries) entry.item,
                        if (canSummarize)
                          (
                            icon: PhosphorIconsRegular.sparkle,
                            label: 'Tóm tắt đoạn chat',
                            detail: null,
                            onTap: () => perform(() => openCatchUp(meta)),
                          ),
                      ];
                      Widget activityTile(ChatTimelineActivity entry) =>
                          ChatTimelineActivityTile(
                            entry,
                            onTap: entry.tab == null
                                ? null
                                : () => openActivity(entry),
                          );
                      return Column(
                        children: [
                          if (searching) searchControls(),
                          if (!searching &&
                              hasLiveContent &&
                              attention.isNotEmpty)
                            _ConversationAttention(
                              key: const ValueKey('chat_attention_bar'),
                              items: attention,
                              onDismissSummary: canSummarize
                                  ? () => setState(() => showCatchUp = false)
                                  : null,
                            ),
                          if (cached)
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                color: colors.secondaryContainer,
                                border: Border(
                                  bottom: BorderSide(
                                    color: colors.outlineVariant,
                                  ),
                                ),
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    PhosphorIconsRegular.cloudSlash,
                                    size: 16,
                                    color: colors.onSecondaryContainer,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      'Ngoại tuyến · Đang xem tin đã lưu',
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                            color: colors.onSecondaryContainer,
                                            fontWeight: FontWeight.w500,
                                          ),
                                    ),
                                  ),
                                ],
                              ),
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
                                ? const Center(
                                    child: CircularProgressIndicator(),
                                  )
                                : timeline.isEmpty && timelineEvents.isNotEmpty
                                ? ListView(
                                    controller: scroll,
                                    reverse: true,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 16,
                                      vertical: 8,
                                    ),
                                    children: timelineEvents.reversed
                                        .map(activityTile)
                                        .toList(),
                                  )
                                : timeline.isEmpty
                                ? StatePanel(
                                    cached
                                        ? 'Chưa có tin đã lưu trên thiết bị này.'
                                        : 'Chưa có tin nhắn. Hãy bắt đầu cuộc thảo luận.',
                                  )
                                : Builder(
                                    builder: (_) {
                                      arrived(liveMessages, cached: cached);
                                      final focused = focusedMessage != null;
                                      final eventRows =
                                          <int, List<ChatTimelineActivity>>{};
                                      var nextMessage = 0;
                                      for (final entry in timelineEvents) {
                                        if (entry.time <
                                                timeline.first.createdAt &&
                                            (history != null ||
                                                (data.mayHaveOlder &&
                                                    !oldestReached))) {
                                          continue;
                                        }
                                        while (nextMessage < timeline.length &&
                                            timeline[nextMessage].createdAt <=
                                                entry.time) {
                                          nextMessage++;
                                        }
                                        (eventRows[nextMessage] ??= []).add(
                                          entry,
                                        );
                                      }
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
                                            behavior:
                                                HitTestBehavior.translucent,
                                            onTap: () {
                                              if (activeActionMessage != null) {
                                                setState(
                                                  () => activeActionMessage =
                                                      null,
                                                );
                                              }
                                            },
                                            child: messageList(window, focused, (
                                              i,
                                            ) {
                                              final m = timeline[i];
                                              final canSelectText =
                                                  !m.recalled &&
                                                  m.kind != 'image' &&
                                                  m.kind != 'file';
                                              final own =
                                                  m.senderId == repo.uid;
                                              final stream = profiles
                                                  .putIfAbsent(
                                                    m.senderId,
                                                    () => repo
                                                        .value(
                                                          profileReadPath(
                                                            repo.uid,
                                                            m.senderId,
                                                          ),
                                                        )
                                                        .shareReplay(
                                                          maxSize: 1,
                                                        ),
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
                                                  timeline[i + 1].replyTo !=
                                                      null;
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
                                                    (row) =>
                                                        row.id == m.replyTo,
                                                  )
                                                  .firstOrNull;
                                              final replyParent =
                                                  target ??
                                                  (m.replyTo != null
                                                      ? olderMessages[m.replyTo]
                                                      : null);
                                              final replyToQuestion =
                                                  replyParent != null &&
                                                  replyParent.kind ==
                                                      'question' &&
                                                  !replyParent.recalled;
                                              final chosenAnswerId =
                                                  replyToQuestion
                                                  ? fields(
                                                      meta[replyParent.id],
                                                    )['answer']
                                                  : null;
                                              final isChosenAnswer =
                                                  replyToQuestion &&
                                                  chosenAnswerId == m.id &&
                                                  !m.recalled;
                                              final canMarkAnswer =
                                                  replyToQuestion &&
                                                  !m.recalled &&
                                                  !cached &&
                                                  enabled &&
                                                  replyParent.senderId ==
                                                      repo.uid &&
                                                  chosenAnswerId != m.id;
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
                                              final outgoingBubble =
                                                  own &&
                                                  !m.recalled &&
                                                  m.id != focusedMessage &&
                                                  !const {
                                                    'image',
                                                    'sticker',
                                                    'file',
                                                  }.contains(m.kind);
                                              final quoteBg = outgoingBubble
                                                  ? colors.primary.withValues(
                                                      alpha: 0.08,
                                                    )
                                                  : colors.surfaceContainer;
                                              final quoteBar = colors.primary;
                                              final quoteFg = outgoingBubble
                                                  ? colors.onSurface
                                                  : colors.onSurfaceVariant;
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
                                                            10,
                                                          ),
                                                      onTap: m.replyTo == null
                                                          ? null
                                                          : () => perform(
                                                              () =>
                                                                  m.anchor !=
                                                                      null
                                                                  ? openAnchorSource(
                                                                      m,
                                                                    )
                                                                  : jumpToOriginal(
                                                                      m.replyTo!,
                                                                      timeline,
                                                                    ),
                                                            ),
                                                      child: ClipRRect(
                                                        borderRadius:
                                                            BorderRadius.circular(
                                                              9,
                                                            ),
                                                        child: ColoredBox(
                                                          color: quoteBg,
                                                          child: Stack(
                                                            children: [
                                                              Padding(
                                                                padding:
                                                                    const EdgeInsets.fromLTRB(
                                                                      11,
                                                                      6,
                                                                      10,
                                                                      6,
                                                                    ),
                                                                child: Row(
                                                                  mainAxisSize:
                                                                      MainAxisSize
                                                                          .min,
                                                                  children: [
                                                                    if (chat.type ==
                                                                            ChatType.group &&
                                                                        !cached &&
                                                                        (target !=
                                                                                null ||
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
                                                                              snapshot.data;
                                                                          return source == null || source.recalled
                                                                              ? const SizedBox.shrink()
                                                                              : Padding(
                                                                                  padding: const EdgeInsets.only(right: 6),
                                                                                  child: replyMention(source, color: quoteBar),
                                                                                );
                                                                        },
                                                                      ),
                                                                    if (m.replyTo !=
                                                                        null)
                                                                      Flexible(
                                                                        child: _MessageQuote(
                                                                          replyLabel(
                                                                            m,
                                                                            target,
                                                                            prefs,
                                                                          ),
                                                                          color:
                                                                              quoteFg,
                                                                        ),
                                                                      ),
                                                                  ],
                                                                ),
                                                              ),
                                                              Positioned(
                                                                left: 0,
                                                                top: 0,
                                                                bottom: 0,
                                                                width: 3,
                                                                child: ColoredBox(
                                                                  color:
                                                                      quoteBar,
                                                                ),
                                                              ),
                                                            ],
                                                          ),
                                                        ),
                                                      ),
                                                    )
                                                  : null;
                                              final subIndent = own
                                                  ? const EdgeInsets.only(
                                                      right: 14,
                                                    )
                                                  : EdgeInsets.only(
                                                      left:
                                                          chat.type ==
                                                              ChatType.group
                                                          ? 52
                                                          : 14,
                                                      right: 14,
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
                                              final isPinnedMsg =
                                                  info['pinned'] == true &&
                                                  !m.recalled;
                                              final isMarkedMsg =
                                                  fields(
                                                        prefs['marked'],
                                                      )[m.id] ==
                                                      true &&
                                                  !m.recalled;
                                              final showQuestionCap =
                                                  m.kind == 'question' &&
                                                  (answered ||
                                                      chat.type ==
                                                          ChatType.group ||
                                                      m.anchor?.type != 'text');
                                              final hasMetaBadges =
                                                  isPinnedMsg ||
                                                  isMarkedMsg ||
                                                  isChosenAnswer ||
                                                  showQuestionCap;
                                              final bubble = Column(
                                                crossAxisAlignment: own
                                                    ? CrossAxisAlignment.end
                                                    : CrossAxisAlignment.start,
                                                children: [
                                                  if (hasMetaBadges)
                                                    Padding(
                                                      padding: subIndent.add(
                                                        const EdgeInsets.only(
                                                          bottom: 3,
                                                        ),
                                                      ),
                                                      child: Wrap(
                                                        spacing: 8,
                                                        runSpacing: 2,
                                                        alignment: own
                                                            ? WrapAlignment.end
                                                            : WrapAlignment
                                                                  .start,
                                                        children: [
                                                          if (showQuestionCap)
                                                            _MessageCaption(
                                                              answered
                                                                  ? PhosphorIconsFill
                                                                        .checkCircle
                                                                  : PhosphorIconsRegular
                                                                        .question,
                                                              answered
                                                                  ? 'Đã chốt đáp án'
                                                                  : 'Câu hỏi đang mở',
                                                              color: answered
                                                                  ? colors
                                                                        .primary
                                                                  : colors
                                                                        .onSurfaceVariant,
                                                            ),
                                                          if (isPinnedMsg)
                                                            _MessageCaption(
                                                              PhosphorIconsFill
                                                                  .pushPin,
                                                              'Đã ghim',
                                                              color: colors
                                                                  .primary,
                                                            ),
                                                          if (isMarkedMsg)
                                                            _MessageCaption(
                                                              PhosphorIconsFill
                                                                  .star,
                                                              'Đã đánh dấu',
                                                              semanticsLabel: 'Đã đánh dấu riêng',
                                                              color: isDark
                                                                  ? colors
                                                                        .tertiary
                                                                  : const Color(
                                                                      0xFFB45309,
                                                                    ),
                                                            ),
                                                          if (isChosenAnswer)
                                                            _MessageCaption(
                                                              PhosphorIconsFill
                                                                  .checkCircle,
                                                              'Đáp án đã chốt',
                                                              color: colors
                                                                  .primary,
                                                            ),
                                                        ],
                                                      ),
                                                    ),
                                                  MessageBubble(
                                                    message: m,
                                                    repo: cached ? null : repo,
                                                    isGroup:
                                                        chat.type ==
                                                        ChatType.group,
                                                    firstInGroup: first,
                                                    showTime: lastInRun,
                                                    replyHeader: replyBlock,
                                                    mediaContent: mediaCard,
                                                    onOpenAttachment:
                                                        !cached &&
                                                            !m.recalled &&
                                                            m.kind == 'file'
                                                        ? () => perform(
                                                            () =>
                                                                openAttachment(
                                                                  m,
                                                                ),
                                                          )
                                                        : null,
                                                    highlighted:
                                                        m.id == focusedMessage,
                                                    searchTerm:
                                                        m.id == focusedMessage &&
                                                            searching
                                                        ? searchInput.text
                                                              .trim()
                                                        : '',
                                                    marks: marks.values,
                                                    textSelectionEnabled:
                                                        !selecting &&
                                                        canSelectText &&
                                                        activeTextSelectionMessage ==
                                                            m.id,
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
                                                                focusInput:
                                                                    false,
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
                                                                ChatType
                                                                    .group &&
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
                                                      padding: subIndent.add(
                                                        const EdgeInsets.only(
                                                          top: 4,
                                                        ),
                                                      ),
                                                      child: Material(
                                                        color: headerBg,
                                                        shape: RoundedRectangleBorder(
                                                          borderRadius:
                                                              BorderRadius.circular(
                                                                999,
                                                              ),
                                                          side: BorderSide(
                                                            color: colors
                                                                .outlineVariant,
                                                          ),
                                                        ),
                                                        clipBehavior:
                                                            Clip.antiAlias,
                                                        child: InkWell(
                                                          onTap: () => perform(
                                                            () =>
                                                                m.kind ==
                                                                    'image'
                                                                ? openImageQuestions(
                                                                    m,
                                                                  )
                                                                : openTextQuestions(
                                                                    m,
                                                                  ),
                                                          ),
                                                          child: Padding(
                                                            padding:
                                                                const EdgeInsets.symmetric(
                                                                  horizontal:
                                                                      10,
                                                                  vertical: 5,
                                                                ),
                                                            child: Row(
                                                              mainAxisSize:
                                                                  MainAxisSize
                                                                      .min,
                                                              children: [
                                                                Icon(
                                                                  PhosphorIconsRegular
                                                                      .mapPin,
                                                                  size: 14,
                                                                  color: colors
                                                                      .primary,
                                                                ),
                                                                const SizedBox(
                                                                  width: 5,
                                                                ),
                                                                Text(
                                                                  '${marks.length} câu hỏi tại đây',
                                                                  style: theme
                                                                      .textTheme
                                                                      .labelSmall
                                                                      ?.copyWith(
                                                                        fontSize:
                                                                            12,
                                                                        color: colors
                                                                            .primary,
                                                                        fontWeight:
                                                                            FontWeight.w600,
                                                                      ),
                                                                ),
                                                              ],
                                                            ),
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                                  if (m.kind == 'question' &&
                                                      !m.recalled &&
                                                      !cached)
                                                    Padding(
                                                      padding: subIndent.add(
                                                        const EdgeInsets.only(
                                                          top: 5,
                                                        ),
                                                      ),
                                                      child: Wrap(
                                                        spacing: 8,
                                                        runSpacing: 4,
                                                        crossAxisAlignment:
                                                            WrapCrossAlignment
                                                                .center,
                                                        children: [
                                                          if (enabled)
                                                            _QuestionPillButton(
                                                              icon: PhosphorIconsRegular
                                                                  .arrowBendUpLeft,
                                                              label: 'Trả lời câu hỏi',
                                                              onTap: () {
                                                                setState(() {
                                                                  replying = m;
                                                                  draftAnchor =
                                                                      null;
                                                                  question =
                                                                      false;
                                                                });
                                                                inputFocus
                                                                    .requestFocus();
                                                              },
                                                            ),
                                                          if (!own)
                                                            _FollowQuestionButton(
                                                              key: ValueKey(
                                                                m.id,
                                                              ),
                                                              repo: repo,
                                                              cid: chat.id,
                                                              mid: m.id,
                                                              following:
                                                                  following,
                                                              enabled: enabled,
                                                            ),
                                                          if (followers
                                                              .isNotEmpty)
                                                            Text(
                                                              '${followers.length} bạn cũng thắc mắc',
                                                              style: theme
                                                                  .textTheme
                                                                  .bodySmall
                                                                  ?.copyWith(
                                                                    fontSize:
                                                                        12,
                                                                    color: colors
                                                                        .onSurfaceVariant,
                                                                  ),
                                                            ),
                                                        ],
                                                      ),
                                                    ),
                                                  if (canMarkAnswer)
                                                    Padding(
                                                      padding: subIndent.add(
                                                        const EdgeInsets.only(
                                                          top: 5,
                                                        ),
                                                      ),
                                                      child: _QuestionPillButton(
                                                        icon:
                                                            PhosphorIconsRegular
                                                                .checkCircle,
                                                        label:
                                                            'Chốt làm đáp án',
                                                        onTap: () => perform(() async {
                                                          await repo.write(
                                                            'interactions/${chat.id}/${replyParent.id}/answer',
                                                            m.id,
                                                          );
                                                          if (mounted) {
                                                            messageFeedback(
                                                              'Đã chốt đáp án. Có thể mở Thẻ tự ôn.',
                                                            );
                                                          }
                                                        }),
                                                      ),
                                                    ),
                                                  if (!m.recalled &&
                                                      reactions.values
                                                          .whereType<String>()
                                                          .isNotEmpty)
                                                    Padding(
                                                      padding: subIndent.add(
                                                        const EdgeInsets.only(
                                                          top: 4,
                                                        ),
                                                      ),
                                                      child: Wrap(
                                                        spacing: 4,
                                                        runSpacing: 4,
                                                        crossAxisAlignment:
                                                            WrapCrossAlignment
                                                                .center,
                                                        children: [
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
                                                value: timeLabel(
                                                  m.createdAt,
                                                  full: true,
                                                ),
                                                child: _MessageActions(
                                                  key: m.id == focusedMessage
                                                      ? focusRow
                                                      : ValueKey(m.id),
                                                  own: own,
                                                  alignStart: false,
                                                  expanded:
                                                      activeActionMessage ==
                                                      m.id,
                                                  textSelectionActive:
                                                      activeTextSelectionMessage ==
                                                      m.id,
                                                  onToggleExpanded: () => setState(() {
                                                    activeTextSelectionMessage =
                                                        null;
                                                    activeActionMessage =
                                                        activeActionMessage ==
                                                            m.id
                                                        ? null
                                                        : m.id;
                                                  }),
                                                  onSelectText: canSelectText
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
                                                      reactions[repo.uid] ==
                                                              emoji
                                                          ? null
                                                          : emoji,
                                                    ),
                                                  ),
                                                  myReaction:
                                                      reactions[repo.uid]
                                                          as String?,
                                                  onCopy: () => perform(
                                                    () => messageAction(
                                                      'copy',
                                                      m,
                                                      false,
                                                      false,
                                                      null,
                                                    ),
                                                  ),
                                                  onMenu: () => openMessageMenu(
                                                    m,
                                                    info,
                                                    target,
                                                    olderTarget,
                                                    canSelectText,
                                                  ),
                                                  selection: selecting
                                                      ? Checkbox(
                                                          semanticLabel:
                                                              'Chọn tin nhắn ${m.content}',
                                                          value:
                                                              selectedMessages
                                                                  .containsKey(
                                                                    m.id,
                                                                  ),
                                                          onChanged:
                                                              (
                                                                checked,
                                                              ) => setState(() {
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
                                              final before =
                                                  eventRows[i] ??
                                                  const <
                                                    ChatTimelineActivity
                                                  >[];
                                              final after =
                                                  i == timeline.length - 1
                                                  ? eventRows[timeline
                                                            .length] ??
                                                        const <
                                                          ChatTimelineActivity
                                                        >[]
                                                  : const <
                                                      ChatTimelineActivity
                                                    >[];
                                              Widget withEvents(
                                                Widget child,
                                              ) => Column(
                                                key: ValueKey(m.id),
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.stretch,
                                                children: [
                                                  ...before.map(activityTile),
                                                  child,
                                                  ...after.map(activityTile),
                                                ],
                                              );
                                              if (!showDateDivider) {
                                                return before.isEmpty &&
                                                        after.isEmpty
                                                    ? rowWidget
                                                    : withEvents(rowWidget);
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
                                              return withEvents(
                                                Column(
                                                  key: ValueKey('day_${m.id}'),
                                                  mainAxisSize:
                                                      MainAxisSize.min,
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment
                                                          .stretch,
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
                                                                horizontal: 11,
                                                                vertical: 4,
                                                              ),
                                                          decoration: BoxDecoration(
                                                            color: headerBg
                                                                .withValues(
                                                                  alpha: 0.92,
                                                                ),
                                                            borderRadius:
                                                                BorderRadius.circular(
                                                                  999,
                                                                ),
                                                            border: Border.all(
                                                              color: colors
                                                                  .outlineVariant
                                                                  .withValues(
                                                                    alpha: 0.75,
                                                                  ),
                                                            ),
                                                          ),
                                                          child: Text(
                                                            dayLabel,
                                                            style: theme
                                                                .textTheme
                                                                .labelSmall
                                                                ?.copyWith(
                                                                  fontSize:
                                                                      11.5,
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
                                                ),
                                              );
                                            }),
                                          ),
                                          if (!searching &&
                                              (unreadCount > 0 ||
                                                  history != null ||
                                                  focused))
                                            Positioned(
                                              bottom: 10,
                                              right: 12,
                                              child: Material(
                                                color: headerBg,
                                                shape: StadiumBorder(
                                                  side: BorderSide(
                                                    color:
                                                        colors.outlineVariant,
                                                  ),
                                                ),
                                                elevation: 2,
                                                clipBehavior: Clip.antiAlias,
                                                child: InkWell(
                                                  onTap: jump,
                                                  child: Padding(
                                                    padding:
                                                        const EdgeInsets.symmetric(
                                                          horizontal: 12,
                                                          vertical: 8,
                                                        ),
                                                    child: Row(
                                                      mainAxisSize:
                                                          MainAxisSize.min,
                                                      children: [
                                                        Icon(
                                                          PhosphorIconsRegular
                                                              .arrowDown,
                                                          size: 16,
                                                          color: colors.primary,
                                                        ),
                                                        const SizedBox(
                                                          width: 6,
                                                        ),
                                                        Text(
                                                          !searching &&
                                                                  unreadCount >
                                                                      0
                                                              ? unreadLabel
                                                              : 'Về cuối chat',
                                                          style: theme
                                                              .textTheme
                                                              .labelMedium
                                                              ?.copyWith(
                                                                color: colors
                                                                    .primary,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w600,
                                                              ),
                                                        ),
                                                      ],
                                                    ),
                                                  ),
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
                            Container(
                              padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
                              decoration: BoxDecoration(
                                color: headerBg,
                                border: Border(
                                  top: BorderSide(color: colors.outlineVariant),
                                ),
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 3,
                                    height: 34,
                                    decoration: BoxDecoration(
                                      color: colors.primary,
                                      borderRadius: BorderRadius.circular(2),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Row(
                                          children: [
                                            Icon(
                                              replying == null
                                                  ? PhosphorIconsRegular
                                                        .question
                                                  : PhosphorIconsRegular.quotes,
                                              size: 14,
                                              color: colors.primary,
                                            ),
                                            const SizedBox(width: 5),
                                            Text(
                                              replying == null
                                                  ? 'Đặt câu hỏi cho sổ đáp án'
                                                  : chat.type == ChatType.group
                                                  ? 'Trả lời'
                                                  : 'Trả lời tin nhắn',
                                              style: theme.textTheme.labelSmall
                                                  ?.copyWith(
                                                    color: colors.primary,
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                            ),
                                            if (chat.type == ChatType.group &&
                                                replying != null) ...[
                                              const SizedBox(width: 5),
                                              Flexible(
                                                child: replyMention(replying!),
                                              ),
                                            ],
                                          ],
                                        ),
                                        if (replying != null)
                                          Text(
                                            draftAnchor != null
                                                ? anchorPrompt(
                                                    replying!,
                                                    draftAnchor!,
                                                  )
                                                : replying!.content,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: theme.textTheme.bodySmall
                                                ?.copyWith(
                                                  color:
                                                      colors.onSurfaceVariant,
                                                ),
                                          ),
                                      ],
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: 'Bỏ trích dẫn hoặc câu hỏi',
                                    icon: const Icon(
                                      PhosphorIconsRegular.x,
                                      size: 18,
                                    ),
                                    onPressed: () => setState(() {
                                      replying = null;
                                      draftAnchor = null;
                                      question = false;
                                    }),
                                  ),
                                ],
                              ),
                            ),
                          if (error != null)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                              child: Text(
                                error!,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: colors.error,
                                ),
                              ),
                            ),
                          if (selectedMessages.isNotEmpty)
                            selectionControls(enabled)
                          else if (chat.type == ChatType.direct &&
                              !isFriend &&
                              !cached &&
                              !s.hasError &&
                              data != null)
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.fromLTRB(
                                16,
                                12,
                                16,
                                12,
                              ),
                              decoration: BoxDecoration(
                                color: headerBg,
                                border: Border(
                                  top: BorderSide(
                                    color: colors.outlineVariant.withValues(
                                      alpha: 0.85,
                                    ),
                                  ),
                                ),
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    PhosphorIconsRegular.userMinus,
                                    size: 18,
                                    color: colors.onSurfaceVariant,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      contactState == 'sent'
                                          ? 'Đã gửi lời mời kết bạn. Chờ đối phương đồng ý để tiếp tục nhắn tin.'
                                          : contactState == 'received'
                                          ? 'Đối phương đã gửi lời mời kết bạn. Chấp nhận để tiếp tục nhắn tin.'
                                          : 'Hai bạn không còn là bạn bè. Kết bạn lại để tiếp tục nhắn tin.',
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                            color: colors.onSurfaceVariant,
                                          ),
                                    ),
                                  ),
                                  if (contactState == 'received' &&
                                      chat.peerUid != null) ...[
                                    const SizedBox(width: 10),
                                    FilledButton.tonal(
                                      onPressed: () => perform(
                                        () => repo.updateContact(
                                          chat.peerUid!,
                                          'friends',
                                          'friends',
                                        ),
                                      ),
                                      child: const Text('Chấp nhận'),
                                    ),
                                  ] else if (contactState != 'sent' &&
                                      chat.peerUid != null) ...[
                                    const SizedBox(width: 10),
                                    FilledButton.tonal(
                                      onPressed: () => perform(
                                        () => repo.updateContact(
                                          chat.peerUid!,
                                          'sent',
                                          'received',
                                        ),
                                      ),
                                      child: const Text('Kết bạn'),
                                    ),
                                  ],
                                ],
                              ),
                            )
                          else ...[
                            if (speechListening || speechProcessing)
                              speechStatusBar(colors),
                            Container(
                              padding: const EdgeInsets.fromLTRB(8, 8, 10, 9),
                              decoration: BoxDecoration(
                                color: headerBg,
                                border: Border(
                                  top: BorderSide(
                                    color: colors.outlineVariant.withValues(
                                      alpha: 0.85,
                                    ),
                                  ),
                                ),
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  IconButton(
                                    tooltip: 'Thêm vào tin nhắn',
                                    onPressed: enabled
                                        ? openAttachmentTools
                                        : null,
                                    color: colors.primary,
                                    icon: const Icon(
                                      PhosphorIconsRegular.plusCircle,
                                      size: 24,
                                    ),
                                  ),
                                  Expanded(
                                    child: composerField(
                                      data != null && !s.hasError,
                                      enabled,
                                      cached,
                                    ),
                                  ),
                                  const SizedBox(width: 2),
                                  speechMicButton(
                                    data != null && !s.hasError && !sending,
                                    colors,
                                  ),
                                  ValueListenableBuilder(
                                    valueListenable: input,
                                    builder: (_, value, _) {
                                      final canSend =
                                          enabled &&
                                          value.text.trim().isNotEmpty;
                                      return canSend || sending
                                          ? IconButton.filled(
                                              tooltip: 'Gửi tin nhắn',
                                              style: IconButton.styleFrom(
                                                minimumSize: const Size(42, 42),
                                                backgroundColor: colors.primary,
                                                foregroundColor:
                                                    colors.onPrimary,
                                              ),
                                              onPressed: canSend ? send : null,
                                              icon: sending
                                                  ? const SizedBox.square(
                                                      dimension: 18,
                                                      child:
                                                          CircularProgressIndicator(
                                                            strokeWidth: 2,
                                                          ),
                                                    )
                                                  : const Icon(
                                                      PhosphorIconsFill
                                                          .paperPlaneRight,
                                                      size: 19,
                                                    ),
                                            )
                                          : IconButton(
                                              tooltip: 'Gửi tin nhắn',
                                              onPressed: null,
                                              icon: Icon(
                                                PhosphorIconsRegular
                                                    .paperPlaneRight,
                                                size: 21,
                                                color: colors.onSurfaceVariant
                                                    .withValues(alpha: 0.45),
                                              ),
                                            );
                                    },
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      );
                    }

                    if (cached || s.hasError || data == null) {
                      return thread(const []);
                    }
                    return ChatActivity(
                      key: ValueKey(chat.id),
                      repo: repo,
                      cid: chat.id,
                      clearedAt: prefs['clearedAt'] as int? ?? 0,
                      builder: thread,
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
    return PopScope(
      canPop: activeTextSelectionMessage == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && activeTextSelectionMessage != null) {
          setState(() => activeTextSelectionMessage = null);
        }
      },
      child: scaffold,
    );
  }
}

class _ChatCanvas extends StatelessWidget {
  const _ChatCanvas({required this.wallpaper, required this.child});

  final Uint8List? wallpaper;
  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      if (wallpaper case final photo?)
        Positioned.fill(child: ChatWallpaperImage(photo)),
      SafeArea(child: child),
    ],
  );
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
    this.firstInGroup = true,
    this.showTime = true,
    this.showDivider = false,
    this.replyHeader,
    this.mediaContent,
    this.onOpenAttachment,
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
  final bool own, showAuthor, isGroup, firstInGroup, showTime, showDivider;
  final Widget? replyHeader;
  final Widget? mediaContent;
  final VoidCallback? onOpenAttachment;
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
        _buildBubble(context, (constraints.maxWidth * 0.78).clamp(0.0, 520.0)),
  );

  Widget _buildBubble(BuildContext context, double maxBubbleWidth) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final isImage = message.kind == 'image' && mediaContent != null;
    final isSticker = message.kind == 'sticker' && !message.recalled;
    final isFile = message.kind == 'file' && !message.recalled;
    final isEmojiOnlySticker =
        isSticker &&
        message.content.runes.length <= 4 &&
        !RegExp(r'[A-Za-z0-9\u00C0-\u1EF9]').hasMatch(message.content);
    final media = isImage || isSticker || isFile;
    final textHighlight = highlighted && !media;
    final outgoing = own && !message.recalled && !highlighted && !media;
    final foreground = outgoing
        ? colors.onSurface
        : textHighlight
        ? colors.onTertiaryContainer
        : colors.onSurface;
    final baseStyle = message.recalled
        ? theme.textTheme.bodyMedium?.copyWith(
            fontStyle: FontStyle.italic,
            fontSize: 13.5,
            color: colors.onSurfaceVariant,
          )
        : isEmojiOnlySticker
        ? theme.textTheme.headlineLarge?.copyWith(fontSize: 32, height: 1.1)
        : isSticker
        ? theme.textTheme.titleMedium?.copyWith(
            fontSize: 15.5,
            fontWeight: FontWeight.w600,
            color: colors.onSurface,
          )
        : theme.textTheme.bodyLarge?.copyWith(
            fontSize: 15,
            height: 1.38,
            color: foreground,
          );

    final radius = own
        ? BorderRadius.only(
            topLeft: const Radius.circular(18),
            bottomLeft: const Radius.circular(18),
            topRight: Radius.circular(firstInGroup ? 18 : 6),
            bottomRight: Radius.circular(showTime ? 18 : 6),
          )
        : BorderRadius.only(
            topRight: const Radius.circular(18),
            bottomRight: const Radius.circular(18),
            topLeft: Radius.circular(firstInGroup ? 18 : 6),
            bottomLeft: Radius.circular(showTime ? 18 : 6),
          );

    final timeColor = outgoing || textHighlight
        ? foreground.withValues(alpha: 0.78)
        : colors.onSurfaceVariant;
    final d = DateTime.fromMillisecondsSinceEpoch(message.createdAt);
    final hm =
        '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
    final timeWidget = Text(
      hm,
      style: theme.textTheme.labelSmall?.copyWith(
        fontSize: 10.5,
        color: isImage ? Colors.white : timeColor,
      ),
    );

    final shortInline =
        showTime &&
        !message.recalled &&
        !media &&
        replyHeader == null &&
        marks.isEmpty &&
        !message.content.contains('\n') &&
        message.content.length <= 20;

    final fileBody = isFile
        ? InkWell(
            onTap: onOpenAttachment,
            borderRadius: BorderRadius.circular(14),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                AppIconBadge(
                  icon: PhosphorIconsRegular.fileText,
                  size: 38,
                  iconSize: 20,
                  radius: 10,
                  backgroundColor: colors.primaryContainer,
                  foregroundColor: colors.primary,
                ),
                const SizedBox(width: 10),
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        message.content,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (onOpenAttachment != null) ...[
                            Icon(
                              PhosphorIconsRegular.downloadSimple,
                              size: 13,
                              color: colors.primary,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              'Tải tệp',
                              style: theme.textTheme.labelSmall?.copyWith(
                                fontSize: 11.5,
                                color: colors.primary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                          if (onOpenAttachment != null && showTime)
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 5,
                              ),
                              child: Text(
                                '·',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                            ),
                          if (showTime) timeWidget,
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          )
        : null;

    final bubbleColor = isEmojiOnlySticker
        ? Colors.transparent
        : textHighlight
        ? colors.tertiaryContainer
        : message.recalled
        ? (isDark ? colors.surfaceContainer : colors.surfaceContainerLowest)
        : outgoing
        ? Color.alphaBlend(
            colors.primary.withValues(alpha: isDark ? 0.18 : 0.11),
            colors.surface,
          )
        : (isDark ? colors.surfaceContainerLow : colors.surfaceContainerLowest);

    final bubbleBorder = isEmojiOnlySticker
        ? null
        : textHighlight
        ? Border.all(color: colors.tertiary, width: 1.5)
        : outgoing
        ? Border.all(color: colors.primary)
        : Border.all(
            color: colors.outlineVariant.withValues(alpha: isDark ? 0.8 : 0.7),
          );

    final bubbleSurface = ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxBubbleWidth),
      child: Container(
        padding: isImage
            ? const EdgeInsets.all(3)
            : isEmojiOnlySticker
            ? const EdgeInsets.symmetric(horizontal: 6, vertical: 4)
            : isFile
            ? const EdgeInsets.fromLTRB(10, 10, 12, 10)
            : const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
        decoration: BoxDecoration(
          color: bubbleColor,
          borderRadius: isEmojiOnlySticker
              ? BorderRadius.circular(14)
              : isImage
              ? BorderRadius.circular(16)
              : radius,
          border: bubbleBorder,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (replyHeader != null) ...[
              replyHeader!,
              const SizedBox(height: 6),
            ],
            if (isImage)
              Stack(
                children: [
                  mediaContent!,
                  if (showTime)
                    Positioned(
                      right: 6,
                      bottom: 6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.55),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: timeWidget,
                      ),
                    ),
                ],
              )
            else if (fileBody != null)
              fileBody
            else if (shortInline)
              Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Flexible(
                    child: _QuestionText(
                      message.content,
                      style: baseStyle,
                      marks: message.recalled ? const [] : marks,
                      searchTerm: searchTerm,
                      onAsk: onAsk,
                      selectable: textSelectionEnabled && !message.recalled,
                      selectAllOnEntry: true,
                      onExitSelection: onExitTextSelection,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 1),
                    child: timeWidget,
                  ),
                ],
              )
            else ...[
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
              if (showTime) ...[const SizedBox(height: 3), timeWidget],
            ],
          ],
        ),
      ),
    );

    if (own) {
      return Padding(
        padding: EdgeInsets.fromLTRB(
          12,
          firstInGroup ? 8 : 2,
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
                      fontSize: 12,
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
          firstInGroup ? 8 : 2,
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
        firstInGroup ? 8 : 2,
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

class _QuestionPillButton extends StatelessWidget {
  const _QuestionPillButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final bg = theme.brightness == Brightness.dark
        ? colors.surfaceContainerLow
        : colors.surfaceContainerLowest;
    return Material(
      color: bg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(999),
        side: BorderSide(color: colors.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 14, color: colors.primary),
              const SizedBox(width: 5),
              Text(
                label,
                style: theme.textTheme.labelSmall?.copyWith(
                  fontSize: 12,
                  color: colors.primary,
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

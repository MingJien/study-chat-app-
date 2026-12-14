import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../core/navigation/app_route_args.dart';
import '../core/update/app_updater.dart';
import '../core/update/update_dialog.dart';
import '../features/auth_contacts/auth_contacts.dart';
import '../features/realtime_chat/data/cache_factory.dart';
import '../features/realtime_chat/data/chat_cache.dart';
import '../features/realtime_chat/data/chat_repository.dart';
import '../features/realtime_chat/data/chat_rest.dart';
import '../features/realtime_chat/domain/chat.dart';
import '../features/realtime_chat/domain/chat_reminder.dart';
import '../features/realtime_chat/presentation/chat_links.dart';
import '../features/realtime_chat/presentation/chat_widgets.dart';
import '../features/study_community/study_community.dart';
import 'app_router.dart';
import 'app_session_controller.dart';
import 'app_theme.dart';
import 'chat_push.dart';
import 'shared_preferences_theme_mode_store.dart';

class StudyChatApp extends StatefulWidget {
  const StudyChatApp({
    super.key,
    this.auth,
    this.db,
    this.endpoint,
    this.repository,
    this.themeController,
    this.sessionController,
  });

  final FirebaseAuth? auth;
  final FirebaseDatabase? db;
  final Uri? endpoint;
  final RoomRepository? repository;
  final ThemeController? themeController;
  final AppSessionController? sessionController;

  @override
  State<StudyChatApp> createState() => _StudyChatAppState();
}

class _StudyChatAppState extends State<StudyChatApp> {
  final _previewNavigatorKey = GlobalKey<NavigatorState>();
  final _liveNavigatorKey = GlobalKey<NavigatorState>();
  late final RoomRepository _previewRepository;
  late final bool _ownsPreviewRepository;
  late final ThemeController _themeController;
  late final bool _ownsThemeController;
  late final AppSessionController _sessionController;
  late final bool _ownsSessionController;
  late final AppRouter _previewRouter;
  AuthContactsRepository? _authContactsRepository;
  AppUpdater? _updater;
  bool _didCheckUpdateOnLaunch = false;
  bool _emailServiceAvailable = false;
  String? _lastAuthUid;

  bool get _isLiveFirebase =>
      widget.auth != null && widget.db != null && widget.endpoint != null;

  @override
  void initState() {
    super.initState();
    _ownsThemeController = widget.themeController == null;
    _themeController =
        widget.themeController ??
        ThemeController(store: SharedPreferencesThemeModeStore());
    _themeController.load();

    _ownsPreviewRepository = widget.repository == null && !_isLiveFirebase;
    _previewRepository = widget.repository ?? createPreviewRoomRepository();

    _ownsSessionController = widget.sessionController == null;
    _sessionController =
        widget.sessionController ??
        AppSessionController(initialUserId: tv3PreviewUserId);
    _lastAuthUid = _sessionController.currentUserId;
    _sessionController.addListener(_handlePreviewSessionChanged);

    _previewRouter = AppRouter(
      repository: _previewRepository,
      themeController: _themeController,
      sessionController: _sessionController,
    );
    if (_isLiveFirebase) {
      const url = String.fromEnvironment('TV1_EMAIL_API_URL');
      final uri = Uri.tryParse(url);
      const emulator = bool.fromEnvironment(
        'FIREBASE_EMULATOR',
        defaultValue: true,
      );
      final local =
          uri != null &&
          const {'localhost', '127.0.0.1', '10.0.2.2'}.contains(uri.host);
      final emailGateway =
          uri != null &&
              (uri.scheme == 'https' ||
                  (emulator && local && uri.scheme == 'http'))
          ? HttpAccountEmailGateway(
              baseUrl: uri,
              idTokenProvider: () async => widget.auth!.currentUser == null
                  ? null
                  : await widget.auth!.currentUser!.getIdToken(),
              allowInsecureLocal: emulator && local,
            )
          : null;
      _emailServiceAvailable = emailGateway != null;
      if (emailGateway != null && widget.auth!.currentUser == null) {
        unawaited(emailGateway.warmUp());
      }
      _authContactsRepository = AuthContactsRepository(
        FirebaseIdentityGateway(widget.auth!),
        FirebaseStudentStore(widget.db!),
        SqliteContactsCache(factory: chatDatabaseFactory),
        emailGateway: emailGateway,
      );
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
        WidgetsBinding.instance.addPostFrameCallback(
          (_) => _checkForUpdateOnLaunch(),
        );
      }
    }
  }

  Future<void> _checkForUpdateOnLaunch() async {
    if (_didCheckUpdateOnLaunch) return;
    _didCheckUpdateOnLaunch = true;
    final updater = _updater ??= AppUpdater();
    final result = await updater.checkForUpdate();
    if (!mounted || result.status != UpdateCheckStatus.updateAvailable) return;
    final update = result.update;
    final navContext = _liveNavigatorKey.currentContext;
    if (update == null || navContext == null || !navContext.mounted) return;
    await showAppUpdateDialog(
      navContext,
      updater: updater,
      update: update,
      currentVersion: result.currentVersion,
    );
  }

  void _handlePreviewSessionChanged() {
    final currentUid = _sessionController.currentUserId;
    if (_lastAuthUid != currentUid) {
      _lastAuthUid = currentUid;
      if (!_sessionController.isAuthenticated) {
        _previewNavigatorKey.currentState?.pushNamedAndRemoveUntil(
          AppRoutes.login,
          (route) => false,
        );
      }
    }
  }

  @override
  void dispose() {
    _sessionController.removeListener(_handlePreviewSessionChanged);
    if (_ownsSessionController) {
      _sessionController.dispose();
    }
    if (_ownsPreviewRepository) {
      _previewRepository.dispose();
    }
    if (_ownsThemeController) {
      _themeController.dispose();
    }
    final authContacts = _authContactsRepository;
    if (authContacts != null) {
      unawaited(authContacts.dispose());
    }
    _updater?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final auth = widget.auth;
    final db = widget.db;
    final endpoint = widget.endpoint;

    return ListenableBuilder(
      listenable: _themeController,
      builder: (context, child) {
        if (auth != null && db != null && endpoint != null) {
          return MaterialApp(
            title: 'Study Chat',
            debugShowCheckedModeBanner: false,
            navigatorKey: _liveNavigatorKey,
            theme: AppTheme.light,
            darkTheme: AppTheme.dark,
            themeMode: _themeController.themeMode,
            builder: (context, child) =>
                kIsWeb &&
                    const bool.fromEnvironment(
                      'FIREBASE_EMULATOR',
                      defaultValue: true,
                    )
                ? ColoredBox(
                    color: Theme.of(context).colorScheme.surface,
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 32),
                      child: child,
                    ),
                  )
                : child!,
            home: AuthContactsGate(
              api: _authContactsRepository!,
              signedOutBuilder: (_) => Tv1SignedOutNavigator(
                api: _authContactsRepository!,
                emailServiceAvailable: _emailServiceAvailable,
              ),
              signedInBuilder: (_, identity) => _FirebaseAuthenticatedSession(
                key: ValueKey(identity.uid),
                uid: identity.uid,
                auth: auth,
                db: db,
                endpoint: endpoint,
                themeController: _themeController,
                authContacts: _authContactsRepository!,
              ),
            ),
          );
        }

        return MaterialApp(
          title: 'Study Chat',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light,
          darkTheme: AppTheme.dark,
          themeMode: _themeController.themeMode,
          navigatorKey: _previewNavigatorKey,
          initialRoute: _sessionController.isAuthenticated
              ? AppRoutes.home
              : AppRoutes.login,
          onGenerateRoute: _previewRouter.onGenerateRoute,
        );
      },
    );
  }
}

/// A separate route stack that is removed whenever the auth gate signs in.
class Tv1SignedOutNavigator extends StatelessWidget {
  const Tv1SignedOutNavigator({
    super.key,
    required this.api,
    this.emailServiceAvailable = true,
  });

  final AuthContactsApi api;
  final bool emailServiceAvailable;

  @override
  Widget build(BuildContext context) => Navigator(
    key: const ValueKey('tv1-signed-out'),
    onGenerateRoute: (settings) => MaterialPageRoute<void>(
      settings: settings,
      builder: (context) => switch (settings.name) {
        AppRoutes.register => RegisterScreen(
          api: api,
          onLogin: () => Navigator.of(context).pop(),
        ),
        '/email-otp' => EmailOtpScreen(api: api),
        '/forgot-password' => ForgotPasswordScreen(api: api),
        _ => LoginScreen(
          api: api,
          onRegister: () => Navigator.of(context).pushNamed(AppRoutes.register),
          emailServiceAvailable: emailServiceAvailable,
          onOtpLogin: emailServiceAvailable
              ? () => Navigator.of(context).pushNamed('/email-otp')
              : null,
          onForgotPassword: emailServiceAvailable
              ? () => Navigator.of(context).pushNamed('/forgot-password')
              : null,
        ),
      },
    ),
  );
}

class _FirebaseAuthenticatedSession extends StatefulWidget {
  const _FirebaseAuthenticatedSession({
    super.key,
    required this.uid,
    required this.auth,
    required this.db,
    required this.endpoint,
    required this.themeController,
    required this.authContacts,
  });

  final String uid;
  final FirebaseAuth auth;
  final FirebaseDatabase db;
  final Uri endpoint;
  final ThemeController themeController;
  final AuthContactsApi authContacts;

  @override
  State<_FirebaseAuthenticatedSession> createState() =>
      _FirebaseAuthenticatedSessionState();
}

class _FirebaseAuthenticatedSessionState
    extends State<_FirebaseAuthenticatedSession> {
  static const _roomLinks = MethodChannel(
    'vn.classroom.study_chat_app/room_link',
  );
  bool get _onAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  final _navigator = GlobalKey<NavigatorState>();
  ChatPush? _push;
  late final ChatRepository _chatRepository = ChatRepository(
    widget.uid,
    widget.auth,
    widget.db,
    ChatCache(chatDatabaseFactory),
    ChatRest(widget.auth, widget.endpoint, http.Client()),
  );
  late final RoomRepository _roomRepository = RoomRepository(
    remoteGateway: FirebaseDatabaseRoomGateway(widget.db),
    activeUserId: widget.uid,
  );
  final Map<String, ChatSummary> _knownSummaries = {};
  late final StreamSubscription<Object> _errorsSub;
  late final StreamSubscription<List<ChatSummary>> _summariesSub;
  late final StreamSubscription<List<ChatReminder>> _reminderSubscription;
  late final AppLifecycleListener _reminderLifecycle;
  final _reminderPrefs = SharedPreferencesAsync();
  final _deliveredReminders = <String>{};
  List<ChatReminder> _reminders = const [];
  Timer? _nextReminder;
  bool _reminderPrefsReady = false;

  String get _reminderKey => 'study-chat-reminders-seen/${widget.uid}';

  @override
  void initState() {
    super.initState();
    if (_onAndroid) {
      _roomLinks.setMethodCallHandler((call) async {
        if (call.method == 'inviteAvailable') await _openPendingInvite();
      });
      WidgetsBinding.instance.addPostFrameCallback((_) => _openPendingInvite());
    }
    if (ChatPush.available) {
      final push = _push = ChatPush(widget.db, widget.uid, _openPush);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(push.start());
      });
    }
    _errorsSub = _chatRepository.errors.listen((error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(readableError(error))));
      }
    });
    _summariesSub = _chatRepository.watchConversations(widget.uid).listen((
      rows,
    ) {
      _knownSummaries
        ..clear()
        ..addEntries(rows.map((r) => MapEntry(r.id, r)));
    }, onError: (Object _) {});
    _reminderLifecycle = AppLifecycleListener(onResume: _checkReminders);
    _reminderSubscription = _chatRepository.watchReminders().listen((rows) {
      _reminders = rows;
      _checkReminders();
    }, onError: (Object _) {});
    unawaited(_loadReminderPrefs());
  }

  Future<void> _openPendingInvite() async {
    if (!mounted) return;
    try {
      final value = await _roomLinks.invokeMethod<String>('takeInvite');
      if (value == null || !mounted) return;
      const site = String.fromEnvironment('STUDY_CHAT_WEB_URL');
      final cid = chatRoomLink(value, Uri.base, site);
      if (cid != null) {
        _openPush(cid, true);
        return;
      }
      final uid = chatProfileLink(value, Uri.base, site);
      if (uid != null) {
        unawaited(
          _navigator.currentState?.pushNamed<void>(
            AppRoutes.profile,
            arguments: ProfileRouteArgs(uid: uid),
          ),
        );
      }
    } on MissingPluginException {
      // Alternate Android hosts can omit the room-link channel.
    }
  }

  void _openPush(String cid, bool roomInvite, {String? messageId}) {
    final nav = _navigator.currentState;
    if (nav == null || !mounted) return;
    if (roomInvite) {
      unawaited(nav.pushNamed<void>('/join-room', arguments: cid));
      return;
    }
    unawaited(
      nav.pushNamed<void>(
        AppRoutes.chat,
        arguments: ChatRouteArgs.existing(
          conversationId: cid,
          messageId: messageId,
          type: cid.startsWith('dm_')
              ? ChatRouteType.direct
              : ChatRouteType.group,
        ),
      ),
    );
  }

  Future<void> _loadReminderPrefs() async {
    try {
      _deliveredReminders.addAll(
        await _reminderPrefs.getStringList(_reminderKey) ?? const [],
      );
    } catch (_) {
      // An unavailable local store still permits reminders in this session.
    }
    if (!mounted) return;
    _reminderPrefsReady = true;
    _checkReminders();
  }

  void _checkReminders() {
    _nextReminder?.cancel();
    if (!mounted ||
        !_reminderPrefsReady ||
        WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
      return;
    }
    final now = DateTime.now().millisecondsSinceEpoch;
    final due = <String>[];
    int? next;
    for (final reminder in _reminders) {
      final (previous, upcoming) = reminder.surrounding(now);
      if (upcoming != null && (next == null || upcoming < next)) {
        next = upcoming;
      }
      if (previous == null ||
          now - previous > const Duration(minutes: 10).inMilliseconds) {
        continue;
      }
      if (_deliveredReminders.add('${reminder.id}/$previous')) {
        due.add(reminder.text);
      }
    }
    if (next != null) {
      _nextReminder = Timer(
        Duration(milliseconds: (next - now).clamp(1, 86400000)),
        _checkReminders,
      );
    }
    if (due.isEmpty) return;
    while (_deliveredReminders.length > 100) {
      _deliveredReminders.remove(_deliveredReminders.first);
    }
    unawaited(
      _reminderPrefs
          .setStringList(_reminderKey, _deliveredReminders.toList())
          .catchError((Object _) {}),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_chatRepository.active) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            due.length == 1
                ? 'Nhắc hẹn · ${due.first}'
                : '${due.length} nhắc hẹn đến giờ · ${due.first}',
          ),
          duration: const Duration(seconds: 8),
        ),
      );
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  Future<void>? _signOutFuture;

  Future<void> _signOut() => _signOutFuture ??= _performSignOut();

  Future<void> _performSignOut() async {
    _roomRepository.setActiveUser(null);
    try {
      await _push?.signOut();
      await _chatRepository.close();
    } finally {
      await widget.authContacts.signOut();
    }
  }

  @override
  void dispose() {
    _push?.close();
    if (_onAndroid) _roomLinks.setMethodCallHandler(null);
    _summariesSub.cancel();
    _errorsSub.cancel();
    _reminderSubscription.cancel();
    _reminderLifecycle.dispose();
    _nextReminder?.cancel();
    _roomRepository.dispose();
    unawaited(_chatRepository.close().catchError((_) {}));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final router = AppRouter(
      repository: _roomRepository,
      themeController: widget.themeController,
      chatRepository: _chatRepository,
      currentUserIdOverride: widget.uid,
      onSignOut: _signOut,
      authContacts: widget.authContacts,
      knownSummariesLookup: () =>
          Map<String, ChatSummary>.unmodifiable(_knownSummaries),
    );
    return MemberAvatarPhotoScope(
      watchPhoto: (uid) => _chatRepository
          .value('profilePhotos/$uid')
          .map((value) => value is String ? value : null),
      watchRoomPhoto: (roomId) => _chatRepository
          .value('roomPhotos/$roomId')
          .map((value) => value is String ? value : null),
      child: NavigatorPopHandler<Object?>(
        onPopWithResult: (result) => _navigator.currentState?.maybePop(result),
        child: Navigator(
          key: _navigator,
          onGenerateRoute: router.onGenerateRoute,
        ),
      ),
    );
  }
}

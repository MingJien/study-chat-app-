import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../core/navigation/app_route_args.dart';
import '../features/realtime_chat/data/cache_factory.dart';
import '../features/realtime_chat/data/chat_cache.dart';
import '../features/realtime_chat/data/chat_repository.dart';
import '../features/realtime_chat/data/chat_rest.dart';
import '../features/realtime_chat/domain/chat.dart';
import '../features/realtime_chat/domain/chat_reminder.dart';
import '../features/realtime_chat/presentation/chat_widgets.dart';
import '../features/study_community/study_community.dart';
import 'app_router.dart';
import 'app_session_controller.dart';
import 'app_theme.dart';
import 'session_form.dart';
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
  late final RoomRepository _previewRepository;
  late final bool _ownsPreviewRepository;
  late final ThemeController _themeController;
  late final bool _ownsThemeController;
  late final AppSessionController _sessionController;
  late final bool _ownsSessionController;
  late final AppRouter _previewRouter;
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
            home: StreamBuilder<User?>(
              stream: auth.authStateChanges(),
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Scaffold(
                    body: StatePanel(readableError(snapshot.error)),
                  );
                }
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Scaffold(
                    body: Center(child: CircularProgressIndicator()),
                  );
                }
                final user = snapshot.data == null ? null : auth.currentUser;
                if (user == null) {
                  return SessionForm(auth, db);
                }
                if ((user.displayName ?? '').isEmpty) {
                  return SessionForm(
                    auth,
                    db,
                    key: ValueKey(user.uid),
                    user: user,
                    onProfile: () => setState(() {}),
                  );
                }
                return _FirebaseAuthenticatedSession(
                  key: ValueKey(user.uid),
                  uid: user.uid,
                  auth: auth,
                  db: db,
                  endpoint: endpoint,
                  themeController: _themeController,
                );
              },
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

class _FirebaseAuthenticatedSession extends StatefulWidget {
  const _FirebaseAuthenticatedSession({
    super.key,
    required this.uid,
    required this.auth,
    required this.db,
    required this.endpoint,
    required this.themeController,
  });

  final String uid;
  final FirebaseAuth auth;
  final FirebaseDatabase db;
  final Uri endpoint;
  final ThemeController themeController;

  @override
  State<_FirebaseAuthenticatedSession> createState() =>
      _FirebaseAuthenticatedSessionState();
}

class _FirebaseAuthenticatedSessionState
    extends State<_FirebaseAuthenticatedSession> {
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

  Future<void> _signOut() async {
    _roomRepository.setActiveUser(null);
    try {
      await _chatRepository.close();
    } finally {
      await widget.auth.signOut();
    }
  }

  @override
  void dispose() {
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
      knownSummariesLookup: () =>
          Map<String, ChatSummary>.unmodifiable(_knownSummaries),
    );
    return Navigator(onGenerateRoute: router.onGenerateRoute);
  }
}

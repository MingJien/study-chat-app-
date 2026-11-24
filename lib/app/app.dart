import 'package:flutter/material.dart';

import '../core/navigation/app_route_args.dart';
import '../features/study_community/study_community.dart';
import 'app_router.dart';
import 'app_session_controller.dart';
import 'app_theme.dart';
import 'shared_preferences_theme_mode_store.dart';

class StudyChatApp extends StatefulWidget {
  const StudyChatApp({
    super.key,
    this.repository,
    this.themeController,
    this.sessionController,
  });

  final RoomRepository? repository;
  final ThemeController? themeController;
  final AppSessionController? sessionController;

  @override
  State<StudyChatApp> createState() => _StudyChatAppState();
}

class _StudyChatAppState extends State<StudyChatApp> {
  final _navigatorKey = GlobalKey<NavigatorState>();

  late final RoomRepository _repository;
  late final bool _ownsRepository;
  late final ThemeController _themeController;
  late final bool _ownsThemeController;
  late final AppSessionController _sessionController;
  late final bool _ownsSessionController;
  late bool _wasAuthenticated;

  @override
  void initState() {
    super.initState();
    _ownsRepository = widget.repository == null;
    _repository = widget.repository ?? createPreviewRoomRepository();

    _ownsThemeController = widget.themeController == null;
    _themeController =
        widget.themeController ??
        ThemeController(store: SharedPreferencesThemeModeStore());
    if (_ownsThemeController || !_themeController.isLoaded) {
      _themeController.load();
    }

    _ownsSessionController = widget.sessionController == null;
    _sessionController =
        widget.sessionController ??
        AppSessionController(initialUserId: tv3PreviewUserId);
    _wasAuthenticated = _sessionController.isAuthenticated;
    _sessionController.addListener(_onSessionChanged);
  }

  void _onSessionChanged() {
    final isAuthenticated = _sessionController.isAuthenticated;
    if (_wasAuthenticated && !isAuthenticated) {
      _navigatorKey.currentState?.pushNamedAndRemoveUntil(
        AppRoutes.login,
        (route) => false,
      );
    }
    _wasAuthenticated = isAuthenticated;
  }

  @override
  void dispose() {
    _sessionController.removeListener(_onSessionChanged);
    if (_ownsSessionController) _sessionController.dispose();
    if (_ownsThemeController) _themeController.dispose();
    if (_ownsRepository) _repository.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _themeController,
      builder: (context, child) {
        return MaterialApp(
          title: 'Study Chat',
          debugShowCheckedModeBanner: false,
          navigatorKey: _navigatorKey,
          theme: AppTheme.light,
          darkTheme: AppTheme.dark,
          themeMode: _themeController.themeMode,
          initialRoute: AppRoutes.root,
          onGenerateRoute: (settings) => AppRouter.onGenerateRoute(
            settings,
            repository: _repository,
            themeController: _themeController,
            sessionController: _sessionController,
          ),
        );
      },
    );
  }
}

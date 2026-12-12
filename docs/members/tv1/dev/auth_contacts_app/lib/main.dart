import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/material.dart';
import 'features/auth_contacts/auth_contacts.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    final api = await createDevRepository();
    runApp(DevApp(api: api));
  } catch (_) {
    runApp(
      MaterialApp(
        home: Scaffold(
          body: SafeArea(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.settings_outlined, size: 52),
                    const SizedBox(height: 20),
                    const Text(
                      'Kết nối Firebase để bắt đầu',
                      style: TextStyle(fontSize: 24),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Bộ chạy TV1 chưa được cấu hình. Xem README module để chạy với Firebase Emulator hoặc Firebase của nhóm.',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 20),
                    FilledButton(onPressed: main, child: const Text('Thử lại')),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

Future<AuthContactsRepository> createDevRepository() async {
  const emulator = bool.fromEnvironment('USE_EMULATORS');
  const project = String.fromEnvironment(
    'FIREBASE_PROJECT_ID',
    defaultValue: 'demo-auth-contacts',
  );
  const apiKey = String.fromEnvironment('FIREBASE_API_KEY');
  const appId = String.fromEnvironment('FIREBASE_APP_ID');
  const dbUrl = String.fromEnvironment('FIREBASE_DATABASE_URL');
  const host = String.fromEnvironment(
    'EMULATOR_HOST',
    defaultValue: '10.0.2.2',
  );
  if (!emulator && (apiKey.isEmpty || appId.isEmpty || dbUrl.isEmpty)) {
    throw StateError('Firebase configuration is required.');
  }
  await Firebase.initializeApp(
    options: FirebaseOptions(
      apiKey: emulator ? 'AIzaSyDemoAuthContactsEmulatorOnly1234567' : apiKey,
      appId: emulator ? '1:1234567890:android:1234567890abcdef' : appId,
      messagingSenderId: const String.fromEnvironment(
        'FIREBASE_SENDER_ID',
        defaultValue: '1234567890',
      ),
      projectId: project,
      databaseURL: emulator
          ? 'http://$host:9000?ns=$project-default-rtdb'
          : dbUrl,
    ),
  );
  final auth = FirebaseAuth.instance;
  final database = devDatabase();
  if (emulator) {
    await auth.useAuthEmulator(host, 9099);
  }
  return AuthContactsRepository(
    FirebaseIdentityGateway(auth),
    FirebaseStudentStore(database),
    SqliteContactsCache(),
    emailGateway: HttpAccountEmailGateway(
      baseUrl: Uri.parse(
        const String.fromEnvironment(
              'ACCOUNT_EMAIL_BASE_URL',
              defaultValue: '',
            ).isEmpty
            ? (emulator
                  ? 'http://$host:8787'
                  : 'https://configure-email-backend.invalid')
            : const String.fromEnvironment('ACCOUNT_EMAIL_BASE_URL'),
      ),
      idTokenProvider: () async => auth.currentUser?.getIdToken(),
      allowInsecureLocal: emulator,
    ),
  );
}

FirebaseDatabase devDatabase() => FirebaseDatabase.instanceFor(
  app: Firebase.app(),
  databaseURL: Firebase.app().options.databaseURL,
);

// Development runner only. The real shell/router/theme belong to TV3.
class DevApp extends StatelessWidget {
  const DevApp({super.key, required this.api});
  final AuthContactsApi api;
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'Classmate · TV1',
    theme: _theme(Brightness.light),
    darkTheme: _theme(Brightness.dark),
    home: AuthContactsGate(
      api: api,
      signedOutBuilder: (_) => _SignedOut(api: api),
      signedInBuilder: (_, user) =>
          _DevShell(key: ValueKey(user.uid), api: api),
    ),
  );
  ThemeData _theme(Brightness brightness) => ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: ColorScheme.fromSeed(
      seedColor: const Color(0xff1453a5),
      brightness: brightness,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide.none,
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
    ),
    appBarTheme: const AppBarTheme(centerTitle: false),
  );
}

class _SignedOut extends StatefulWidget {
  const _SignedOut({required this.api});
  final AuthContactsApi api;
  @override
  State<_SignedOut> createState() => _SignedOutState();
}

class _SignedOutState extends State<_SignedOut> {
  final _navigator = GlobalKey<NavigatorState>();
  void _open(Widget page) => _navigator.currentState!.push(
    MaterialPageRoute<void>(builder: (_) => page),
  );
  @override
  Widget build(BuildContext context) => NavigatorPopHandler<void>(
    onPopWithResult: (_) => _navigator.currentState?.maybePop(),
    child: Navigator(
      key: _navigator,
      onGenerateRoute: (_) => MaterialPageRoute<void>(
        builder: (_) => LoginScreen(
          api: widget.api,
          onRegister: () => _open(
            RegisterScreen(
              api: widget.api,
              onLogin: () =>
                  _navigator.currentState!.popUntil((route) => route.isFirst),
            ),
          ),
          onOtpLogin: () => _open(EmailOtpScreen(api: widget.api)),
          onForgotPassword: () => _open(ForgotPasswordScreen(api: widget.api)),
        ),
      ),
    ),
  );
}

class _DevShell extends StatefulWidget {
  const _DevShell({super.key, required this.api});
  final AuthContactsApi api;
  @override
  State<_DevShell> createState() => _DevShellState();
}

class _DevShellState extends State<_DevShell> {
  int index = 0;
  final _navigator = GlobalKey<NavigatorState>();
  void _profile(String uid) => _navigator.currentState!.push(
    MaterialPageRoute<void>(
      builder: (_) => ProfileScreen(
        api: widget.api,
        uid: uid,
        onMessage: (peerUid) async {
          ScaffoldMessenger.of(_navigator.currentContext!).showSnackBar(
            SnackBar(
              content: Text(
                'Đã chuyển peerUid=$peerUid. Ghép callback TV2 để mở chat.',
              ),
            ),
          );
        },
      ),
    ),
  );
  void _search() => _navigator.currentState!.push(
    MaterialPageRoute<void>(
      builder: (_) =>
          SearchStudentsScreen(api: widget.api, onOpenProfile: _profile),
    ),
  );
  Widget _page(int value) => value == 0
      ? ContactsScreen(
          api: widget.api,
          onOpenProfile: _profile,
          onSearch: _search,
        )
      : ProfileScreen(api: widget.api, uid: widget.api.currentUser!.uid);
  @override
  Widget build(BuildContext context) => Scaffold(
    body: NavigatorPopHandler<void>(
      onPopWithResult: (_) => _navigator.currentState?.maybePop(),
      child: Navigator(
        key: _navigator,
        onGenerateRoute: (_) =>
            MaterialPageRoute<void>(builder: (_) => _page(index)),
      ),
    ),
    bottomNavigationBar: NavigationBar(
      selectedIndex: index,
      onDestinationSelected: (value) {
        final navigator = _navigator.currentState!;
        if (value == index) {
          navigator.popUntil((route) => route.isFirst);
          return;
        }
        setState(() {
          index = value;
        });
        navigator.pushAndRemoveUntil(
          PageRouteBuilder<void>(
            pageBuilder: (_, _, _) => _page(value),
            transitionDuration: Duration.zero,
            reverseTransitionDuration: Duration.zero,
          ),
          (_) => false,
        );
      },
      destinations: const [
        NavigationDestination(
          icon: Icon(Icons.people_outline),
          selectedIcon: Icon(Icons.people),
          label: 'Bạn học',
        ),
        NavigationDestination(
          icon: Icon(Icons.person_outline),
          selectedIcon: Icon(Icons.person),
          label: 'Cá nhân',
        ),
      ],
    ),
  );
}

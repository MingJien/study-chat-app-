import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:study_chat_app/features/auth_contacts/auth_contacts.dart';

import 'enhancements_test.dart'
    show SecurityIdentity, FakeEmail, PreferenceCache;
import 'support/fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await (FontLoader(
      'MaterialIcons',
    )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
    if (Platform.isWindows) {
      final loader = FontLoader('Roboto');
      for (final name in ['segoeui.ttf', 'segoeuib.ttf']) {
        loader.addFont(
          File('C:/Windows/Fonts/$name')
              .readAsBytes()
              .then(ByteData.sublistView),
        );
      }
      await loader.load();
    }
  });
  late SecurityIdentity auth;
  late FakeStore store;
  late PreferenceCache cache;
  late FakeEmail mail;
  late AuthContactsRepository api;
  setUp(() async {
    auth = SecurityIdentity(alice);
    store = FakeStore()..links['A'] = {'B'};
    cache = PreferenceCache();
    mail = FakeEmail();
    api = AuthContactsRepository(auth, store, cache, emailGateway: mail);
    await tick();
  });
  tearDown(() async {
    await api.dispose();
    await auth.events.close();
    await store.connected.close();
    await store.changed.close();
    await store.profileEvents.close();
  });
  Widget wrap(
    Widget child, {
    Brightness brightness = Brightness.light,
    double scale = 1,
  }) => MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      useMaterial3: true,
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
      ),
    ),
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context)
          .copyWith(textScaler: TextScaler.linear(scale)),
      child: child!,
    ),
    home: child,
  );
  Map<String, Widget Function()> screens() => {
    'login_upgraded': () => LoginScreen(
      api: api,
      onRegister: () {},
      onOtpLogin: () {},
      onForgotPassword: () {},
    ),
    'email_otp': () => EmailOtpScreen(api: api),
    'forgot_password': () => ForgotPasswordScreen(api: api),
    'account_security': () => AccountSecurityScreen(api: api),
    'change_password': () => ChangePasswordScreen(api: api),
    'contacts_upgraded': () =>
        ContactsScreen(api: api, onOpenProfile: (_) {}, onSearch: () {}),
    'contact_notes': () => ProfileScreen(api: api, uid: 'B'),
    'profile_qr': () => const ProfileQrScreen(profile: aliceProfile),
    'scan_qr': () => ScanProfileScreen(
      onFound: (_) {},
      scannerBuilder: (_) => const ColoredBox(
        color: Color(0xffdbe8df),
        child: Center(child: Icon(Icons.qr_code_scanner, size: 80)),
      ),
    ),
  };
  void widgetCase(String title, WidgetTesterCallback action) =>
      testWidgets(title, (tester) async {
        addTearDown(() async {
          await tester.pumpWidget(const SizedBox());
          await tester.pumpAndSettle();
        });
        await action(tester);
      });
  for (final size in [
    const Size(320, 568),
    const Size(844, 390),
    const Size(1024, 768),
  ]) {
    for (final brightness in Brightness.values) {
      for (final name in [
        'login_upgraded',
        'email_otp',
        'forgot_password',
        'account_security',
        'change_password',
        'contacts_upgraded',
        'contact_notes',
        'profile_qr',
        'scan_qr',
      ]) {
        widgetCase(
          '$name ${size.width}x${size.height} ${brightness.name} 150%',
          (tester) async {
            await tester.binding.setSurfaceSize(size);
            addTearDown(() => tester.binding.setSurfaceSize(null));
            await tester.pumpWidget(
              wrap(screens()[name]!(), brightness: brightness, scale: 1.5),
            );
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
            expect(find.byType(Scrollable), findsWidgets);
            await tester.drag(
              find.byType(Scrollable).first,
              const Offset(0, -1200),
            );
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
          },
        );
      }
    }
  }
  widgetCase('OTP email, numeric validation, bad code and switch email', (
    tester,
  ) async {
    await tester.pumpWidget(wrap(EmailOtpScreen(api: api)));
    await tester.enterText(find.byType(TextField).first, 'alice@test.edu');
    await tester.tap(find.text('Gửi mã đăng nhập'));
    await tester.pumpAndSettle();
    expect(mail.requestedEmail, 'alice@test.edu');
    expect(find.textContaining('Gửi lại mã sau'), findsOneWidget);
    await tester.tap(find.text('Xác nhận và đăng nhập'));
    await tester.pumpAndSettle();
    expect(find.text('Vui lòng nhập đủ 6 chữ số.'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, '999999');
    await tester.ensureVisible(find.text('Xác nhận và đăng nhập'));
    await tester.tap(find.text('Xác nhận và đăng nhập'));
    await tester.pumpAndSettle();
    expect(find.text('Mã sai hoặc hết hạn.'), findsOneWidget);
    await tester.ensureVisible(find.text('Dùng email khác'));
    await tester.tap(find.text('Dùng email khác'));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);
  });
  widgetCase(
    'Forgot password sends link and blocks repeat taps during cooldown',
    (tester) async {
      await tester.pumpWidget(wrap(ForgotPasswordScreen(api: api)));
      await tester.enterText(find.byType(TextField), 'alice@test.edu');
      await tester.tap(find.text('Gửi liên kết đặt lại mật khẩu'));
      await tester.pumpAndSettle();
      expect(mail.requestedEmail, 'alice@test.edu');
      expect(find.text('Kiểm tra email của bạn'), findsOneWidget);
      final screenScrollable = find
          .descendant(
            of: find.descendant(
              of: find.byType(ForgotPasswordScreen),
              matching: find.byType(ListView),
            ),
            matching: find.byType(Scrollable),
          )
          .first;
      final cooldownLabel = find.textContaining('Gửi lại sau');
      await tester.scrollUntilVisible(
        cooldownLabel,
        200,
        scrollable: screenScrollable,
      );
      await tester.ensureVisible(cooldownLabel);
      await tester.pump();
      expect(cooldownLabel, findsOneWidget);
      final cooldownButton = tester.widget<FilledButton>(
        find.ancestor(of: cooldownLabel, matching: find.byType(FilledButton)),
      );
      expect(cooldownButton.onPressed, isNull);
      mail.requestedEmail = null;
      await tester.tap(cooldownLabel);
      await tester.pump();
      expect(mail.requestedEmail, isNull);
      await tester.scrollUntilVisible(
        find.byType(TextField),
        -200,
        scrollable: screenScrollable,
      );
      await tester.ensureVisible(find.byType(TextField));
      await tester.pump();
      expect(find.byType(TextField), findsOneWidget);
    },
  );
  widgetCase('Change password validates confirmation then updates', (
    tester,
  ) async {
    await tester.pumpWidget(wrap(ChangePasswordScreen(api: api)));
    await tester.enterText(
      find.byType(TextFormField).at(0),
      'Initial1-password',
    );
    await tester.enterText(find.byType(TextFormField).at(1), 'New1-password');
    await tester.enterText(find.byType(TextFormField).at(2), 'different');
    await tester.tap(find.text('Lưu mật khẩu mới'));
    await tester.pumpAndSettle();
    expect(find.text('Mật khẩu xác nhận chưa khớp.'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).at(2), 'New1-password');
    await tester.tap(find.text('Lưu mật khẩu mới'));
    await tester.pumpAndSettle();
    expect(auth.password, 'New1-password');
    expect(find.text('Đã đổi mật khẩu'), findsOneWidget);
  });
  widgetCase('Email verification request and refresh status', (tester) async {
    await tester.pumpWidget(wrap(AccountSecurityScreen(api: api)));
    await tester.tap(find.text('Gửi liên kết xác minh email'));
    await tester.pumpAndSettle();
    expect(mail.verificationRequests, 1);
    await tester.tap(find.text('Tôi đã xác minh · Kiểm tra lại'));
    await tester.pumpAndSettle();
    expect(find.text('Email đã xác minh'), findsOneWidget);
  });
  widgetCase('Favorites, accent-insensitive search and class filter compose', (
    tester,
  ) async {
    store.profiles['B'] = const StudentProfile(
      uid: 'B',
      email: 'bob@test.edu',
      displayName: 'Đặng Thị Bình',
      className: 'CNTT K23',
    );
    store.publicProfiles['B'] = const StudentProfile(
      uid: 'B',
      email: '',
      displayName: 'Đặng Thị Bình',
      className: 'CNTT K23',
    );
    await tester.pumpWidget(
      wrap(ContactsScreen(api: api, onOpenProfile: (_) {}, onSearch: () {})),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'dang thi binh');
    await tester.pumpAndSettle();
    expect(find.text('Đặng Thị Bình'), findsOneWidget);
    await tester.tap(find.byType(FilterChip));
    await tester.pumpAndSettle();
    expect(find.text('Chưa tìm thấy bạn học'), findsOneWidget);
    await api.saveContactPreference('B', favorite: true);
    await tester.pumpAndSettle();
    expect(find.text('Đặng Thị Bình'), findsOneWidget);
    await tester.tap(find.byType(DropdownButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text(bobProfile.className).last);
    await tester.pumpAndSettle();
    expect(find.text('Đặng Thị Bình'), findsOneWidget);
  });
  widgetCase('Private note dialog saves locally for current owner', (
    tester,
  ) async {
    await api.getContacts('A');
    await tester.pumpWidget(
      wrap(
        Scaffold(
          body: SingleChildScrollView(
            child: ContactPreferencePanel(api: api, contactUid: 'B'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Thêm ghi chú riêng'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Hẹn học nhóm thứ Sáu');
    await tester.tap(find.text('Lưu ghi chú'));
    await tester.pumpAndSettle();
    expect(
      (await api.getContactPreferences())['B']!.note,
      'Hẹn học nhóm thứ Sáu',
    );
    expect(find.text('Hẹn học nhóm thứ Sáu'), findsOneWidget);
    expect(store.profiles['B']!.bio, bobProfile.bio);
  });
  widgetCase('QR action opens scanner and returns scanned profile UID', (
    tester,
  ) async {
    final found = <String>[];
    await tester.pumpWidget(
      wrap(
        Scaffold(
          appBar: AppBar(actions: [ProfileQrScanButton(onFound: found.add)]),
        ),
      ),
    );
    expect(find.byTooltip('Quét QR bạn học'), findsOneWidget);
    await tester.tap(find.byTooltip('Quét QR bạn học'));
    await tester.pumpAndSettle();
    expect(find.byType(ScanProfileScreen), findsOneWidget);
    tester
        .widget<ScanProfileScreen>(find.byType(ScanProfileScreen))
        .onFound('B');
    await tester.pumpAndSettle();
    expect(found, ['B']);
    expect(find.byType(ScanProfileScreen), findsNothing);
  });
  widgetCase('QR action back does not open a profile', (tester) async {
    final found = <String>[];
    await tester.pumpWidget(
      wrap(
        Scaffold(
          appBar: AppBar(actions: [ProfileQrScanButton(onFound: found.add)]),
        ),
      ),
    );
    await tester.tap(find.byTooltip('Quét QR bạn học'));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(found, isEmpty);
  });
  widgetCase('Scanner rejects external URL and accepts UID only once', (
    tester,
  ) async {
    final found = <String>[];
    late ValueChanged<String> detect;
    await tester.pumpWidget(
      wrap(
        ScanProfileScreen(
          onFound: found.add,
          scannerBuilder: (callback) {
            detect = callback;
            return const SizedBox();
          },
        ),
      ),
    );
    detect('https://evil.test');
    await tester.pumpAndSettle();
    expect(found, isEmpty);
    detect(ProfileQrCodec.encode('B'));
    detect(ProfileQrCodec.encode('B'));
    expect(found, ['B']);
  });
  widgetCase('QR image can be retried and prefers a valid student code', (
    tester,
  ) async {
    final found = <String>[];
    var attempts = 0;
    await tester.pumpWidget(
      wrap(
        ScanProfileScreen(
          onFound: found.add,
          scannerBuilder: (_) => const SizedBox.shrink(),
          readImage: () async => ++attempts == 1
              ? []
              : [
                  'https://example.test/',
                  'classroomchat://student/%FF?v=1',
                  ProfileQrCodec.encode('B'),
                ],
        ),
      ),
    );
    final select = find.text('Chọn ảnh QR');
    await tester.ensureVisible(select);
    await tester.tap(select);
    await tester.pumpAndSettle();
    expect(find.text('Không tìm thấy mã QR trong ảnh.'), findsOneWidget);
    expect(found, isEmpty);
    await tester.tap(select);
    await tester.pumpAndSettle();
    expect(found, ['B']);
  });

  widgetCase(
    'other profile hides email and bio while own profile retains them',
    (tester) async {
      store.profiles['B'] = const StudentProfile(
        uid: 'B',
        displayName: 'Bình Trần',
        email: 'secret-b@example.com',
        bio: 'Private bio',
        className: 'CNTT K23',
      );
      await tester.pumpWidget(wrap(ProfileScreen(api: api, uid: 'B')));
      await tester.pumpAndSettle();
      expect(find.text('Bình Trần'), findsOneWidget);
      expect(find.text('CNTT K23'), findsWidgets);
      expect(find.text('Email'), findsNothing);
      expect(find.text('secret-b@example.com'), findsNothing);
      expect(find.text('Private bio'), findsNothing);
      await tester.pumpWidget(wrap(ProfileScreen(api: api, uid: 'A')));
      await tester.pumpAndSettle();
      expect(find.text('alice@test.edu'), findsOneWidget);
      expect(find.text('Cùng học Flutter mỗi ngày.'), findsOneWidget);
    },
  );

  widgetCase('Upgrade screenshot evidence', (tester) async {
    await tester.binding.setSurfaceSize(const Size(430, 932));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    for (final entry in screens().entries) {
      final key = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(key: key, child: wrap(entry.value())),
      );
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        final boundary =
            key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final image = await boundary.toImage(pixelRatio: 1);
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        final file = File('build/ui_evidence/upgrades/${entry.key}.png');
        await file.parent.create(recursive: true);
        await file.writeAsBytes(bytes!.buffer.asUint8List());
        image.dispose();
      });
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    }
  });
}

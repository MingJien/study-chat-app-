import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:study_chat_app/features/study_community/data/home_banner_store.dart';

import 'package:study_chat_app/features/auth_contacts/auth_contacts.dart';
import 'package:study_chat_app/features/auth_contacts/presentation/widgets.dart'
    show StudentAvatar;

import 'support/fakes.dart';

class _PhotoStore extends FakeStore implements AvatarPhotoStore {
  String? photo;

  @override
  Stream<String?> watchAvatarPhoto(String uid) => Stream.value(photo);

  @override
  Future<void> updateProfileWithPhoto(
    StudentProfile profile,
    AvatarPhotoChange change,
  ) async {
    await updateProfile(profile);
    photo = change.pngBase64;
  }
}

class _RegistrationApi extends AuthContactsRepository {
  _RegistrationApi(super.auth, super.store, super.cache);

  String? requestedEmail;
  String? registeredEmail;

  @override
  Future<EmailOtpChallenge> requestRegistrationCode(String email) async {
    requestedEmail = email;
    final now = DateTime.now();
    return EmailOtpChallenge(
      id: 'signup',
      email: email.trim().toLowerCase(),
      expiresAt: now.add(const Duration(minutes: 5)),
      resendAt: now.add(const Duration(minutes: 1)),
    );
  }

  @override
  Future<void> completeRegistration(
    EmailOtpChallenge challenge,
    String code,
    String name,
    String password,
  ) async {
    if (code != '123456') {
      throw const AuthContactsException('invalid-otp', 'Mã xác nhận sai.');
    }
    registeredEmail = challenge.email;
  }
}

void moduleWidgetTest(String name, WidgetTesterCallback callback) {
  testWidgets(name, (tester) async {
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    });
    await callback(tester);
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final icons = FontLoader('MaterialIcons')
      ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await icons.load();
    if (Platform.isWindows) {
      final loader = FontLoader('Roboto');
      for (final name in ['segoeui.ttf', 'segoeuib.ttf']) {
        final font = File('C:/Windows/Fonts/$name');
        if (await font.exists()) {
          loader.addFont(font.readAsBytes().then(ByteData.sublistView));
        }
      }
      await loader.load();
    }
  });
  late FakeIdentity auth;
  late FakeStore store;
  late _RegistrationApi api;
  late MemoryCache cache;
  setUp(() async {
    auth = FakeIdentity(alice);
    store = FakeStore();
    store.links['A'] = {'B'};
    cache = MemoryCache();
    api = _RegistrationApi(auth, store, cache);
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
    'login': () => LoginScreen(api: api, onRegister: () {}),
    'register': () => RegisterScreen(api: api, onLogin: () {}),
    'contacts': () =>
        ContactsScreen(api: api, onOpenProfile: (_) {}, onSearch: () {}),
    'search': () => SearchStudentsScreen(api: api, onOpenProfile: (_) {}),
    'profile': () => ProfileScreen(api: api, uid: 'A'),
    'contact_detail': () =>
        ProfileScreen(api: api, uid: 'B', onMessage: (_) async {}),
    'edit_profile': () => EditProfileScreen(api: api, profile: aliceProfile),
  };

  for (final size in [
    const Size(320, 568),
    const Size(844, 390),
    const Size(1024, 768),
  ]) {
    for (final brightness in Brightness.values) {
      for (final name in [
        'login',
        'register',
        'contacts',
        'search',
        'profile',
        'contact_detail',
        'edit_profile',
      ]) {
        moduleWidgetTest(
          '$name layout ${size.width}x${size.height} ${brightness.name} large text',
          (tester) async {
            await tester.binding.setSurfaceSize(size);
            addTearDown(() => tester.binding.setSurfaceSize(null));
            await tester.pumpWidget(
              wrap(screens()[name]!(), brightness: brightness, scale: 1.5),
            );
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
            // Every screen scrolls vertically rather than clipping content on small devices.
            expect(find.byType(Scrollable), findsWidgets);
          },
        );
      }
    }
  }

  moduleWidgetTest('profile header uses only its own saved background', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    HomeBannerStore.instance.clearMemoryCache();
    addTearDown(HomeBannerStore.instance.clearMemoryCache);
    final image = base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+a1Z8AAAAASUVORK5CYII=',
    );
    await HomeBannerStore.instance.save('A', image);
    await tester.pumpWidget(wrap(ProfileScreen(api: api, uid: 'A')));
    await tester.pumpAndSettle();
    final header = find.byKey(const ValueKey('profile-header'));
    expect(
      find.descendant(
        of: header,
        matching: find.byWidgetPredicate(
          (widget) => widget is Image && widget.image is MemoryImage,
        ),
      ),
      findsOneWidget,
    );
    await tester.pumpWidget(wrap(ProfileScreen(api: api, uid: 'B')));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: header,
        matching: find.byWidgetPredicate(
          (widget) => widget is Image && widget.image is MemoryImage,
        ),
      ),
      findsNothing,
    );
    await HomeBannerStore.instance.save('B', image);
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: header,
        matching: find.byWidgetPredicate(
          (widget) => widget is Image && widget.image is MemoryImage,
        ),
      ),
      findsOneWidget,
    );
  });

  moduleWidgetTest('profile header falls back when saved photo is invalid', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    HomeBannerStore.instance.clearMemoryCache();
    addTearDown(HomeBannerStore.instance.clearMemoryCache);
    await HomeBannerStore.instance.save('A', Uint8List.fromList([0, 1, 2, 3]));
    await tester.pumpWidget(wrap(ProfileScreen(api: api, uid: 'A')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(
      find.byKey(const ValueKey('profile-header-fallback')),
      findsOneWidget,
    );
    expect(find.text(aliceProfile.displayName), findsOneWidget);
  });

  moduleWidgetTest('registration confirmation blocks mismatched password', (
    tester,
  ) async {
    await tester.pumpWidget(wrap(RegisterScreen(api: api, onLogin: () {})));
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Họ và tên'),
      'Nguyễn An',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Email'),
      'an@test.edu',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Mật khẩu'),
      'abc123',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Xác nhận mật khẩu'),
      'different',
    );
    await tester.ensureVisible(find.text('Gửi mã xác nhận'));
    await tester.tap(find.text('Gửi mã xác nhận'));
    await tester.pumpAndSettle();
    expect(find.text('Mật khẩu xác nhận chưa khớp.'), findsOneWidget);
    expect(api.requestedEmail, isNull);
    expect(auth.passwords, isEmpty);
  });

  moduleWidgetTest('registration submits only after entering an email code', (
    tester,
  ) async {
    await tester.pumpWidget(wrap(RegisterScreen(api: api, onLogin: () {})));
    for (final entry in {
      'Họ và tên': 'Nguyễn An',
      'Email': 'an@test.edu',
      'Mật khẩu': 'Secret123',
      'Xác nhận mật khẩu': 'Secret123',
    }.entries) {
      await tester.enterText(
        find.widgetWithText(TextFormField, entry.key),
        entry.value,
      );
    }
    expect(find.text('Tạo tài khoản'), findsNothing);
    final send = find.text('Gửi mã xác nhận');
    await tester.ensureVisible(send);
    await tester.tap(send);
    await tester.pumpAndSettle();
    expect(api.requestedEmail, 'an@test.edu');
    expect(api.registeredEmail, isNull);
    final code = find.widgetWithText(TextFormField, 'Mã xác nhận đăng ký');
    final create = find.text('Tạo tài khoản');
    await tester.enterText(code, '000000');
    await tester.ensureVisible(create);
    await tester.tap(create);
    await tester.pumpAndSettle();
    expect(find.text('Mã xác nhận sai.'), findsOneWidget);
    expect(api.registeredEmail, isNull);
    await tester.enterText(code, '123456');
    await tester.ensureVisible(create);
    await tester.tap(create);
    await tester.pumpAndSettle();
    expect(api.registeredEmail, 'an@test.edu');
  });
  for (final register in [false, true]) {
    moduleWidgetTest('live password feedback (register: $register)', (
      tester,
    ) async {
      await tester.pumpWidget(
        wrap(
          register
              ? RegisterScreen(api: api, onLogin: () {})
              : LoginScreen(api: api, onRegister: () {}),
        ),
      );
      final field = find.widgetWithText(TextFormField, 'Mật khẩu');
      await tester.enterText(field, 'a1');
      await tester.pumpAndSettle();
      expect(find.text('Cần điền thêm 4 ký tự.'), findsOneWidget);
      await tester.enterText(field, '123456');
      await tester.pumpAndSettle();
      expect(find.text('Mật khẩu phải có cả chữ và số.'), findsOneWidget);
      await tester.enterText(field, 'abc123');
      await tester.pumpAndSettle();
      expect(find.text('Mật khẩu phải có cả chữ và số.'), findsNothing);
    });
  }
  moduleWidgetTest('gallery photo is previewed before saving', (tester) async {
    const photo =
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+a1Z8AAAAASUVORK5CYII=';
    final photoStore = _PhotoStore();
    final photoApi = (await tester.runAsync(() async {
      final repository = AuthContactsRepository(
        auth,
        photoStore,
        MemoryCache(),
      );
      await tick();
      return repository;
    }))!;
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        await photoApi.dispose();
        await photoStore.connected.close();
        await photoStore.changed.close();
        await photoStore.profileEvents.close();
      });
    });
    await tester.pumpWidget(
      wrap(
        Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => EditProfileScreen(
                    api: photoApi,
                    profile: aliceProfile,
                    pickPhoto: () async => photo,
                  ),
                ),
              ),
              child: const Text('Mở chỉnh sửa'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Mở chỉnh sửa'));
    await tester.pumpAndSettle();
    final picker = find.byTooltip('Đổi ảnh đại diện');
    final avatar = find.byType(StudentAvatar).first;
    final pickerCenter = tester.getCenter(picker);
    final avatarCenter = tester.getCenter(avatar);
    expect(pickerCenter.dx, greaterThan(avatarCenter.dx));
    expect(pickerCenter.dy, greaterThan(avatarCenter.dy));
    await tester.tap(picker);
    await tester.pumpAndSettle();
    expect(photoStore.photo, isNull);
    expect(
      find.byWidgetPredicate((w) => w is Image && w.image is MemoryImage),
      findsOneWidget,
    );
    final save = find.text('Lưu thay đổi');
    await tester.scrollUntilVisible(
      save,
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(save);
    await tester.pumpAndSettle();
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(photoStore.photo, photo);
    expect(find.text('Mở chỉnh sửa'), findsOneWidget);
  });

  moduleWidgetTest('profile switches streams when its route UID changes', (
    tester,
  ) async {
    await tester.pumpWidget(wrap(ProfileScreen(api: api, uid: bob.uid)));
    await tester.pumpAndSettle();
    expect(find.text(bobProfile.displayName), findsOneWidget);

    await tester.pumpWidget(wrap(ProfileScreen(api: api, uid: alice.uid)));
    await tester.pumpAndSettle();
    expect(find.text(aliceProfile.displayName), findsOneWidget);
    expect(find.text(bobProfile.displayName), findsNothing);
    expect(find.text('Chỉnh sửa hồ sơ'), findsOneWidget);
  });
  moduleWidgetTest('contact detail passes peerUid to TV2 callback', (
    tester,
  ) async {
    String? peer;
    await tester.pumpWidget(
      wrap(
        ProfileScreen(
          api: api,
          uid: 'B',
          onMessage: (uid) async {
            peer = uid;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Nhắn tin'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Nhắn tin'));
    await tester.pumpAndSettle();
    expect(peer, 'B');
  });
  moduleWidgetTest('own profile never offers chat with self', (tester) async {
    await tester.pumpWidget(
      wrap(ProfileScreen(api: api, uid: 'A', onMessage: (_) async {})),
    );
    await tester.pumpAndSettle();
    expect(find.text('Nhắn tin'), findsNothing);
    expect(find.text('Chỉnh sửa hồ sơ'), findsOneWidget);
  });
  moduleWidgetTest('search discards stale results after query is cleared', (
    tester,
  ) async {
    store.pendingSearch = Completer<List<StudentProfile>>();
    await tester.pumpWidget(
      wrap(SearchStudentsScreen(api: api, onOpenProfile: (_) {})),
    );
    await tester.enterText(find.byType(TextField), 'Bình');
    await tester.pump(const Duration(milliseconds: 450));
    await tester.tap(find.byTooltip('Xóa tìm kiếm'));
    await tester.pump();
    store.pendingSearch!.complete([bobProfile]);
    await tester.pumpAndSettle();
    expect(find.text(bobProfile.displayName), findsNothing);
  });
  moduleWidgetTest(
    'keyboard does not overflow register and submit can be scrolled into view',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(360, 640));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpWidget(
        wrap(RegisterScreen(api: api, onLogin: () {}), scale: 1.5),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Gửi mã xác nhận'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Gửi mã xác nhận').hitTestable(), findsOneWidget);
    },
  );
  moduleWidgetTest('offline contacts remain visible with cache label', (
    tester,
  ) async {
    cache.rows['A'] = [const Contact(profile: bobProfile, updatedAt: 1)];
    store.setOnline(false);
    await tester.pump();
    await tester.pumpWidget(
      wrap(ContactsScreen(api: api, onOpenProfile: (_) {}, onSearch: () {})),
    );
    await tester.pumpAndSettle();
    expect(find.text('Dữ liệu đã lưu'), findsOneWidget);
    expect(find.text(bobProfile.displayName), findsOneWidget);
  });
  moduleWidgetTest(
    'Firebase failure appears with retry and cached rows retained',
    (tester) async {
      cache.rows['A'] = [const Contact(profile: bobProfile, updatedAt: 1)];
      store.failContacts = true;
      await tester.pump();
      await tester.pumpWidget(
        wrap(ContactsScreen(api: api, onOpenProfile: (_) {}, onSearch: () {})),
      );
      await tester.pumpAndSettle();
      expect(find.text('Chưa thể đồng bộ'), findsOneWidget);
      expect(find.text('Thử lại'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text(bobProfile.displayName),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(find.text(bobProfile.displayName), findsOneWidget);
    },
  );

  moduleWidgetTest('capture seven TV1 screen evidence images', (tester) async {
    if (!const bool.fromEnvironment('CAPTURE_UI')) return;
    await tester.binding.setSurfaceSize(const Size(412, 892));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    for (final entry in screens().entries) {
      final key = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(key: key, child: wrap(entry.value())),
      );
      await tester.pumpAndSettle();
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      await tester.runAsync(() async {
        final picture = await boundary.toImage(pixelRatio: 1.5);
        final bytes = await picture.toByteData(format: ui.ImageByteFormat.png);
        final file = File('build/ui_evidence/${entry.key}.png');
        await file.parent.create(recursive: true);
        await file.writeAsBytes(bytes!.buffer.asUint8List());
        picture.dispose();
      });
    }
  });
}

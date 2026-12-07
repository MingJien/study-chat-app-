// Real Android plugins + Firebase emulators. UI forms have separate widget tests.
import 'dart:convert';
import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:auth_contacts_dev/main.dart' as runner;
import 'package:auth_contacts_dev/features/auth_contacts/auth_contacts.dart';

import 'support/emulator_mail.dart' show testMail;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'TV1 Android native Auth, profile, contacts, SQLite offline and account isolation',
    (tester) async {
      late AuthContactsRepository api;
      await tester.runAsync(() async {
        debugPrint('TV1 stage: initialize');
        api = await runner.createDevRepository();
        final auth = FirebaseAuth.instance;
        final database = runner.devDatabase();
        await auth.signOut();
        await database.goOnline();
        await api
            .watchConnection()
            .firstWhere((online) => online)
            .timeout(const Duration(seconds: 30));
        final nonce = DateTime.now().microsecondsSinceEpoch;
        final password = 'Tv1-${Random.secure().nextInt(1 << 30)}-Aa!';
        final email = 'tv1-a-$nonce@test.edu';
        final registration = await api.requestRegistrationCode(email);
        final mail = await testMail(email, 'registration');
        final code = mail['code'] as String;
        final wrong = code == '000000' ? '111111' : '000000';
        expect(api.currentUser, isNull);
        await expectLater(
          api.completeRegistration(registration, wrong, 'Nguyễn An', password),
          throwsA(
            isA<AuthContactsException>().having(
              (e) => e.code,
              'code',
              'invalid-otp',
            ),
          ),
        );
        expect(api.currentUser, isNull);
        await api.completeRegistration(
          registration,
          code,
          'Nguyễn An',
          password,
        );
        final a = api.currentUser!;
        expect(a.emailVerified, isTrue);
        expect((await api.getUserProfile(a.uid))!.displayName, 'Nguyễn An');
        debugPrint('TV1 stage: registered and verified after OTP');
        await api.updateOwnProfile(
          const ProfileDraft(
            displayName: 'Nguyễn An TV1',
            avatarId: 'avatar_03',
            className: 'CNTT K23',
            bio: 'Học Flutter',
          ),
        );
        expect(auth.currentUser!.displayName, 'Nguyễn An TV1');
        expect((await api.getUserProfile(a.uid))!.avatarId, 'avatar_03');
        const avatar =
            'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+a1Z8AAAAASUVORK5CYII=';
        await api.updateOwnProfile(
          const ProfileDraft(
            displayName: 'Nguyễn An TV1',
            avatarId: 'avatar_03',
            className: 'CNTT K23',
            bio: 'Học Flutter',
            photoChange: AvatarPhotoChange(avatar),
          ),
        );
        expect(await api.watchAvatarPhoto(a.uid).first, avatar);
        await api.updateOwnProfile(
          const ProfileDraft(
            displayName: 'Nguyễn An TV1',
            avatarId: 'avatar_03',
            className: 'CNTT K23',
            bio: 'Học Flutter',
          ),
        );
        expect(await api.watchAvatarPhoto(a.uid).first, avatar);
        await api.updateOwnProfile(
          const ProfileDraft(
            displayName: 'Nguyễn An TV1',
            avatarId: 'avatar_03',
            className: 'CNTT K23',
            bio: 'Học Flutter',
            photoChange: AvatarPhotoChange(null),
          ),
        );
        expect(await api.watchAvatarPhoto(a.uid).first, isNull);
        debugPrint('TV1 stage: profile updated');
        const host = String.fromEnvironment(
          'EMULATOR_HOST',
          defaultValue: '10.0.2.2',
        );
        final peerEmail = 'tv1-b-$nonce@test.edu';
        final peer = await emulatorRequest(
          Uri.parse(
            'http://$host:9099/identitytoolkit.googleapis.com/v1/accounts:signUp?key=emulator-only',
          ),
          'POST',
          {'email': peerEmail, 'password': password, 'returnSecureToken': true},
        );
        final b = peer['localId'] as String;
        await emulatorRequest(
          Uri.parse(
            'http://$host:9000/profiles/$b.json?ns=demo-auth-contacts-default-rtdb&auth=${peer['idToken']}',
          ),
          'PUT',
          StudentProfile(
            uid: b,
            displayName: 'Trần Bình',
            email: peerEmail,
            avatarId: 'avatar_02',
          ).toMap(),
        );
        expect(
          (await api.searchStudents('Trần Bình')).any((p) => p.uid == b),
          isTrue,
        );
        await api.addContact(b);
        await api.addContact(b);
        expect(
          (await api.getContacts(
            a.uid,
          )).contacts.where((c) => c.profile.uid == b).length,
          1,
        );
        await expectLater(
          database.ref('userContacts/$b').get(),
          throwsA(isA<FirebaseException>()),
        );
        await expectLater(
          database.ref('profiles/$b/displayName').set('Giả mạo'),
          throwsA(isA<FirebaseException>()),
        );
        await expectLater(
          api.addContact(a.uid),
          throwsA(isA<AuthContactsException>()),
        );
        debugPrint('TV1 stage: contacts and permissions verified');
        final contactsReady = Completer<void>();
        final liveContacts = api
            .watchContacts(a.uid)
            .listen(
              (snapshot) {
                if (!snapshot.isCached && !contactsReady.isCompleted) {
                  contactsReady.complete();
                }
              },
              onError: (Object error, StackTrace stack) {
                if (!contactsReady.isCompleted) {
                  contactsReady.completeError(error, stack);
                }
              },
              onDone: () => debugPrint('TV1 stage: live contacts closed'),
            );
        await contactsReady.future.timeout(const Duration(seconds: 15));
        debugPrint('TV1 stage: live contacts ready');
        await emulatorRequest(Uri.parse('http://$host:9098/cycle'), 'POST', {});
        await api
            .watchConnection()
            .firstWhere((online) => !online)
            .timeout(const Duration(seconds: 60));
        final offline = await api.getContacts(a.uid);
        expect(offline.isCached, isTrue);
        expect(offline.contacts.any((c) => c.profile.uid == b), isTrue);
        expect(api.currentUser!.uid, a.uid);
        await expectLater(
          api.removeContact(b),
          throwsA(isA<AuthContactsException>()),
        );
        debugPrint('TV1 stage: SQLite offline verified');
        await api
            .watchConnection()
            .firstWhere((online) => online)
            .timeout(const Duration(seconds: 60));
        await api.removeContact(b);
        expect((await api.getContacts(a.uid)).contacts, isEmpty);
        await api.addContact(b);
        await liveContacts.cancel();
        await api.signOut();
        await expectLater(
          api.signIn(email, 'Incorrect1-password'),
          throwsA(isA<AuthContactsException>()),
        );
        await api.signIn(peerEmail, password);
        expect(api.currentUser!.uid, b);
        expect((await api.getContacts(b)).contacts, isEmpty);
        await expectLater(
          api.getContacts(a.uid),
          throwsA(isA<AuthContactsException>()),
        );
        await api.signOut();
        await api.signIn(email, password);
        expect(
          (await api.getContacts(
            a.uid,
          )).contacts.any((c) => c.profile.uid == b),
          isTrue,
        );
        expect((await api.getUserProfile(a.uid))!.displayName, 'Nguyễn An TV1');
        debugPrint('TV1 stage: A to B to A account isolation verified');
      });
      await tester.pumpWidget(
        MaterialApp(
          home: ContactsScreen(
            api: api,
            onOpenProfile: (_) {},
            onSearch: () {},
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Bạn học'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      await tester.runAsync(() async {
        await api.signOut();
        await api.dispose();
      });
    },
    timeout: const Timeout(Duration(minutes: 3)),
  );
}

Future<Map<String, dynamic>> emulatorRequest(
  Uri url,
  String method,
  Map<String, Object?> body,
) async {
  final client = HttpClient();
  try {
    final request = await client.openUrl(method, url);
    request.headers.contentType = ContentType.json;
    if (url.port == 9098) {
      request.headers.set(
        'authorization',
        'Bearer ${const String.fromEnvironment('TEST_FIXTURE_TOKEN')}',
      );
    }
    request.write(jsonEncode(body));
    final response = await request.close();
    final data =
        jsonDecode(await utf8.decoder.bind(response).join())
            as Map<String, dynamic>;
    expect(response.statusCode, 200);
    return data;
  } finally {
    client.close(force: true);
  }
}

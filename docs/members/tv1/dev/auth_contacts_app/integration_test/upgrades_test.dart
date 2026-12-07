import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:auth_contacts_dev/main.dart' as runner;
import 'package:auth_contacts_dev/features/auth_contacts/auth_contacts.dart';

import 'support/emulator_mail.dart';

Future<void> confirmMail(String link, String action, {String? password}) async {
  final uri = Uri.parse(link);
  await post(uri.resolve('/$action'), {
    'oobCode': uri.queryParameters['oobCode'],
    'newPassword': ?password,
    'confirmPassword': ?password,
  });
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'TV1 upgrades: native OTP, verification, password link, preferences and QR decoder',
    (tester) async {
      late AuthContactsRepository api;
      await tester.runAsync(() async {
        api = await runner.createDevRepository();
        await api.signOut();
        await api
            .watchConnection()
            .firstWhere((value) => value)
            .timeout(const Duration(seconds: 30));
        final nonce = DateTime.now().microsecondsSinceEpoch;
        final password = 'Old-${Random.secure().nextInt(1 << 30)}-aA!';
        final changed = 'Changed-${Random.secure().nextInt(1 << 30)}-aA!';
        final reset = 'Reset-${Random.secure().nextInt(1 << 30)}-aA!';
        final email = 'tv1-upgrade-$nonce@test.edu';
        // Seed a legacy unverified account to test the existing verification link.
        await post(
          Uri.parse(
            'http://$host:9099/identitytoolkit.googleapis.com/v1/accounts:signUp?key=emulator-only',
          ),
          {'email': email, 'password': password, 'returnSecureToken': true},
        );
        await api.signIn(email, password);
        final owner = api.currentUser!.uid;
        await api.requestEmailVerification();
        final verification = await testMail(email, 'verifyEmail');
        await confirmMail(
          verification['link'] as String,
          'email-verification/confirm',
        );
        expect((await api.refreshAccount()).emailVerified, isTrue);
        expect(api.currentUser!.uid, owner);
        debugPrint('TV1 upgrade: email verification passed');
        await expectLater(
          api.changePassword('incorrect-password', changed),
          throwsA(isA<AuthContactsException>()),
        );
        await api.changePassword(password, changed);
        await api.signOut();
        await expectLater(
          api.signIn(email, password),
          throwsA(isA<AuthContactsException>()),
        );
        await api.signIn(email, changed);
        debugPrint('TV1 upgrade: password change passed');
        await api.requestPasswordReset(email);
        final resetMail = await testMail(email, 'resetPassword');
        final client = HttpClient();
        final page = await (await client.getUrl(
          Uri.parse(resetMail['link'] as String),
        )).close();
        final html = await utf8.decoder.bind(page).join();
        client.close(force: true);
        expect(RegExp('type="password"').allMatches(html).length, 2);
        expect(html.contains('name="oldPassword"'), isFalse);
        await confirmMail(
          resetMail['link'] as String,
          'password-reset/confirm',
          password: reset,
        );
        await api.signOut();
        await expectLater(
          api.signIn(email, changed),
          throwsA(isA<AuthContactsException>()),
        );
        await api.signIn(email, reset);
        expect(api.currentUser!.uid, owner);
        debugPrint('TV1 upgrade: password reset link passed');
        await api.signOut();
        final challenge = await api.requestEmailOtp(email);
        final otp = await testMail(email, 'otp');
        final code = otp['code'] as String;
        final wrong = ((int.parse(code) + 1) % 1000000).toString().padLeft(
          6,
          '0',
        );
        await expectLater(
          api.signInWithEmailOtp(challenge, wrong),
          throwsA(isA<AuthContactsException>()),
        );
        await api.signInWithEmailOtp(challenge, code);
        expect(api.currentUser!.uid, owner);
        expect(api.currentUser!.emailVerified, isTrue);
        await expectLater(
          api.signInWithEmailOtp(challenge, code),
          throwsA(isA<AuthContactsException>()),
        );
        debugPrint('TV1 upgrade: OTP same UID and single use passed');
        final peerEmail = 'tv1-peer-$nonce@test.edu';
        final peer = await post(
          Uri.parse(
            'http://$host:9099/identitytoolkit.googleapis.com/v1/accounts:signUp?key=emulator-only',
          ),
          {'email': peerEmail, 'password': password, 'returnSecureToken': true},
        );
        final peerUid = peer['localId'] as String;
        final peerClient = HttpClient();
        final write = await peerClient.putUrl(
          Uri.parse(
            'http://$host:9000/profiles/$peerUid.json?ns=demo-auth-contacts-default-rtdb&auth=${peer['idToken']}',
          ),
        );
        write.headers.contentType = ContentType.json;
        write.write(
          jsonEncode(
            StudentProfile(
              uid: peerUid,
              email: peerEmail,
              displayName: 'Đặng Thị Bình',
              className: 'CNTT K23',
            ).toMap(),
          ),
        );
        final written = await write.close();
        expect(written.statusCode, 200);
        await written.drain();
        peerClient.close(force: true);
        await api.addContact(peerUid);
        await api.saveContactPreference(
          peerUid,
          favorite: true,
          note: 'Bạn cùng nhóm Mobile',
        );
        expect((await api.getContactPreferences())[peerUid]!.favorite, isTrue);
        final ready = Completer<void>();
        final live = api.watchContacts(owner).listen((value) {
          if (!value.isCached && !ready.isCompleted) ready.complete();
        });
        await ready.future.timeout(const Duration(seconds: 15));
        await post(Uri.parse('http://$host:9098/cycle'), {});
        await api
            .watchConnection()
            .firstWhere((value) => !value)
            .timeout(const Duration(seconds: 60));
        await api.saveContactPreference(peerUid, note: 'Ghi chú ngoại tuyến');
        expect(
          (await api.getContactPreferences())[peerUid]!.note,
          'Ghi chú ngoại tuyến',
        );
        await api
            .watchConnection()
            .firstWhere((value) => value)
            .timeout(const Duration(seconds: 60));
        await live.cancel();
        await api.signOut();
        await api.signIn(peerEmail, password);
        expect(await api.getContactPreferences(), isEmpty);
        await api.signOut();
        await api.signIn(email, reset);
        expect(
          (await api.getContactPreferences())[peerUid]!.note,
          'Ghi chú ngoại tuyến',
        );
        debugPrint(
          'TV1 upgrade: SQLite preferences offline and owner isolation passed',
        );
        final link = ProfileQrCodec.encode(peerUid);
        final file = File(
          '${Directory.systemTemp.path}/tv1-profile-$nonce.png',
        );
        final scanner = MobileScannerController(autoStart: false);
        try {
          await file.writeAsBytes(await renderProfileQrPng(link));
          final capture = await scanner.analyzeImage(
            file.path,
            formats: const [BarcodeFormat.qrCode],
          );
          final rawValue = capture?.barcodes.single.rawValue;
          expect(rawValue, link);
          final uid = ProfileQrCodec.decode(rawValue!);
          expect((await api.getUserProfile(uid))?.uid, peerUid);
          debugPrint('TV1 upgrade: shared QR PNG opened the correct profile');
        } finally {
          await scanner.dispose();
          if (await file.exists()) await file.delete();
        }
      });
      expect(tester.takeException(), isNull);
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
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      await tester.runAsync(() async {
        await api.signOut();
        await api.dispose();
      });
    },
    timeout: const Timeout(Duration(minutes: 4)),
  );
}

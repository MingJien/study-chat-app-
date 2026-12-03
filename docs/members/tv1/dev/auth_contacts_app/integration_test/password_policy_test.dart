import 'package:auth_contacts_dev/features/auth_contacts/auth_contacts.dart';
import 'package:auth_contacts_dev/main.dart' as runner;
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'support/emulator_mail.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'Firebase wrong passwords lock the Android login on attempt four',
    (tester) async {
      await tester.runAsync(() async {
        final api = await runner.createDevRepository();
        try {
          await api.signOut();
          await api.watchConnection().firstWhere((online) => online);
          final nonce = DateTime.now().microsecondsSinceEpoch;
          final email = 'tv1-password-$nonce@test.edu';
          const password = 'Đung12';
          await registerTestAccount(
            api,
            'Sinh viên test mật khẩu',
            email,
            password,
          );
          await api.signOut();

          const authErrors = {
            'wrong-password',
            'invalid-credential',
            'invalid-login-credentials',
          };
          for (var i = 0; i < 3; i++) {
            await expectLater(
              api.signIn(email, 'Wrong1'),
              throwsA(
                isA<AuthContactsException>().having(
                  (error) => authErrors.contains(error.code),
                  'Firebase rejected the password',
                  true,
                ),
              ),
            );
          }
          final locked = throwsA(
            isA<AuthContactsException>()
                .having((error) => error.code, 'code', 'password-login-locked')
                .having(
                  (error) => error.message,
                  'message',
                  'Vui lòng thử lại sau 5 phút.',
                ),
          );
          await expectLater(api.signIn(email, 'Wrong1'), locked);
          await expectLater(api.signIn(email, password), locked);
          expect(api.currentUser, isNull);
        } finally {
          await api.dispose();
        }
      });
      expect(tester.takeException(), isNull);
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );
}

import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:study_chat_app/features/auth_contacts/auth_contacts.dart';

void main() {
  test('duplicate OTP requests share one pending challenge', () async {
    final gate = Completer<void>();
    var calls = 0;
    final gateway = HttpAccountEmailGateway(
      baseUrl: Uri.parse('https://account.test'),
      idTokenProvider: () async => null,
      client: MockClient((_) async {
        calls++;
        await gate.future;
        return http.Response(
          '{"challengeId":"id","expiresAt":300000,"resendAt":60000,"serverTime":5000}',
          200,
        );
      }),
    );
    final pending = Future.wait([
      gateway.requestOtp('A@test.edu'),
      gateway.requestOtp(' a@test.edu '),
    ]);
    gate.complete();
    final result = await pending;
    expect(calls, 1);
    expect(result.first, same(result.last));
    gateway.close();
  });
  test(
    'OTP HTTP request excludes passwords/tokens and adjusts server clock skew',
    () async {
      final gateway = HttpAccountEmailGateway(
        baseUrl: Uri.parse('https://account.test/tv1/'),
        idTokenProvider: () async => 'secret-id-token',
        client: MockClient((request) async {
          expect(request.url.path, '/tv1/otp/request');
          expect(request.headers['authorization'], isNull);
          expect(jsonDecode(request.body), {'email': 'a@test.edu'});
          return http.Response(
            jsonEncode({
              'challengeId': 'id',
              'expiresAt': 400000,
              'resendAt': 160000,
              'serverTime': 100000,
            }),
            200,
          );
        }),
      );
      final before = DateTime.now();
      final result = await gateway.requestOtp('a@test.edu');
      expect(
        result.expiresAt.difference(before).inSeconds,
        inInclusiveRange(299, 301),
      );
      expect(
        result.resendAt.difference(before).inSeconds,
        inInclusiveRange(59, 61),
      );
      gateway.close();
    },
  );
  test('authenticated verification uses Bearer token and sends no target UID/email', () async {
    final gateway = HttpAccountEmailGateway(
      baseUrl: Uri.parse('https://account.test'),
      idTokenProvider: () async => 'id-token',
      client: MockClient((request) async {
        expect(request.url.path, '/email-verification/request');
        expect(request.headers['authorization'], 'Bearer id-token');
        expect(jsonDecode(request.body), {});
        return http.Response('{}', 200);
      }),
    );
    await gateway.requestVerification();
    gateway.close();
  });
  test('backend error codes become typed Vietnamese errors', () async {
    final gateway = HttpAccountEmailGateway(
      baseUrl: Uri.parse('https://account.test'),
      idTokenProvider: () async => null,
      client: MockClient(
        (_) async => http.Response(
          '{"code":"rate-limited","message":"Hãy chờ rồi thử lại."}',
          429,
          headers: {'content-type': 'application/json; charset=utf-8'},
        ),
      ),
    );
    await expectLater(
      gateway.requestPasswordReset('a@test.edu'),
      throwsA(
        predicate(
          (e) =>
              e is AuthContactsException &&
              e.code == 'rate-limited' &&
              e.message == 'Hãy chờ rồi thử lại.',
        ),
      ),
    );
    gateway.close();
  });
  test(
    'registration request maps non-JSON 404 to outdated-backend error',
    () async {
      final gateway = HttpAccountEmailGateway(
        baseUrl: Uri.parse('https://account.test'),
        idTokenProvider: () async => null,
        client: MockClient(
          (_) async => http.Response('<html>Not Found</html>', 404),
        ),
      );
      await expectLater(
        gateway.requestRegistrationCode('a@test.edu'),
        throwsA(
          isA<AuthContactsException>().having(
            (error) => error.code,
            'code',
            'registration-backend-outdated',
          ),
        ),
      );
      gateway.close();
    },
  );
  test(
    'non-JSON upstream error is not misreported as connectivity failure',
    () async {
      final gateway = HttpAccountEmailGateway(
        baseUrl: Uri.parse('https://account.test'),
        idTokenProvider: () async => null,
        client: MockClient(
          (_) async => http.Response('<html>Service Unavailable</html>', 503),
        ),
      );
      await expectLater(
        gateway.requestPasswordReset('a@test.edu'),
        throwsA(
          isA<AuthContactsException>().having(
            (error) => error.code,
            'code',
            'email-service-error',
          ),
        ),
      );
      gateway.close();
    },
  );
  test(
    'non-JSON success response is reported as invalid email service response',
    () async {
      final gateway = HttpAccountEmailGateway(
        baseUrl: Uri.parse('https://account.test'),
        idTokenProvider: () async => null,
        client: MockClient(
          (_) async => http.Response('<html>Unexpected</html>', 200),
        ),
      );
      await expectLater(
        gateway.requestPasswordReset('a@test.edu'),
        throwsA(
          isA<AuthContactsException>().having(
            (error) => error.code,
            'code',
            'email-service-error',
          ),
        ),
      );
      gateway.close();
    },
  );
  test(
    'HTTP without explicit development permission is rejected before sending',
    () async {
      var calls = 0;
      final gateway = HttpAccountEmailGateway(
        baseUrl: Uri.parse('http://account.test'),
        idTokenProvider: () async => null,
        client: MockClient((_) async {
          calls++;
          return http.Response('{}', 200);
        }),
      );
      await expectLater(
        gateway.requestPasswordReset('a@test.edu'),
        throwsA(isA<AuthContactsException>()),
      );
      expect(calls, 0);
      gateway.close();
    },
  );
}

import 'dart:convert';
import 'dart:io';

import 'package:auth_contacts_dev/features/auth_contacts/auth_contacts.dart';
import 'package:flutter_test/flutter_test.dart';

const host = String.fromEnvironment('EMULATOR_HOST', defaultValue: '10.0.2.2');
const fixtureToken = String.fromEnvironment('TEST_FIXTURE_TOKEN');

Future<Map<String, dynamic>> post(Uri uri, Map<String, Object?> body) async {
  final client = HttpClient();
  try {
    final request = await client.postUrl(uri);
    request.headers.contentType = ContentType.json;
    if (uri.port == 9098) {
      request.headers.set('authorization', 'Bearer $fixtureToken');
    }
    request.write(jsonEncode(body));
    final response = await request.close();
    final result =
        jsonDecode(await utf8.decoder.bind(response).join())
            as Map<String, dynamic>;
    expect(response.statusCode, 200, reason: result['message']?.toString());
    return result;
  } finally {
    client.close(force: true);
  }
}

Future<Map<String, dynamic>> testMail(String email, String kind) => post(
  Uri.parse('http://$host:9098/test-mail'),
  {'email': email, 'kind': kind},
);

Future<void> registerTestAccount(
  VerifiedRegistrationApi api,
  String name,
  String email,
  String password,
) async {
  final challenge = await api.requestRegistrationCode(email);
  final mail = await testMail(email, 'registration');
  await api.completeRegistration(
    challenge,
    mail['code'] as String,
    name,
    password,
  );
}

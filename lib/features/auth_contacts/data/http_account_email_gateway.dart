import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../domain/enhancements.dart';
import '../domain/models.dart';

class HttpAccountEmailGateway
    implements AccountEmailGateway, RegistrationEmailGateway {
  HttpAccountEmailGateway({
    required this.baseUrl,
    required this.idTokenProvider,
    http.Client? client,
    this.allowInsecureLocal = false,
  }) : _client = client ?? http.Client();
  final Uri baseUrl;
  final Future<String?> Function() idTokenProvider;
  final http.Client _client;
  final bool allowInsecureLocal;
  bool get _validUrl =>
      baseUrl.host.isNotEmpty &&
      (baseUrl.scheme == 'https' ||
          (allowInsecureLocal && baseUrl.scheme == 'http'));

  Uri _uri(String path) => Uri(
    scheme: baseUrl.scheme,
    host: baseUrl.host,
    port: baseUrl.hasPort ? baseUrl.port : null,
    path: '${baseUrl.path.replaceFirst(RegExp(r'/$'), '')}$path',
  );

  // Start a sleeping mail service while the sign-in form is being filled.
  // This GET carries no account data and never blocks login.
  Future<void> warmUp() async {
    if (!_validUrl) return;
    try {
      await _client.get(_uri('/health')).timeout(const Duration(seconds: 70));
    } catch (_) {
      // Only actual mail requests report errors.
    }
  }

  final _pending = <(String, String), Future<EmailOtpChallenge>>{};

  Future<Map<String, dynamic>> _post(
    String path,
    Map<String, Object?> body, {
    bool authenticated = false,
  }) async {
    if (!_validUrl) {
      throw const AuthContactsException(
        'email-not-configured',
        'Dịch vụ email cần địa chỉ HTTPS hợp lệ.',
      );
    }
    try {
      final headers = <String, String>{'content-type': 'application/json'};
      if (authenticated) {
        final token = await idTokenProvider();
        if (token == null) {
          throw const AuthContactsException(
            'unauthenticated',
            'Vui lòng đăng nhập lại.',
          );
        }
        headers['authorization'] = 'Bearer $token';
      }
      final response = await _client
          .post(_uri(path), headers: headers, body: jsonEncode(body))
          .timeout(const Duration(seconds: 75));
      Map<String, dynamic>? data;
      try {
        final decoded = jsonDecode(utf8.decode(response.bodyBytes));
        if (decoded is Map<String, dynamic>) data = decoded;
      } on FormatException {
        // A proxy or an outdated service may return HTML instead of JSON.
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        final code = data?['code'];
        final message = data?['message'];
        throw AuthContactsException(
          code is String && code.isNotEmpty
              ? code
              : response.statusCode == 404
              ? 'not-found'
              : 'email-service-error',
          message is String && message.isNotEmpty
              ? message
              : 'Chưa thể gửi email. Vui lòng thử lại.',
        );
      }
      if (data == null) {
        throw const AuthContactsException(
          'email-service-error',
          'Phản hồi từ dịch vụ email không hợp lệ. Vui lòng thử lại.',
        );
      }
      return data;
    } on AuthContactsException {
      rethrow;
    } on TimeoutException {
      throw const AuthContactsException(
        'network-request-failed',
        'Chưa nhận được xác nhận từ dịch vụ email. Hãy chờ một phút trước khi thử lại.',
      );
    } catch (_) {
      throw const AuthContactsException(
        'network-request-failed',
        'Không thể kết nối dịch vụ email. Vui lòng thử lại.',
      );
    }
  }

  @override
  Future<EmailOtpChallenge> requestOtp(String email) =>
      _requestChallenge('/otp/request', email);

  Future<EmailOtpChallenge> _requestChallenge(String path, String input) {
    final email = input.trim().toLowerCase();
    final key = (path, email);
    return _pending.putIfAbsent(
      key,
      () => _sendChallenge(path, email).whenComplete(() {
        _pending.remove(key);
      }),
    );
  }

  Future<EmailOtpChallenge> _sendChallenge(String path, String email) async {
    final data = await _post(path, {'email': email});
    final serverTime = data['serverTime'] as int;
    final now = DateTime.now().millisecondsSinceEpoch;
    return EmailOtpChallenge(
      id: data['challengeId'] as String,
      email: email,
      expiresAt: DateTime.fromMillisecondsSinceEpoch(
        now + (data['expiresAt'] as int) - serverTime,
      ),
      resendAt: DateTime.fromMillisecondsSinceEpoch(
        now + (data['resendAt'] as int) - serverTime,
      ),
    );
  }

  @override
  Future<EmailOtpChallenge> requestRegistrationCode(String email) async {
    try {
      return await _requestChallenge('/registration/request', email);
    } on AuthContactsException catch (error) {
      if (error.code != 'not-found') rethrow;
      throw const AuthContactsException(
        'registration-backend-outdated',
        'Dịch vụ gửi mã đăng ký chưa được cập nhật. Hãy khởi động lại backend TV1.',
      );
    }
  }

  @override
  Future<String> confirmRegistration(
    EmailOtpChallenge challenge,
    String code,
    String name,
    String password,
  ) async =>
      (await _post('/registration/confirm', {
            'email': challenge.email,
            'challengeId': challenge.id,
            'code': code,
            'name': name,
            'password': password,
          }))['customToken']
          as String;

  @override
  Future<String> verifyOtp(EmailOtpChallenge challenge, String code) async =>
      (await _post('/otp/verify', {
            'email': challenge.email,
            'challengeId': challenge.id,
            'code': code,
          }))['customToken']
          as String;
  @override
  Future<void> requestPasswordReset(String email) async {
    await _post('/password-reset/request', {'email': email});
  }

  @override
  Future<void> requestVerification() async {
    await _post('/email-verification/request', {}, authenticated: true);
  }

  @override
  void close() => _client.close();
}

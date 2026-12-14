import 'dart:async';
import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;

import '../domain/chat.dart';

/// A confirmed Rules rejection means none of an atomic PATCH was applied.
class ChatWriteDenied extends ChatFailure {
  const ChatWriteDenied(super.message);
}

/// REST writes have no offline queue. RTDB streams deliver committed messages.
class ChatRest {
  ChatRest(this.auth, this.endpoint, this.client);
  final FirebaseAuth auth;
  final Uri endpoint;
  final http.Client client;
  Future<void> updateWithActivity(
    String uid,
    Map<String, Object?> changes,
    Map<String, Object> activity,
  ) async {
    try {
      await request(uid, 'PATCH', '', {...changes, ...activity});
    } on ChatWriteDenied {
      // Older servers may lack the optional timeline. Retry the full set
      // of business records, still atomic and checked under the same uid.
      // Never replay an ambiguous timeout or remove membership/index writes.
      await request(uid, 'PATCH', '', changes);
    }
  }

  Future<Object?> request(
    String uid,
    String method,
    String path, [
    Object? body,
  ]) async {
    return _request(uid, method, path, body, refresh: false);
  }

  Future<Object?> _request(
    String uid,
    String method,
    String path,
    Object? body, {
    required bool refresh,
  }) async {
    final user = auth.currentUser;
    if (user == null || user.uid != uid) {
      throw const ChatFailure('Phiên đăng nhập đã thay đổi.');
    }
    final token = await user.getIdToken(refresh);
    if (token == null || auth.currentUser?.uid != uid) {
      throw const ChatFailure('Cần đăng nhập lại.');
    }
    final uri = endpoint.replace(
      pathSegments: '$path.json'.split('/'),
      queryParameters: {...endpoint.queryParameters, 'auth': token},
    );
    final request = http.Request(method, uri);
    if (body != null) {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(body);
    }
    try {
      final result = await client
          .send(request)
          .then(http.Response.fromStream)
          .timeout(const Duration(seconds: 12));
      if (result.statusCode == 401 || result.statusCode == 403) {
        final reason = result.body.toLowerCase();
        if (reason.contains('token') && reason.contains('expired')) {
          if (!refresh) {
            return await _request(uid, method, path, body, refresh: true);
          }
          throw const ChatFailure('Phiên đã hết hạn. Hãy đăng nhập lại.');
        }
        if (method != 'GET' && reason.contains('permission denied')) {
          final target = path.isNotEmpty
              ? path
              : body is Map<String, Object?> && body.isNotEmpty
              ? body.keys.first
              : '';
          throw ChatWriteDenied(switch (target.split('/').first) {
            'rooms' => 'Không lưu được phòng. Kiểm tra quyền chủ phòng và Rules trên máy chủ.',
            'roomVotes' =>
              'Không lưu được phiếu. Kiểm tra hạn bình chọn và quyền tham gia.',
            'roomPolls' when target.endsWith('/closed') => 'Chỉ người tạo, trưởng hoặc phó nhóm được kết thúc bình chọn còn mở.',
            'interactions' when target.endsWith('/pinned') => 'Chưa đổi được ghim. Kiểm tra tin đã thu hồi, quyền thành viên và Rules trên máy chủ.',
            _ => 'Máy chủ từ chối thay đổi. Kiểm tra quyền trong hội thoại và Rules của ứng dụng.',
          });
        }
        throw const ChatFailure(
          'Không truy cập được mục này. Kiểm tra phiên đăng nhập và quyền trong hội thoại.',
        );
      }
      if (result.statusCode != 200) {
        throw const ChatFailure(
          'Firebase chưa xác nhận thao tác. Hãy thử lại.',
        );
      }
      return jsonDecode(utf8.decode(result.bodyBytes));
    } on TimeoutException {
      throw const ChatFailure('Kết nối quá hạn. Có thể thử lại cùng tin nhắn.');
    } on http.ClientException {
      throw const ChatFailure(
        'Mất kết nối tới Firebase. Hãy kiểm tra mạng rồi thử lại.',
      );
    }
  }
}

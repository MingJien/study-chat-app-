import 'dart:math' as math;

enum ChatType { direct, group }

class ChatFailure implements Exception {
  const ChatFailure(this.message);
  final String message;
  @override
  String toString() => message;
}

String directId(String uid, String peerUid) {
  if (uid == peerUid ||
      [uid, peerUid].any(
        (s) => s.isEmpty || RegExp(r'[.#$\[\]/\x00-\x1f\x7f]').hasMatch(s),
      )) {
    throw const ChatFailure('Bạn cần chọn một bạn học khác có UID hợp lệ.');
  }
  final pair = [uid, peerUid]..sort();
  return 'dm_${pair.map((s) => s.replaceAll('%', '%25').replaceAll('|', '%7C')).join('|')}';
}

String validateContent(String value) {
  final text = value.trim();
  if (text.isEmpty || text.length > 500) {
    throw const ChatFailure('Nhập từ 1 đến 500 ký tự cho mỗi tin nhắn.');
  }
  return text;
}

Map<String, dynamic> fields(Object? raw) =>
    raw is Map ? Map<String, dynamic>.from(raw) : {};

class QuestionAnchor {
  const QuestionAnchor.text(int start, int end) : this._('text', start, end);
  const QuestionAnchor.image(int x, int y) : this._('image', x, y);
  const QuestionAnchor._(this.type, this.first, this.second);

  final String type;
  final int first, second;
  bool get isImage => type == 'image';

  Map<String, Object> toJson() => {'type': type, 'a': first, 'b': second};

  static QuestionAnchor? decode(Object? value) {
    final data = fields(value);
    final a = data['a'], b = data['b'];
    if (a is! int || b is! int || a < 0 || b < 0) return null;
    return switch (data['type']) {
      'text' when a < b && b <= 500 => QuestionAnchor.text(a, b),
      'image' when a <= 10000 && b <= 10000 => QuestionAnchor.image(a, b),
      _ => null,
    };
  }

  String? excerpt(String text) =>
      isImage || first < 0 || second > text.length || first >= second
      ? null
      : text.substring(first, second);

  @override
  bool operator ==(Object other) =>
      other is QuestionAnchor &&
      other.type == type &&
      other.first == first &&
      other.second == second;

  @override
  int get hashCode => Object.hash(type, first, second);
}

class ChatReadPoint {
  const ChatReadPoint(this.time, this.id);
  final int time;
  final String id;

  factory ChatReadPoint.message(ChatMessage message) =>
      ChatReadPoint(message.createdAt, message.id);

  static ChatReadPoint? decode(Object? value) {
    final data = fields(value);
    final time = data['time'], id = data['id'];
    return time is int && id is String ? ChatReadPoint(time, id) : null;
  }

  bool isBefore(ChatReadPoint other) =>
      time < other.time || time == other.time && id.compareTo(other.id) < 0;
}

class ChatCatchUp {
  const ChatCatchUp(this.messages, {required this.limited});
  final List<ChatMessage> messages;
  final bool limited;

  // Keep the digest grounded in messages: surface questions, materials and
  // scheduling first, then include up to two recent discussion excerpts.
  List<(String, ChatMessage)> highlights(Map<String, dynamic> interactions) {
    final result = <(String, ChatMessage)>[];
    final used = <String>{};
    void add(String title, bool Function(ChatMessage) matches, int limit) {
      final entries = messages.reversed
          .where((m) => !used.contains(m.id) && matches(m))
          .take(limit);
      for (final m in entries) {
        result.add((title, m));
        used.add(m.id);
      }
    }

    final answers = {
      for (final v in interactions.values)
        if (fields(v)['answer'] case final String id) id,
    };
    final schedule = RegExp(
      r'\b\d{1,2}[:h]\d{0,2}\b|\b\d{1,2}/\d{1,2}\b|hạn nộp|nộp bài|deadline|chốt lịch|lịch họp',
      caseSensitive: false,
    );
    add('Lời giải đã chốt', (m) => answers.contains(m.id), 2);
    add('Câu hỏi mới', (m) => m.kind == 'question', 2);
    add('Tài liệu và ảnh', (m) => m.kind == 'file' || m.kind == 'image', 2);
    add('Mốc thời gian được nhắc', (m) => schedule.hasMatch(m.content), 2);
    add(
      'Trao đổi gần nhất',
      (m) => m.kind != 'sticker',
      math.min(2, 8 - result.length),
    );
    return result;
  }
}

class ChatMessage {
  const ChatMessage(
    this.id,
    this.senderId,
    this.content,
    this.createdAt, {
    this.kind,
    this.replyTo,
    this.anchor,
    this.recalled = false,
  });
  final String? kind, replyTo;
  final QuestionAnchor? anchor;
  final bool recalled;
  final String id, senderId, content;
  final int createdAt;

  static ChatMessage? decode(String id, Object? value) {
    final m = fields(value);
    if (m['senderId'] is! String ||
        m['content'] is! String ||
        m['createdAt'] is! int) {
      return null;
    }
    return ChatMessage(
      id,
      m['senderId'],
      m['content'],
      m['createdAt'],
      kind: m['kind'] as String?,
      replyTo: m['replyTo'] as String?,
      anchor: QuestionAnchor.decode(m['anchor']),
      recalled: m['recalled'] == true,
    );
  }

  static int compare(ChatMessage a, ChatMessage b) {
    final byTime = a.createdAt.compareTo(b.createdAt);
    return byTime == 0 ? a.id.compareTo(b.id) : byTime;
  }
}

class ChatPresence {
  const ChatPresence(this.online, this.lastSeen);
  final bool online;
  final int? lastSeen;
}

class ChatSummary {
  const ChatSummary({
    required this.id,
    required this.title,
    this.peerUid,
    this.avatar = '',
    this.last = '',
    this.time = 0,
    this.online = false,
    this.pinned = false,
    this.archived = false,
    this.lastSender,
    this.unreadCount = 0,
  });
  final String id, title, avatar, last;
  final String? peerUid;
  final int time, unreadCount;
  String get unreadLabel => unreadCount >= 30 ? '30+' : '$unreadCount';
  final bool online, pinned, archived;
  final String? lastSender;
  ChatType get type => peerUid == null ? ChatType.group : ChatType.direct;
}

class ChatPageData {
  const ChatPageData(
    this.messages, {
    required this.cached,
    this.mayHaveOlder = false,
  });
  final List<ChatMessage> messages;
  final bool cached, mayHaveOlder;
}

abstract interface class ChatApi {
  Future<String> openDirectConversation(String peerUid);
  Stream<List<ChatSummary>> watchConversations(String uid);
  Stream<ChatPageData> watchMessages(String conversationId, ChatType type);
  Future<void> sendMessage(
    String conversationId,
    String content, {
    String? messageId,
  });
  Stream<ChatPresence> watchPresence(String uid);
  Future<List<ChatMessage>> getCachedMessages(String conversationId);
}

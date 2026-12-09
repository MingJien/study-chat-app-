import 'dart:convert';
import 'dart:typed_data';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../domain/chat.dart';
import '../data/chat_repository.dart';

Future<bool> confirmChatAction(
  BuildContext context,
  String title,
  String description,
  String action,
) async =>
    await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(title),
        content: Text(description),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(action),
          ),
        ],
      ),
    ) ==
    true;

Future<bool> clearChatHistory(
  BuildContext context,
  ChatRepository repo,
  String cid,
) async {
  if (!await confirmChatAction(
    context,
    'Xóa lịch sử ở phía bạn?',
    'Tin đã gửi vẫn hiện với người khác. Tin mới sau thời điểm này sẽ xuất hiện bình thường.',
    'Xóa lịch sử',
  )) {
    return false;
  }
  await repo.preference(cid, 'clearedAt', ServerValue.timestamp);
  return true;
}

String readableError(Object? error) {
  if (error is ChatFailure) return error.message;
  if (error is FirebaseException) {
    return switch (error.code.toLowerCase().replaceAll('_', '-')) {
      'permission-denied' => 'Bạn không còn quyền truy cập dữ liệu này.',
      'email-already-in-use' => 'Email này đã được đăng ký.',
      'invalid-email' => 'Email chưa đúng định dạng.',
      'weak-password' => 'Mật khẩu phải có ít nhất 6 ký tự.',
      'invalid-credential' ||
      'wrong-password' ||
      'user-not-found' => 'Email hoặc mật khẩu chưa đúng.',
      'network-request-failed' =>
        'Chưa kết nối được Firebase. Kiểm tra mạng hoặc Firebase Emulator.',
      _ => 'Firebase chưa hoàn thành thao tác. Hãy thử lại.',
    };
  }
  return 'Không tải được dữ liệu. Kiểm tra kết nối rồi thử lại.';
}

String timeLabel(int ms, {bool full = false}) {
  if (ms == 0) return '';
  final d = DateTime.fromMillisecondsSinceEpoch(ms);
  final now = DateTime.now();
  final hm =
      '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
  if (!full && DateUtils.isSameDay(d, now)) return hm;
  return '${d.day}/${d.month}${full ? ' · $hm' : ''}';
}

class ChatAvatar extends StatefulWidget {
  const ChatAvatar(
    this.name, {
    super.key,
    this.group = false,
    this.online = false,
    this.avatar = '',
    this.repo,
    this.uid,
    this.roomId,
    this.encodedPhoto,
    this.radius = 20,
  });
  final String name, avatar;
  final bool group, online;
  final ChatRepository? repo;
  final String? uid, roomId, encodedPhoto;
  final double radius;

  @override
  State<ChatAvatar> createState() => _ChatAvatarState();
}

class _ChatAvatarState extends State<ChatAvatar> {
  late var photo = watchPhoto();
  Stream<Object?>? watchPhoto() {
    if (widget.group && widget.roomId != null) {
      return widget.repo?.value('roomPhotos/${widget.roomId}');
    }
    if (widget.uid == null) return null;
    return widget.repo?.value('profilePhotos/${widget.uid}');
  }

  @override
  void didUpdateWidget(ChatAvatar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.uid != widget.uid ||
        oldWidget.roomId != widget.roomId ||
        oldWidget.group != widget.group ||
        oldWidget.repo != widget.repo) {
      photo = watchPhoto();
    }
  }

  @override
  Widget build(BuildContext context) => StreamBuilder(
    stream: photo,
    builder: (_, snap) =>
        avatarView(context, widget.encodedPhoto ?? snap.data as String?),
  );

  Widget avatarView(BuildContext context, String? encodedPhoto) {
    final name = widget.name;
    final group = widget.group, online = widget.online;
    Uint8List? pixels;
    if (encodedPhoto != null && encodedPhoto.isNotEmpty) {
      try {
        pixels = base64Decode(encodedPhoto);
      } on FormatException {
        // Older or invalid uploads fall back to initials.
      }
    }
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final words = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((s) => s.isNotEmpty)
        .toList();
    final initials = words.isEmpty
        ? '?'
        : '${words.first.characters.first}${words.length > 1 ? words.last.characters.first : ''}'
              .toUpperCase();
    const lightPalettes = <(Color, Color)>[
      (Color(0xFFD8E6FF), Color(0xFF1A4B9C)),
      (Color(0xFFFCE2E9), Color(0xFF9C2550)),
      (Color(0xFFDDF3E4), Color(0xFF1B6B3A)),
      (Color(0xFFFFE8D6), Color(0xFF9C4212)),
      (Color(0xFFE9E2FC), Color(0xFF513199)),
      (Color(0xFFDDF4F7), Color(0xFF0E6470)),
    ];
    const darkPalettes = <(Color, Color)>[
      (Color(0xFF21354E), Color(0xFFB3D1FF)),
      (Color(0xFF472533), Color(0xFFF9B8CC)),
      (Color(0xFF1E3B2B), Color(0xFFA8E5BC)),
      (Color(0xFF462B1D), Color(0xFFFFC9A8)),
      (Color(0xFF33284D), Color(0xFFD2C4FA)),
      (Color(0xFF1A3A40), Color(0xFFA6E5EC)),
    ];
    final hash = name.trim().toLowerCase().codeUnits.fold(
      0,
      (a, b) => (a * 31 + b) & 0x7fffffff,
    );
    final pair = (isDark ? darkPalettes : lightPalettes)[hash % 6];
    return Stack(
      children: [
        CircleAvatar(
          radius: widget.radius,
          backgroundColor: group ? colors.tertiaryContainer : pair.$1,
          foregroundColor: group ? colors.onTertiaryContainer : pair.$2,
          child: group
              ? const Icon(PhosphorIconsRegular.chatsCircle)
              : Text(
                  initials,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                  ),
                ),
        ),
        if (pixels != null)
          Positioned.fill(
            child: ClipOval(
              child: Image.memory(
                pixels,
                fit: BoxFit.cover,
                semanticLabel: 'Ảnh đại diện $name',
                errorBuilder: (_, error, stack) => const SizedBox.shrink(),
              ),
            ),
          )
        else if (!group &&
            const {
              'avatar_01',
              'avatar_02',
              'avatar_03',
              'avatar_04',
            }.contains(widget.avatar))
          Positioned.fill(
            child: ClipOval(
              child: Image.asset(
                'lib/features/auth_contacts/assets/avatars/${widget.avatar}.png',
                fit: BoxFit.cover,
                semanticLabel: 'Ảnh đại diện $name',
                errorBuilder: (_, error, stack) => const SizedBox.shrink(),
              ),
            ),
          ),
        if (online)
          Positioned(
            right: 0,
            bottom: 0,
            child: Semantics(
              label: 'Đang trực tuyến',
              child: Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                  color: Colors.green,
                  border: Border.all(color: colors.surface, width: 2),
                  shape: BoxShape.circle,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class StatePanel extends StatelessWidget {
  const StatePanel(
    this.text, {
    super.key,
    this.icon = PhosphorIconsRegular.chatCircle,
    this.action,
  });
  final String text;
  final IconData icon;
  final Widget? action;
  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 36, color: Theme.of(context).colorScheme.primary),
          const SizedBox(height: 14),
          Text(text, textAlign: TextAlign.center),
          if (action != null)
            Padding(padding: const EdgeInsets.only(top: 12), child: action),
        ],
      ),
    ),
  );
}

class ChatArgs {
  const ChatArgs.direct(this.peerUid, {this.messageId})
    : roomId = null,
      summary = null;
  const ChatArgs.room(this.roomId, {this.messageId})
    : peerUid = null,
      summary = null;
  const ChatArgs.existing(this.summary, {this.messageId})
    : peerUid = null,
      roomId = null;
  final String? peerUid, roomId, messageId;
  final ChatSummary? summary;
}

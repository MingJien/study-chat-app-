import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/chat_repository.dart';
import 'chat_widgets.dart';

final _linkPattern = RegExp(
  r'''(?:https?://|studychat://)[^\s<>"']+|\broom_[A-Za-z0-9_-]{1,100}\b''',
  caseSensitive: false,
);

List<(int, int, String)> chatLinks(String text) => [
  for (final match in _linkPattern.allMatches(text))
    if (match.group(0)!.replaceFirst(RegExp(r'[.,;:!?)\]}]+$'), '')
        case final value)
      (match.start, match.start + value.length, value),
];

String? chatRoomLink(String value, Uri base, String configured) {
  final target = Uri.tryParse(value);
  if (target == null) return null;
  if (!target.hasScheme) return roomInviteId(value);
  if (target.scheme == 'studychat' && target.host == 'group') {
    return roomInviteId(value);
  }
  final web = Uri.tryParse(configured);
  bool matches(Uri? other) =>
      other != null &&
      {'http', 'https'}.contains(other.scheme) &&
      other.host.isNotEmpty &&
      target.origin == other.origin;
  if ({'http', 'https'}.contains(target.scheme) &&
      target.host.isNotEmpty &&
      (matches(base) ||
          matches(web) ||
          {'localhost', '127.0.0.1', '::1'}.contains(target.host))) {
    return roomInviteId(value);
  }
  return null;
}

Future<void> openChatLink(BuildContext context, String value) async {
  final room = chatRoomLink(
    value,
    Uri.base,
    const String.fromEnvironment('STUDY_CHAT_WEB_URL'),
  );
  if (room != null) {
    await Navigator.of(context).pushNamed('/join-room', arguments: room);
    return;
  }
  final uri = Uri.tryParse(value);
  if (uri == null ||
      !{'http', 'https'}.contains(uri.scheme) ||
      uri.host.isEmpty ||
      uri.userInfo.isNotEmpty) {
    return;
  }
  final confirmed = await confirmChatAction(
    context,
    'Mở liên kết bên ngoài?',
    'Mở ${uri.host} trong trình duyệt.',
    'Mở liên kết',
  );
  if (!confirmed || !context.mounted) return;
  try {
    if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
  } catch (_) {
    // Some devices have no browser registered for the URL.
  }
  if (context.mounted) {
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Không mở được liên kết.')));
  }
}

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/navigation/app_route_args.dart';
import '../../auth_contacts/domain/enhancements.dart';
import '../data/chat_repository.dart';
import 'chat_widgets.dart';

final _linkPattern = RegExp(
  r'''(?:https?://|studychat://|classroomchat://)[^\s<>"']+|Mã Study Chat:[ \t]*[A-Za-z0-9_-]{1,128}(?![A-Za-z0-9_-])|\broom_[A-Za-z0-9_-]{1,100}(?![A-Za-z0-9_-])''',
  caseSensitive: false,
);
final _legacyProfileCode = RegExp(
  r'^Mã Study Chat:[ \t]*([A-Za-z0-9_-]{1,128})$',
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
    return target.userInfo.isEmpty && !target.hasPort && target.path.isEmpty
        ? _roomQueryId(target)
        : null;
  }
  return _isStudyChatWebLink(target, base, configured)
      ? _roomQueryId(target)
      : null;
}

String? _roomQueryId(Uri uri) {
  final values = uri.queryParametersAll['joinRoom'];
  if (values == null ||
      values.length != 1 ||
      uri.queryParameters.containsKey('invite')) {
    return null;
  }
  final id = values.single;
  return roomInviteId(id) == id ? id : null;
}

String? chatProfileLink(String value, Uri base, String configured) {
  final code = _legacyProfileCode.firstMatch(value)?.group(1);
  if (code != null) return code;
  final target = Uri.tryParse(value);
  if (target == null) return null;
  return target.scheme == 'classroomchat' ||
          _isStudyChatWebLink(target, base, configured)
      ? ProfileShareLink.decode(target)
      : null;
}

bool _isStudyChatWebLink(Uri target, Uri base, String configured) {
  final web = Uri.tryParse(configured);
  bool matches(Uri? other) =>
      other != null &&
      {'http', 'https'}.contains(other.scheme) &&
      other.host.isNotEmpty &&
      target.origin == other.origin;
  return {'http', 'https'}.contains(target.scheme) &&
      target.host.isNotEmpty &&
      target.userInfo.isEmpty &&
      (matches(base) ||
          matches(web) ||
          {'localhost', '127.0.0.1', '::1'}.contains(target.host));
}

Future<void> openChatLink(BuildContext context, String value) async {
  const site = String.fromEnvironment('STUDY_CHAT_WEB_URL');
  final room = chatRoomLink(value, Uri.base, site);
  if (room != null) {
    await Navigator.of(context).pushNamed('/join-room', arguments: room);
    return;
  }
  final uid = chatProfileLink(value, Uri.base, site);
  if (uid != null) {
    await Navigator.of(
      context,
    ).pushNamed<void>(AppRoutes.profile, arguments: ProfileRouteArgs(uid: uid));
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

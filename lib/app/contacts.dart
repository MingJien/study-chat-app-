import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../features/realtime_chat/data/chat_repository.dart';
import '../features/realtime_chat/domain/chat.dart';
import '../features/realtime_chat/presentation/chat_widgets.dart';
import 'chat_directory.dart';

String? inviteUid(String text) {
  final value = text.trim();
  final pastedCode = RegExp(
    r'(?:^|\s)Mã Study Chat:\s*([a-zA-Z0-9_-]{1,128})(?=\s|$)',
  ).firstMatch(value)?.group(1);
  final uri = Uri.tryParse(value);
  final uid =
      pastedCode ??
      (uri?.hasScheme == true ? uri!.queryParameters['invite'] : value);
  if (uid == null) return null;
  return RegExp(r'^[a-zA-Z0-9_-]{1,128}$').hasMatch(uid) ? uid : null;
}

Future<void> showInvite(BuildContext context, String uid) {
  final base = Uri.base;
  final local = const ['localhost', '127.0.0.1', '::1'].contains(base.host);
  final link = ['http', 'https'].contains(base.scheme)
      ? base.replace(queryParameters: {'invite': uid}, fragment: '').toString()
      : null;
  return showDialog<void>(
    context: context,
    builder: (dialog) => AlertDialog(
      title: const Text('Mã mời của tôi'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SelectableText(uid),
            const SizedBox(height: 12),
            const Text(
              'Sao chép lời mời rồi dán vào tin nhắn Zalo, Messenger hoặc email để gửi cho bạn của bạn.',
            ),
            const SizedBox(height: 8),
            const Text(
              'Người nhận vào Bạn học → Tìm bạn → Mở mã hoặc liên kết mời, dán lời mời rồi bấm Gửi lời mời kết bạn trên hồ sơ của bạn.',
            ),
            if (local)
              const Text(
                'Bản F5 dùng Firebase Emulator trên máy này. Hai tài khoản demo có thể thử với nhau trên cùng máy.',
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialog),
          child: const Text('Đóng'),
        ),
        TextButton(
          onPressed: () => copyInvitation(
            dialog,
            uid,
            'Đã sao chép mã. Dán mã vào tin nhắn bạn muốn gửi.',
          ),
          child: const Text('Sao chép mã'),
        ),
        if (link != null)
          TextButton(
            onPressed: () => copyInvitation(
              dialog,
              link,
              'Đã sao chép liên kết. Dán liên kết vào tin nhắn bạn muốn gửi.',
            ),
            child: const Text('Sao chép liên kết'),
          ),
        FilledButton.icon(
          onPressed: () => copyInvitation(
            dialog,
            'Kết bạn với mình trên Study Chat nhé!\nMã Study Chat: $uid\n'
                '${link != null && !local ? 'Mở hồ sơ của mình: $link\n' : ''}'
                'Trong Study Chat, vào Bạn học → Tìm bạn → Mở mã hoặc liên kết mời và dán tin nhắn này.',
            'Đã sao chép lời mời. Mở ứng dụng bạn dùng và dán để gửi.',
          ),
          icon: const Icon(Icons.copy_outlined),
          label: const Text('Sao chép lời mời'),
        ),
      ],
    ),
  );
}

Future<void> copyInvitation(
  BuildContext context,
  String value,
  String feedback,
) => socialAction(context, () async {
  await Clipboard.setData(ClipboardData(text: value));
  if (!context.mounted) return;
  final messenger = ScaffoldMessenger.of(context);
  Navigator.pop(context);
  messenger.showSnackBar(SnackBar(content: Text(feedback)));
});

class _OpenInvitation extends StatefulWidget {
  const _OpenInvitation(this.repo);
  final ChatRepository repo;

  @override
  State<_OpenInvitation> createState() => _OpenInvitationState();
}

class _OpenInvitationState extends State<_OpenInvitation> {
  final input = TextEditingController();
  String? error;
  bool checking = false;

  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  Future<void> open() async {
    if (checking) return;
    final submitted = input.text;
    final id = inviteUid(submitted);
    if (id == null || id == widget.repo.uid) {
      setState(
        () => error = id == null
            ? 'Dán mã, liên kết hoặc nội dung lời mời.'
            : 'Đây là mã mời của bạn.',
      );
      return;
    }
    setState(() {
      checking = true;
      error = null;
    });
    try {
      final profile = await widget.repo.rest.request(
        widget.repo.uid,
        'GET',
        'profiles/$id',
      );
      if (!mounted || input.text != submitted) return;
      if (fields(profile).isEmpty) {
        setState(() => error = 'Không tìm thấy hồ sơ cho mã này.');
        return;
      }
      Navigator.pop(context, id);
    } catch (e) {
      if (mounted && input.text == submitted) {
        setState(() => error = readableError(e));
      }
    } finally {
      if (mounted) setState(() => checking = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Mở mã hoặc liên kết mời'),
    content: TextField(
      controller: input,
      autofocus: true,
      minLines: 1,
      maxLines: 4,
      maxLength: 1000,
      decoration: InputDecoration(
        labelText: 'Mã, liên kết hoặc lời mời',
        errorText: error,
        errorMaxLines: 3,
      ),
      onChanged: (_) {
        if (error != null) setState(() => error = null);
      },
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Hủy'),
      ),
      FilledButton(
        onPressed: checking ? null : open,
        child: Text(checking ? 'Đang tìm…' : 'Mở hồ sơ'),
      ),
    ],
  );
}

Future<void> socialAction(
  BuildContext context,
  Future<void> Function() action,
) async {
  try {
    await action();
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(readableError(e))));
    }
  }
}

class ContactButton extends StatefulWidget {
  const ContactButton(this.repo, this.peer, {super.key});
  final ChatRepository repo;
  final String peer;
  @override
  State<ContactButton> createState() => _ContactButtonState();
}

class _ContactButtonState extends State<ContactButton> {
  late final state = widget.repo.value(
    'contacts/${widget.repo.uid}/${widget.peer}',
  );
  Future<void> update(String? mine, String? theirs) async {
    final r = widget.repo, p = widget.peer;
    await r.rest.request(r.uid, 'PATCH', '', {
      'contacts/${r.uid}/$p': mine,
      'contacts/$p/${r.uid}': theirs,
    });
  }

  @override
  Widget build(BuildContext context) => StreamBuilder(
    stream: state,
    builder: (context, s) {
      final status = s.data;
      if (s.hasError) return Text(readableError(s.error));
      if (s.connectionState == ConnectionState.waiting) {
        return const LinearProgressIndicator();
      }
      return Wrap(
        alignment: WrapAlignment.center,
        children: [
          if (status == null)
            FilledButton.tonal(
              onPressed: () =>
                  socialAction(context, () => update('sent', 'received')),
              child: const Text('Gửi lời mời kết bạn'),
            ),
          if (status == 'received')
            FilledButton(
              onPressed: () =>
                  socialAction(context, () => update('friends', 'friends')),
              child: const Text('Chấp nhận kết bạn'),
            ),
          if (status != null)
            TextButton(
              onPressed: () => socialAction(context, () async {
                if (status == 'friends') {
                  final yes = await showDialog<bool>(
                    context: context,
                    builder: (c) => AlertDialog(
                      title: const Text('Hủy kết bạn?'),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(c),
                          child: const Text('Giữ lại'),
                        ),
                        TextButton(
                          onPressed: () => Navigator.pop(c, true),
                          child: const Text('Hủy kết bạn'),
                        ),
                      ],
                    ),
                  );
                  if (yes != true) return;
                }
                await update(null, null);
              }),
              child: Text(
                status == 'received'
                    ? 'Từ chối'
                    : status == 'sent'
                    ? 'Rút lời mời'
                    : 'Hủy kết bạn',
              ),
            ),
        ],
      );
    },
  );
}

class ContactsPage extends StatefulWidget {
  const ContactsPage(this.repo, {super.key, this.initialTab = 0});
  final ChatRepository repo;
  final int initialTab;
  @override
  State<ContactsPage> createState() => _ContactsPageState();
}

class _ContactsPageState extends State<ContactsPage> {
  late int tab = widget.initialTab;
  bool outgoing = false;
  late final links = widget.repo.value('contacts/${widget.repo.uid}');
  late final directory = widget.repo.value('profiles');
  @override
  Widget build(BuildContext context) => Column(
    children: [
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: SegmentedButton<int>(
          segments: const [
            ButtonSegment(value: 0, label: Text('Tìm bạn')),
            ButtonSegment(value: 1, label: Text('Bạn bè')),
            ButtonSegment(value: 2, label: Text('Lời mời')),
          ],
          selected: {tab},
          onSelectionChanged: (v) => setState(() => tab = v.first),
        ),
      ),
      if (tab == 0)
        Wrap(
          alignment: WrapAlignment.center,
          children: [
            TextButton.icon(
              icon: const Icon(Icons.person_add_alt_outlined),
              label: const Text('Mã mời của tôi'),
              onPressed: () => showInvite(context, widget.repo.uid),
            ),
            TextButton.icon(
              icon: const Icon(Icons.link),
              label: const Text('Mở mã hoặc liên kết mời'),
              onPressed: () async {
                final id = await showDialog<String>(
                  context: context,
                  builder: (_) => _OpenInvitation(widget.repo),
                );
                if (id != null && context.mounted) {
                  await Navigator.pushNamed(context, '/profile', arguments: id);
                }
              },
            ),
          ],
        ),
      if (tab == 2)
        SegmentedButton<bool>(
          segments: const [
            ButtonSegment(value: false, label: Text('Đã nhận')),
            ButtonSegment(value: true, label: Text('Đã gửi')),
          ],
          selected: {outgoing},
          onSelectionChanged: (value) => setState(() => outgoing = value.first),
        ),
      Expanded(
        child: tab == 0
            ? ChatDirectory(widget.repo, rooms: false)
            : StreamBuilder(
                stream: links,
                builder: (_, s) => StreamBuilder(
                  stream: directory,
                  builder: (_, p) {
                    if (s.hasError || p.hasError) {
                      return StatePanel(readableError(s.error ?? p.error));
                    }
                    if (s.connectionState == ConnectionState.waiting ||
                        p.connectionState == ConnectionState.waiting) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    final items = fields(s.data).entries.where(
                      (e) => tab == 1
                          ? e.value == 'friends'
                          : e.value == (outgoing ? 'sent' : 'received'),
                    );
                    if (items.isEmpty) {
                      return StatePanel(
                        tab == 1
                            ? 'Chưa có bạn bè.'
                            : outgoing
                            ? 'Bạn chưa gửi lời mời nào.'
                            : 'Bạn chưa nhận lời mời nào.',
                      );
                    }
                    return ListView(
                      children: [
                        for (final e in items)
                          Column(
                            key: ValueKey(e.key),
                            children: [
                              ListTile(
                                leading: ChatAvatar(
                                  fields(fields(p.data)[e.key])['displayName']
                                          as String? ??
                                      'Bạn học',
                                  repo: widget.repo,
                                  uid: e.key,
                                ),
                                title: Text(
                                  fields(fields(p.data)[e.key])['displayName']
                                          as String? ??
                                      'Bạn học',
                                ),
                                subtitle: Text(
                                  e.value == 'friends'
                                      ? 'Bạn bè'
                                      : e.value == 'sent'
                                      ? 'Đã gửi lời mời'
                                      : 'Đã gửi lời mời cho bạn',
                                ),
                                onTap: () => Navigator.pushNamed(
                                  context,
                                  '/profile',
                                  arguments: e.key,
                                ),
                                trailing: tab == 1
                                    ? IconButton(
                                        tooltip: 'Nhắn tin',
                                        icon: const Icon(
                                          Icons.chat_bubble_outline,
                                        ),
                                        onPressed: () => Navigator.pushNamed(
                                          context,
                                          '/chat',
                                          arguments: ChatArgs.direct(e.key),
                                        ),
                                      )
                                    : null,
                              ),
                              if (tab == 2) ContactButton(widget.repo, e.key),
                            ],
                          ),
                      ],
                    );
                  },
                ),
              ),
      ),
    ],
  );
}

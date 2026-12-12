import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../core/widgets/app_surfaces.dart';
import '../core/widgets/section_filters.dart';
import '../features/auth_contacts/domain/enhancements.dart';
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
      (uri?.hasScheme == true ? ProfileShareLink.decode(uri!) : value);
  if (uid == null) return null;
  return RegExp(r'^[a-zA-Z0-9_-]{1,128}$').hasMatch(uid) ? uid : null;
}

Future<void> showInvite(BuildContext context, String uid) {
  final base = Uri.base;
  final local = const ['localhost', '127.0.0.1', '::1'].contains(base.host);
  final link = !local && ['http', 'https'].contains(base.scheme)
      ? base.replace(queryParameters: {'invite': uid}, fragment: '').toString()
      : null;
  return showDialog<void>(
    context: context,
    builder: (dialog) {
      final theme = Theme.of(dialog);
      final colors = theme.colorScheme;
      return AlertDialog(
        title: const Text('Mời kết bạn'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Sao chép lời mời rồi dán vào Zalo, Messenger hoặc email để gửi cho bạn bè.',
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: colors.surfaceContainer,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  link == null
                      ? 'Người nhận dán lời mời tại Bạn học → Tìm bạn → Mở mã hoặc liên kết mời.'
                      : 'Người nhận có thể mở hồ sơ từ liên kết hoặc dán lời mời trong Study Chat.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurface,
                  ),
                ),
              ),
              if (local) ...[
                const SizedBox(height: 8),
                Text(
                  'Bản F5 hỗ trợ thử giữa hai tài khoản demo trên máy này.',
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('Đóng'),
          ),
          FilledButton.icon(
            onPressed: () => _copyInvitation(
              dialog,
              'Kết bạn với mình trên Study Chat nhé!\nMã Study Chat: $uid\n'
              '${link != null ? 'Mở hồ sơ của mình: $link\n' : ''}'
              'Trong Study Chat, vào Bạn học → Tìm bạn → Mở mã hoặc liên kết mời và dán tin nhắn này.',
            ),
            icon: const Icon(PhosphorIconsRegular.copy, size: 18),
            label: const Text('Sao chép lời mời'),
          ),
        ],
      );
    },
  );
}

Future<void> _copyInvitation(BuildContext context, String value) =>
    socialAction(context, () async {
      await Clipboard.setData(ClipboardData(text: value));
      if (!context.mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      Navigator.pop(context);
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Đã sao chép lời mời. Dán vào nơi bạn muốn gửi.'),
        ),
      );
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
        profileReadPath(widget.repo.uid, id),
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
    content: SingleChildScrollView(
      child: TextField(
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
  const ContactButton(
    this.repo,
    this.peer, {
    super.key,
    this.alignment = WrapAlignment.center,
    this.compact = false,
  });
  final ChatRepository repo;
  final String peer;
  final WrapAlignment alignment;
  final bool compact;
  @override
  State<ContactButton> createState() => _ContactButtonState();
}

class _ContactButtonState extends State<ContactButton> {
  late final state = widget.repo.value(
    'contacts/${widget.repo.uid}/${widget.peer}',
  );
  Future<void> update(String? mine, String? theirs) =>
      widget.repo.updateContact(widget.peer, mine, theirs);

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final compactStyle = widget.compact
        ? const Size(48, 40)
        : const Size(48, 44);
    final compactPadding = widget.compact
        ? const EdgeInsets.symmetric(horizontal: 14, vertical: 8)
        : null;
    return StreamBuilder(
      stream: state,
      builder: (context, s) {
        final status = s.data;
        if (s.hasError) {
          return Text(
            readableError(s.error),
            style: TextStyle(color: colors.error),
          );
        }
        if (s.connectionState == ConnectionState.waiting) {
          return const LinearProgressIndicator(
            semanticsLabel: 'Đang tải trạng thái kết bạn',
          );
        }
        return Wrap(
          spacing: 8,
          runSpacing: 8,
          alignment: widget.alignment,
          children: [
            if (status == null)
              FilledButton.tonal(
                style: FilledButton.styleFrom(
                  minimumSize: compactStyle,
                  padding: compactPadding,
                ),
                onPressed: () =>
                    socialAction(context, () => update('sent', 'received')),
                child: const Text('Gửi lời mời kết bạn'),
              ),
            if (status == 'received')
              FilledButton(
                style: FilledButton.styleFrom(
                  minimumSize: compactStyle,
                  padding: compactPadding,
                ),
                onPressed: () =>
                    socialAction(context, () => update('friends', 'friends')),
                child: const Text('Chấp nhận kết bạn'),
              ),
            if (status != null)
              TextButton(
                style: TextButton.styleFrom(
                  minimumSize: compactStyle,
                  padding: compactPadding,
                  foregroundColor: status == 'received' || status == 'friends'
                      ? colors.error
                      : colors.onSurfaceVariant,
                ),
                onPressed: () => socialAction(context, () async {
                  if (status == 'friends') {
                    if (!await unfriend(context, widget.repo, widget.peer)) {
                      return;
                    }
                  } else {
                    await update(null, null);
                  }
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
}

Future<bool> unfriend(
  BuildContext context,
  ChatRepository repo,
  String peer,
) async {
  if (!await confirmChatAction(
    context,
    'Hủy kết bạn?',
    'Hai người sẽ được đưa khỏi danh sách bạn bè của nhau. Bạn vẫn có thể xem lịch sử chat.',
    'Hủy kết bạn',
  )) {
    return false;
  }
  await repo.removeFriend(peer);
  return true;
}

class ContactsPage extends StatefulWidget {
  const ContactsPage(
    this.repo, {
    super.key,
    this.initialTab = 0,
    this.showTabs = true,
    this.onSearchStudents,
  });
  final ChatRepository repo;
  final int initialTab;
  final bool showTabs;
  final VoidCallback? onSearchStudents;
  @override
  State<ContactsPage> createState() => _ContactsPageState();
}

class _ContactsPageState extends State<ContactsPage> {
  late int tab = widget.initialTab;
  bool outgoing = false;
  late Stream<Object?> links = widget.repo.value('contacts/${widget.repo.uid}');
  late Stream<Object?> directory = widget.repo.value('publicProfiles');

  @override
  void didUpdateWidget(covariant ContactsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialTab != widget.initialTab) {
      tab = widget.initialTab;
      outgoing = false;
    }
    if (oldWidget.repo != widget.repo) {
      links = widget.repo.value('contacts/${widget.repo.uid}');
      directory = widget.repo.value('publicProfiles');
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final cardBg = theme.brightness == Brightness.dark
        ? colors.surfaceContainerLow
        : colors.surfaceContainerLowest;
    return Column(
      children: [
        if (widget.showTabs)
          SectionFilters(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            options: const {0: 'Tìm bạn', 1: 'Bạn bè', 2: 'Lời mời'},
            selected: tab,
            onChanged: (value) => setState(() => tab = value),
          ),
        if (tab == 0)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 2, 16, 8),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(48, 40),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      backgroundColor: cardBg,
                    ),
                    icon: Icon(
                      PhosphorIconsRegular.userPlus,
                      size: 17,
                      color: colors.primary,
                    ),
                    label: const Text('Mời kết bạn'),
                    onPressed: () => showInvite(context, widget.repo.uid),
                  ),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(48, 40),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      backgroundColor: cardBg,
                    ),
                    icon: Icon(
                      PhosphorIconsRegular.link,
                      size: 17,
                      color: colors.primary,
                    ),
                    label: const Text('Mở mã hoặc liên kết mời'),
                    onPressed: () async {
                      final id = await showDialog<String>(
                        context: context,
                        builder: (_) => _OpenInvitation(widget.repo),
                      );
                      if (id != null && context.mounted) {
                        await Navigator.pushNamed(
                          context,
                          '/profile',
                          arguments: id,
                        );
                      }
                    },
                  ),
                ],
              ),
            ),
          ),
        if (tab == 2)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            child: AppSegmentedTabs<bool>(
              options: const {false: 'Đã nhận', true: 'Đã gửi'},
              selected: outgoing,
              onChanged: (value) => setState(() => outgoing = value),
            ),
          ),
        Expanded(
          child: tab == 0
              ? ChatDirectory(widget.repo, rooms: false, showTitle: false)
              : StreamBuilder(
                  stream: links,
                  builder: (_, s) => StreamBuilder(
                    stream: directory,
                    builder: (_, p) {
                      if (s.hasError || p.hasError) {
                        return StatePanel(
                          readableError(s.error ?? p.error),
                          icon: PhosphorIconsRegular.warningCircle,
                        );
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
                          icon: tab == 1
                              ? PhosphorIconsRegular.users
                              : PhosphorIconsRegular.userPlus,
                          action: tab == 1 && widget.onSearchStudents != null
                              ? OutlinedButton(
                                  onPressed: widget.onSearchStudents,
                                  child: const Text('Tìm sinh viên'),
                                )
                              : null,
                        );
                      }
                      final rows = items.toList();
                      return ListView(
                        padding: const EdgeInsets.fromLTRB(16, 2, 16, 24),
                        children: [
                          AppGroupedCard(
                            dividerIndent: 70,
                            backgroundColor: cardBg,
                            children: [
                              for (final e in rows)
                                Column(
                                  key: ValueKey(e.key),
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    ListTile(
                                      contentPadding: const EdgeInsets.fromLTRB(
                                        14,
                                        4,
                                        10,
                                        4,
                                      ),
                                      leading: ChatAvatar(
                                        fields(
                                                  fields(p.data)[e.key],
                                                )['displayName']
                                                as String? ??
                                            'Bạn học',
                                        repo: widget.repo,
                                        uid: e.key,
                                        radius: 21,
                                      ),
                                      title: Text(
                                        fields(
                                                  fields(p.data)[e.key],
                                                )['displayName']
                                                as String? ??
                                            'Bạn học',
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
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
                                              icon: Icon(
                                                PhosphorIconsRegular.chatCircle,
                                                color: colors.primary,
                                                size: 20,
                                              ),
                                              onPressed: () =>
                                                  Navigator.pushNamed(
                                                    context,
                                                    '/chat',
                                                    arguments: ChatArgs.direct(
                                                      e.key,
                                                    ),
                                                  ),
                                            )
                                          : null,
                                    ),
                                    if (tab == 2)
                                      Padding(
                                        padding: const EdgeInsets.fromLTRB(
                                          68,
                                          0,
                                          14,
                                          12,
                                        ),
                                        child: ContactButton(
                                          widget.repo,
                                          e.key,
                                          alignment: WrapAlignment.start,
                                          compact: true,
                                        ),
                                      ),
                                  ],
                                ),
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
}

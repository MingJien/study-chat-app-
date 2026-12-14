import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../core/widgets/app_surfaces.dart';
import '../core/widgets/section_filters.dart';
import '../features/auth_contacts/domain/models.dart' show defaultProfileId;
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

Future<void> showInvite(BuildContext context, String uid) =>
    socialAction(context, () async {
      final code = ProfileQrCodec.encode(uid);
      await Clipboard.setData(ClipboardData(text: code));
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Đã sao chép'),
            duration: Duration(seconds: 2),
          ),
        );
    });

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
    this.initialTab = 1,
    this.showTabs = true,
    this.onAddFriend,
    this.focusSearch = false,
  });
  final ChatRepository repo;
  final int initialTab;
  final bool showTabs;
  final VoidCallback? onAddFriend;
  final bool focusSearch;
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
            options: const {1: 'Bạn bè', 0: 'Tìm kiếm', 2: 'Lời mời'},
            selected: tab,
            onChanged: (value) => setState(() => tab = value),
          ),
        if (tab == 1)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
            child: Row(
              children: [
                Expanded(
                  child: FilledButton.tonalIcon(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 44),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: () => showInvite(context, widget.repo.uid),
                    icon: const Icon(PhosphorIconsRegular.link, size: 17),
                    label: const Text('Mời kết bạn'),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton(
                  tooltip: 'Thêm bạn',
                  style: IconButton.styleFrom(
                    minimumSize: const Size(44, 44),
                    backgroundColor: cardBg,
                    foregroundColor: colors.primary,
                    side: BorderSide(color: colors.outlineVariant),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed:
                      widget.onAddFriend ?? () => setState(() => tab = 0),
                  icon: const Icon(PhosphorIconsRegular.plus, size: 20),
                ),
              ],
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
              ? ChatDirectory(
                  widget.repo,
                  rooms: false,
                  showTitle: false,
                  autofocus: widget.focusSearch,
                )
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
                                Builder(
                                  builder: (_) {
                                    final profileData = fields(
                                      fields(p.data)[e.key],
                                    );
                                    final displayName =
                                        profileData['displayName'] as String? ??
                                        'Bạn học';
                                    final handle =
                                        profileData['publicId'] as String? ??
                                        defaultProfileId(e.key);
                                    final statusLabel = e.value == 'friends'
                                        ? 'Bạn bè'
                                        : e.value == 'sent'
                                        ? 'Đã gửi lời mời'
                                        : 'Đã gửi lời mời cho bạn';
                                    return Column(
                                      key: ValueKey(e.key),
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        ListTile(
                                          contentPadding:
                                              const EdgeInsets.fromLTRB(
                                                14,
                                                4,
                                                10,
                                                4,
                                              ),
                                          leading: ChatAvatar(
                                            displayName,
                                            repo: widget.repo,
                                            uid: e.key,
                                            radius: 21,
                                          ),
                                          title: Text(
                                            displayName,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                          subtitle: Text(
                                            '@$handle · $statusLabel',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: theme.textTheme.bodySmall
                                                ?.copyWith(
                                                  color:
                                                      colors.onSurfaceVariant,
                                                ),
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
                                                    PhosphorIconsRegular
                                                        .chatCircle,
                                                    color: colors.primary,
                                                    size: 20,
                                                  ),
                                                  onPressed: () =>
                                                      Navigator.pushNamed(
                                                        context,
                                                        '/chat',
                                                        arguments:
                                                            ChatArgs.direct(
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
                                    );
                                  },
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

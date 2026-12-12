import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../app/contacts.dart' show socialAction;
import '../../../core/widgets/app_surfaces.dart';
import '../data/chat_repository.dart';
import 'chat_widgets.dart';

class FollowedQuestionsPage extends StatelessWidget {
  const FollowedQuestionsPage(this.repo, {this.cid, super.key});
  final ChatRepository repo;
  final String? cid;

  static void open(BuildContext context, ChatRepository repo, {String? cid}) =>
      Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => FollowedQuestionsPage(repo, cid: cid),
        ),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Câu mình đang theo dõi')),
    body: SafeArea(
      top: false,
      child: StreamBuilder(
        stream: repo.followedQuestions,
        builder: (context, snap) {
          if (snap.hasError) {
            return StatePanel(
              readableError(snap.error),
              icon: PhosphorIconsRegular.warningCircle,
            );
          }
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          if (!repo.online) {
            return const StatePanel(
              'Kết nối lại để xem các câu đang theo dõi.',
              icon: PhosphorIconsRegular.cloudSlash,
            );
          }
          final rows = snap.requireData
              .where((r) => cid == null || r.chat.id == cid)
              .toList();
          if (rows.isEmpty) {
            return const StatePanel(
              'Bấm “Mình cũng thắc mắc” dưới câu hỏi của bạn học. Câu đó sẽ hiện ở đây, kể cả khi đang chờ lời giải.',
              icon: PhosphorIconsRegular.bookmarks,
            );
          }
          final colors = Theme.of(context).colorScheme;
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: [
              for (final (index, section) in [
                ('Có lời giải mới', rows.where((r) => r.unread), true),
                ('Đến ngày ôn', rows.where((r) => !r.unread && r.due), true),
                ('Chờ lời giải', rows.where((r) => r.answer == null), false),
                (
                  'Đã có lời giải',
                  rows.where((r) => r.answer != null && !r.unread && !r.due),
                  false,
                ),
              ].indexed)
                if (section.$2.isNotEmpty) ...[
                  if (index > 0) const SizedBox(height: 18),
                  AppSectionHeader(
                    title: section.$1,
                    padding: const EdgeInsets.only(bottom: 8),
                  ),
                  AppGroupedCard(
                    dividerIndent: 66,
                    children: [
                      for (final item in section.$2)
                        ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 6,
                          ),
                          leading: AppIconBadge(
                            icon: item.answer == null
                                ? PhosphorIconsRegular.hourglass
                                : PhosphorIconsRegular.graduationCap,
                            backgroundColor: section.$3
                                ? colors.primaryContainer
                                : colors.secondaryContainer,
                            foregroundColor: section.$3
                                ? colors.primary
                                : colors.onSecondaryContainer,
                          ),
                          title: Text(
                            item.question.content,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(
                              [
                                item.chat.title,
                                if (item.reviewAt != null)
                                  'Ôn ngày ${_day(item.reviewAt!)}',
                              ].join(' · '),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (item.unread)
                                Semantics(
                                  label: 'Có lời giải mới chưa xem',
                                  child: Container(
                                    width: 8,
                                    height: 8,
                                    margin: const EdgeInsets.only(right: 6),
                                    decoration: BoxDecoration(
                                      color: colors.primary,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                ),
                              Icon(
                                PhosphorIconsRegular.caretRight,
                                size: 16,
                                color: colors.onSurfaceVariant,
                              ),
                            ],
                          ),
                          onTap: () => SolutionPage.open(
                            context,
                            repo,
                            item,
                            practice: item.due && !item.unread,
                          ),
                        ),
                    ],
                  ),
                ],
            ],
          );
        },
      ),
    ),
  );
}

String _day(int ms) {
  final d = DateTime.fromMillisecondsSinceEpoch(ms);
  return '${d.day}/${d.month}/${d.year}';
}

class SolutionPage extends StatefulWidget {
  const SolutionPage(
    this.repo,
    this.cid,
    this.mid, {
    required this.practice,
    super.key,
  });
  final ChatRepository repo;
  final String cid, mid;
  final bool practice;

  static void open(
    BuildContext context,
    ChatRepository repo,
    FollowedQuestion item, {
    bool practice = false,
  }) => Navigator.push(
    context,
    MaterialPageRoute<void>(
      builder: (_) => SolutionPage(
        repo,
        item.chat.id,
        item.question.id,
        practice: practice,
      ),
    ),
  );
  @override
  State<SolutionPage> createState() => _SolutionPageState();
}

class _SolutionPageState extends State<SolutionPage> {
  late bool revealed = !widget.practice;
  String? acknowledged;
  Future<void> schedule(FollowedQuestion item) async {
    final today = DateUtils.dateOnly(DateTime.now());
    final next = DateTime(today.year, today.month, today.day + 1);
    final day = await showDatePicker(
      context: context,
      helpText: 'Chọn ngày ôn',
      cancelText: 'Hủy',
      confirmText: 'Lưu lịch ôn',
      firstDate: today,
      initialDate: next,
      lastDate: DateTime(today.year + 3, 12, 31),
    );
    if (day != null && mounted) {
      await socialAction(context, () => widget.repo.scheduleReview(item, day));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final cardBg = theme.brightness == Brightness.dark
        ? colors.surfaceContainerLow
        : colors.surfaceContainerLowest;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.practice ? 'Ôn câu đã theo dõi' : 'Câu hỏi và lời giải',
        ),
      ),
      body: SafeArea(
        top: false,
        child: StreamBuilder(
          stream: widget.repo.followedQuestions,
          builder: (context, s) {
            if (s.hasError) {
              return StatePanel(
                readableError(s.error),
                icon: PhosphorIconsRegular.warningCircle,
              );
            }
            if (!s.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            final item = s.requireData
                .where(
                  (r) => r.chat.id == widget.cid && r.question.id == widget.mid,
                )
                .firstOrNull;
            if (item == null) {
              return StatePanel(
                widget.repo.online
                    ? 'Câu hỏi không còn trong danh sách của bạn.'
                    : 'Kết nối lại để xem lời giải.',
                icon: PhosphorIconsRegular.bookmarks,
              );
            }
            final answer = item.answer;
            if (ModalRoute.isCurrentOf(context) == true &&
                revealed &&
                item.unread &&
                acknowledged != answer!.id) {
              acknowledged = answer.id;
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) {
                  socialAction(context, () => widget.repo.readSolution(item));
                }
              });
            }
            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              children: [
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: colors.outlineVariant),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.chat.title,
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: colors.primary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 8),
                      SelectionArea(
                        child: Text(
                          item.question.content,
                          style: theme.textTheme.titleLarge,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                if (answer == null)
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: cardBg,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: colors.outlineVariant),
                    ),
                    child: Row(
                      children: [
                        AppIconBadge(
                          icon: PhosphorIconsRegular.hourglass,
                          backgroundColor: colors.secondaryContainer,
                          foregroundColor: colors.onSecondaryContainer,
                        ),
                        const SizedBox(width: 12),
                        const Expanded(
                          child: Text('Đang chờ người hỏi chốt lời giải.'),
                        ),
                      ],
                    ),
                  )
                else if (!revealed)
                  FilledButton.icon(
                    onPressed: () => setState(() => revealed = true),
                    icon: const Icon(PhosphorIconsRegular.eye),
                    label: const Text('Lật xem lời giải'),
                  )
                else
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: colors.primaryContainer.withValues(alpha: 0.4),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: colors.primary.withValues(alpha: 0.25),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              PhosphorIconsFill.checkCircle,
                              size: 18,
                              color: colors.primary,
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                'Lời giải đã chốt',
                                style: theme.textTheme.labelLarge?.copyWith(
                                  color: colors.primary,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        SelectionArea(
                          child: Text(
                            answer.content,
                            style: theme.textTheme.bodyLarge,
                          ),
                        ),
                      ],
                    ),
                  ),
                if (answer != null) ...[
                  const SizedBox(height: 14),
                  if (item.reviewAt != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(
                        'Ngày ôn riêng của bạn · ${_day(item.reviewAt!)}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (revealed)
                        OutlinedButton(
                          onPressed: () => setState(() => revealed = false),
                          child: const Text('Tự ôn câu này'),
                        ),
                      OutlinedButton.icon(
                        onPressed: () => schedule(item),
                        icon: const Icon(
                          PhosphorIconsRegular.calendar,
                          size: 18,
                        ),
                        label: Text(
                          item.reviewAt == null ? 'Hẹn ngày ôn' : 'Đổi ngày ôn',
                        ),
                      ),
                      if (item.reviewAt != null && revealed)
                        FilledButton.tonal(
                          onPressed: () => socialAction(
                            context,
                            () => widget.repo.scheduleReview(item, null),
                          ),
                          child: const Text('Đã ôn xong'),
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 16),
                OutlinedButton(
                  onPressed: () => Navigator.pushNamed(
                    context,
                    '/chat',
                    arguments: ChatArgs.existing(item.chat),
                  ),
                  child: const Text('Mở hội thoại'),
                ),
                const SizedBox(height: 6),
                TextButton(
                  style: TextButton.styleFrom(foregroundColor: colors.error),
                  onPressed: () => socialAction(context, () async {
                    await widget.repo.followQuestion(
                      widget.cid,
                      widget.mid,
                      false,
                    );
                    if (context.mounted) Navigator.pop(context);
                  }),
                  child: const Text('Bỏ theo dõi câu hỏi'),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

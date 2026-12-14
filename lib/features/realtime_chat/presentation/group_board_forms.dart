part of 'group_board.dart';

Future<DateTime?> _pickBoardTime(BuildContext context, DateTime initial) async {
  final now = DateTime.now();
  final day = await showDatePicker(
    context: context,
    initialDate: initial.isAfter(now) ? initial : now,
    firstDate: DateUtils.dateOnly(now),
    lastDate: DateTime(now.year + 10, now.month, now.day),
    helpText: 'Chọn ngày',
    cancelText: 'Hủy',
    confirmText: 'Tiếp tục',
  );
  if (day == null || !context.mounted) return null;
  final time = await showTimePicker(
    context: context,
    initialTime: TimeOfDay.fromDateTime(initial),
    helpText: 'Chọn giờ',
    cancelText: 'Hủy',
    confirmText: 'Chọn giờ',
  );
  return time == null
      ? null
      : DateTime(day.year, day.month, day.day, time.hour, time.minute);
}

class _PollForm extends StatefulWidget {
  const _PollForm(this.repo, this.cid);
  final ChatRepository repo;
  final String cid;
  @override
  State<_PollForm> createState() => _PollFormState();
}

class _PollFormState extends State<_PollForm> {
  final text = TextEditingController();
  final options = [TextEditingController(), TextEditingController()];
  DateTime? deadline;
  bool multiple = false, pinned = false, busy = false;
  String? error;

  @override
  void dispose() {
    text.dispose();
    for (final option in options) {
      option.dispose();
    }
    super.dispose();
  }

  Future<void> save() async {
    final question = text.text.trim();
    final choices = options.map((o) => o.text.trim()).toList();
    if (question.isEmpty ||
        choices.any((o) => o.isEmpty) ||
        choices.map((o) => o.toLowerCase()).toSet().length != choices.length) {
      setState(() => error = 'Nhập câu hỏi và điền các lựa chọn khác nhau.');
      return;
    }
    if (deadline?.isAfter(DateTime.now()) == false) {
      setState(() => error = 'Thời hạn phải ở trong tương lai.');
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.repo.createRoomPoll(
        widget.cid,
        question,
        choices,
        multiple: multiple,
        pinned: pinned,
        deadline: deadline,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          busy = false;
          error = readableError(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return AlertDialog(
      backgroundColor: colors.surfaceContainerLowest,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Row(
        children: [
          const AppIconBadge(
            icon: PhosphorIconsRegular.chartBar,
            size: 36,
            iconSize: 18,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'Tạo bình chọn',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: text,
                readOnly: busy,
                minLines: 1,
                maxLines: 3,
                maxLength: 200,
                decoration: const InputDecoration(
                  labelText: 'Câu hỏi bình chọn',
                ),
              ),
              for (final (i, option) in options.indexed)
                Padding(
                  key: ObjectKey(option),
                  padding: const EdgeInsets.only(top: 10),
                  child: TextField(
                    controller: option,
                    readOnly: busy,
                    maxLength: 100,
                    decoration: InputDecoration(
                      labelText: 'Lựa chọn ${i + 1}',
                      counterText: '',
                      suffixIcon: i < 2
                          ? null
                          : IconButton(
                              tooltip: 'Xóa lựa chọn ${i + 1}',
                              icon: const Icon(PhosphorIconsRegular.x),
                              onPressed: busy
                                  ? null
                                  : () {
                                      setState(() => options.removeAt(i));
                                      WidgetsBinding.instance
                                          .addPostFrameCallback(
                                            (_) => option.dispose(),
                                          );
                                    },
                            ),
                    ),
                  ),
                ),
              const SizedBox(height: 6),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: busy || options.length == 8
                      ? null
                      : () => setState(
                          () => options.add(TextEditingController()),
                        ),
                  icon: const Icon(PhosphorIconsRegular.plus, size: 17),
                  label: const Text('Thêm lựa chọn'),
                ),
              ),
              const SizedBox(height: 8),
              AppGroupedCard(
                dividerIndent: 14,
                radius: 12,
                backgroundColor: colors.surfaceContainer.withValues(alpha: 0.6),
                children: [
                  ListTile(
                    dense: true,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 2,
                    ),
                    leading: Icon(
                      PhosphorIconsRegular.calendar,
                      size: 19,
                      color: colors.onSurfaceVariant,
                    ),
                    title: const Text('Thời hạn'),
                    subtitle: Text(
                      deadline == null
                          ? 'Không thời hạn'
                          : _boardDate(deadline!.millisecondsSinceEpoch),
                      style: TextStyle(
                        color: deadline == null
                            ? colors.onSurfaceVariant
                            : colors.primary,
                        fontWeight: deadline == null
                            ? FontWeight.w400
                            : FontWeight.w600,
                      ),
                    ),
                    trailing: deadline == null
                        ? Icon(
                            PhosphorIconsRegular.caretRight,
                            size: 16,
                            color: colors.onSurfaceVariant,
                          )
                        : IconButton(
                            tooltip: 'Bỏ thời hạn',
                            onPressed: busy
                                ? null
                                : () => setState(() => deadline = null),
                            icon: const Icon(PhosphorIconsRegular.x, size: 17),
                          ),
                    onTap: busy
                        ? null
                        : () async {
                            final chosen = await _pickBoardTime(
                              context,
                              deadline ??
                                  DateTime.now().add(const Duration(days: 1)),
                            );
                            if (mounted && chosen != null) {
                              setState(() => deadline = chosen);
                            }
                          },
                  ),
                  SwitchListTile(
                    dense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14),
                    title: const Text('Cho chọn nhiều phương án'),
                    value: multiple,
                    onChanged: busy
                        ? null
                        : (value) => setState(() => multiple = value),
                  ),
                  SwitchListTile(
                    dense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14),
                    title: const Text('Ghim lên đầu trò chuyện'),
                    value: pinned,
                    onChanged: busy
                        ? null
                        : (value) => setState(() => pinned = value),
                  ),
                ],
              ),
              if (error != null) _BoardError(error!),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: busy ? null : () => Navigator.pop(context),
          child: const Text('Hủy'),
        ),
        FilledButton(
          onPressed: busy ? null : save,
          child: Text(busy ? 'Đang tạo…' : 'Tạo bình chọn'),
        ),
      ],
    );
  }
}

class _ReminderForm extends StatefulWidget {
  const _ReminderForm(this.repo, this.chat);
  final ChatRepository repo;
  final ChatSummary chat;
  @override
  State<_ReminderForm> createState() => _ReminderFormState();
}

class _ReminderFormState extends State<_ReminderForm> {
  final text = TextEditingController();
  DateTime at = DateTime.now().add(const Duration(minutes: 30));
  ReminderRepeat repeat = ReminderRepeat.none;
  int days = 0, preset = 1;
  bool personal = false;
  bool pinned = false;
  bool busy = false;
  String? error;

  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }

  void shortcut(int i) {
    final now = DateTime.now();
    setState(() {
      preset = i;
      at = switch (i) {
        0 => now.add(const Duration(minutes: 15)),
        1 => now.add(const Duration(minutes: 30)),
        _ => now.add(const Duration(hours: 1)),
      };
    });
  }

  Future<void> save() async {
    if (text.text.trim().isEmpty ||
        !at.isAfter(DateTime.now()) ||
        (repeat == ReminderRepeat.days && days == 0)) {
      setState(
        () => error = 'Nhập nội dung, giờ tương lai và ngày lặp nếu có.',
      );
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.repo.createReminder(
        widget.chat.id,
        text.text.trim(),
        at,
        repeat,
        repeat == ReminderRepeat.days ? days : 0,
        personal: personal,
        pinned: pinned,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          busy = false;
          error = readableError(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      contentPadding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
      backgroundColor: colors.surfaceContainerLowest,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Row(
        children: [
          const AppIconBadge(
            icon: PhosphorIconsRegular.alarm,
            size: 36,
            iconSize: 18,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'Tạo nhắc hẹn',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: text,
                readOnly: busy,
                minLines: 2,
                maxLines: 4,
                maxLength: 300,
                decoration: const InputDecoration(
                  labelText: 'Nội dung nhắc hẹn',
                ),
              ),
              const SizedBox(height: 8),
              IgnorePointer(
                ignoring: busy,
                child: AppSegmentedTabs<bool>(
                  options: {
                    false: widget.chat.type == ChatType.group
                        ? 'Cả nhóm'
                        : 'Cả hai người',
                    true: 'Chỉ mình tôi',
                  },
                  selected: personal,
                  onChanged: (value) => setState(() => personal = value),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  for (final (i, label) in const [
                    '15 phút nữa',
                    '30 phút nữa',
                    '1 giờ nữa',
                  ].indexed) ...[
                    if (i > 0) const SizedBox(width: 6),
                    Expanded(
                      child: Material(
                        color: preset == i
                            ? colors.primaryContainer
                            : colors.surfaceContainer.withValues(alpha: 0.7),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                          side: BorderSide(
                            color: preset == i
                                ? colors.primary
                                : colors.outlineVariant.withValues(alpha: 0.7),
                          ),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: busy ? null : () => shortcut(i),
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(minHeight: 40),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 5,
                                vertical: 8,
                              ),
                              child: Center(
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    label,
                                    maxLines: 1,
                                    softWrap: false,
                                    textAlign: TextAlign.center,
                                    style: theme.textTheme.labelMedium
                                        ?.copyWith(
                                          fontSize: 12.5,
                                          color: preset == i
                                              ? colors.onPrimaryContainer
                                              : colors.onSurfaceVariant,
                                          fontWeight: preset == i
                                              ? FontWeight.w600
                                              : FontWeight.w500,
                                        ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 12),
              AppGroupedCard(
                dividerIndent: 48,
                radius: 12,
                backgroundColor: colors.surfaceContainer.withValues(alpha: 0.6),
                children: [
                  ListTile(
                    dense: true,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 2,
                    ),
                    leading: Icon(
                      PhosphorIconsRegular.clock,
                      size: 19,
                      color: colors.onSurfaceVariant,
                    ),
                    title: const Text('Chọn ngày giờ'),
                    subtitle: Text(
                      _boardDate(at.millisecondsSinceEpoch),
                      style: TextStyle(
                        color: colors.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    trailing: Icon(
                      PhosphorIconsRegular.caretRight,
                      size: 16,
                      color: colors.onSurfaceVariant,
                    ),
                    onTap: busy
                        ? null
                        : () async {
                            final chosen = await _pickBoardTime(context, at);
                            if (mounted && chosen != null) {
                              setState(() {
                                at = chosen;
                                preset = -1;
                              });
                            }
                          },
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          PhosphorIconsRegular.arrowsClockwise,
                          size: 19,
                          color: colors.onSurfaceVariant,
                        ),
                        const SizedBox(width: 14),
                        Text(
                          'Lặp lại',
                          softWrap: false,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: DropdownButtonHideUnderline(
                            child: DropdownButton<ReminderRepeat>(
                              isExpanded: true,
                              alignment: AlignmentDirectional.centerEnd,
                              value: repeat,
                              isDense: true,
                              borderRadius: BorderRadius.circular(12),
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: colors.primary,
                                fontWeight: FontWeight.w600,
                              ),
                              selectedItemBuilder: (context) => [
                                for (final item in ReminderRepeat.values)
                                  Align(
                                    alignment: AlignmentDirectional.centerEnd,
                                    child: Text(
                                      item.label,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                              ],
                              items: [
                                for (final item in ReminderRepeat.values)
                                  DropdownMenuItem(
                                    value: item,
                                    child: Text(
                                      item.label,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                              ],
                              onChanged: busy
                                  ? null
                                  : (value) => setState(
                                      () =>
                                          repeat = value ?? ReminderRepeat.none,
                                    ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (repeat == ReminderRepeat.days) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final (i, label) in [
                      'Thứ Hai',
                      'Thứ Ba',
                      'Thứ Tư',
                      'Thứ Năm',
                      'Thứ Sáu',
                      'Thứ Bảy',
                      'Chủ Nhật',
                    ].indexed)
                      FilterChip(
                        label: Text(label),
                        selected: days & (1 << i) != 0,
                        onSelected: busy
                            ? null
                            : (_) => setState(() => days ^= 1 << i),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Ghim lên đầu trò chuyện'),
                value: pinned,
                onChanged: busy
                    ? null
                    : (value) => setState(() => pinned = value),
              ),
              if (error != null) _BoardError(error!),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: busy ? null : () => Navigator.pop(context),
          child: const Text('Hủy'),
        ),
        FilledButton(
          onPressed: busy ? null : save,
          child: Text(busy ? 'Đang tạo…' : 'Tạo nhắc hẹn'),
        ),
      ],
    );
  }
}

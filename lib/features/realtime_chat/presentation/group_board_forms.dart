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
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Tạo bình chọn'),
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
              decoration: const InputDecoration(labelText: 'Câu hỏi bình chọn'),
            ),
            for (final (i, option) in options.indexed)
              Padding(
                key: ObjectKey(option),
                padding: const EdgeInsets.only(top: 8),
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
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: busy || options.length == 8
                    ? null
                    : () =>
                          setState(() => options.add(TextEditingController())),
                icon: const Icon(PhosphorIconsRegular.plus),
                label: const Text('Thêm lựa chọn'),
              ),
            ),
            const Divider(),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(PhosphorIconsRegular.calendar),
              title: const Text('Thời hạn'),
              subtitle: Text(
                deadline == null
                    ? 'Không thời hạn'
                    : _boardDate(deadline!.millisecondsSinceEpoch),
              ),
              trailing: deadline == null
                  ? null
                  : IconButton(
                      tooltip: 'Bỏ thời hạn',
                      onPressed: busy
                          ? null
                          : () => setState(() => deadline = null),
                      icon: const Icon(PhosphorIconsRegular.x),
                    ),
              onTap: busy
                  ? null
                  : () async {
                      final chosen = await _pickBoardTime(
                        context,
                        deadline ?? DateTime.now().add(const Duration(days: 1)),
                      );
                      if (mounted && chosen != null) {
                        setState(() => deadline = chosen);
                      }
                    },
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Cho chọn nhiều phương án'),
              value: multiple,
              onChanged: busy
                  ? null
                  : (value) => setState(() => multiple = value),
            ),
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
        child: Text(busy ? 'Đang tạo…' : 'Tạo bình chọn'),
      ),
    ],
  );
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
  late bool personal = widget.chat.type == ChatType.direct;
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
        _ => DateTime(now.year, now.month, now.day + 1, 9),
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
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Tạo nhắc hẹn'),
    content: SizedBox(
      width: 480,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: text,
              readOnly: busy,
              minLines: 2,
              maxLines: 4,
              maxLength: 300,
              decoration: const InputDecoration(labelText: 'Nội dung nhắc hẹn'),
            ),
            SegmentedButton<bool>(
              segments: [
                ButtonSegment(
                  value: false,
                  label: Text(
                    widget.chat.type == ChatType.group
                        ? 'Cả nhóm'
                        : 'Cả hai người',
                  ),
                ),
                const ButtonSegment(value: true, label: Text('Chỉ mình tôi')),
              ],
              selected: {personal},
              onSelectionChanged: busy
                  ? null
                  : (selection) => setState(() => personal = selection.first),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 6,
              children: [
                for (final (i, label) in [
                  '15 phút nữa',
                  '30 phút nữa',
                  '9:00 ngày mai',
                ].indexed)
                  ChoiceChip(
                    label: Text(label),
                    selected: preset == i,
                    onSelected: busy ? null : (_) => shortcut(i),
                  ),
              ],
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(PhosphorIconsRegular.clock),
              title: const Text('Chọn ngày giờ'),
              subtitle: Text(_boardDate(at.millisecondsSinceEpoch)),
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
            DropdownButtonFormField<ReminderRepeat>(
              initialValue: repeat,
              decoration: const InputDecoration(labelText: 'Lặp lại'),
              items: [
                for (final item in ReminderRepeat.values)
                  DropdownMenuItem(value: item, child: Text(item.label)),
              ],
              onChanged: busy
                  ? null
                  : (value) =>
                        setState(() => repeat = value ?? ReminderRepeat.none),
            ),
            if (repeat == ReminderRepeat.days)
              Wrap(
                spacing: 6,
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

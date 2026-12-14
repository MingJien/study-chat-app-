import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../data/room_repository.dart';
import '../domain/study_community_contract.dart';
import '../domain/study_room_models.dart';
import 'room_detail_screen.dart';

class CreateRoomScreen extends StatefulWidget {
  const CreateRoomScreen({
    super.key,
    required this.repository,
    required this.currentUserId,
    this.onOpenDiscussion,
    this.onOpenProfile,
    this.onOpenDirectMessage,
    this.loadFriendUids,
  });

  final RoomRepository repository;
  final String currentUserId;
  final OpenRoomDiscussion? onOpenDiscussion;
  final OpenUserProfile? onOpenProfile;
  final OpenDirectMessage? onOpenDirectMessage;
  final Future<Set<String>> Function()? loadFriendUids;

  @override
  State<CreateRoomScreen> createState() => _CreateRoomScreenState();
}

class _CreateRoomScreenState extends State<CreateRoomScreen> {
  final _formKey = GlobalKey<FormState>();
  final _roomName = TextEditingController();
  final _subject = TextEditingController();
  final _description = TextEditingController();
  bool _submitted = false;
  bool _discoverable = true;

  @override
  void dispose() {
    _roomName.dispose();
    _subject.dispose();
    _description.dispose();
    super.dispose();
  }

  int _length(String value) => widget.repository.supportsDiscovery
      ? value.trim().length
      : value.characters.length;

  String? _validateRoomName(String? value) {
    final name = (value ?? '').trim();
    if (name.isEmpty) return 'Nhập tên phòng.';
    if (_length(name) > 60) return 'Tên phòng tối đa 60 ký tự.';
    return null;
  }

  Future<void> _createRoom() async {
    if (_submitted || !_formKey.currentState!.validate()) return;
    setState(() => _submitted = true);

    final repository = widget.repository;
    final StudyRoom room;
    try {
      room = await repository.createRoomAsync(
        CreateRoomInput(
          roomName: _roomName.text,
          subject: _subject.text,
          description: _description.text,
          ownerId: widget.currentUserId,
          discoverable: _discoverable,
        ),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _submitted = false);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              error is RoomMembershipException
                  ? error.message
                  : 'Không thể tạo phòng. Vui lòng thử lại.',
            ),
          ),
        );
      return;
    }

    if (!mounted) return;
    if (_discoverable &&
        repository.supportsDiscovery &&
        !repository.isDiscoverable(room.roomId)) {
      await showDialog<void>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: const Text('Đã tạo phòng'),
          content: const Text(
            'Máy chủ chưa cho đăng phòng lên Khám phá. Bạn vẫn có thể mời bằng mã phòng và bật lại Khám phá trong thông tin phòng.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog),
              child: const Text('Mở phòng'),
            ),
          ],
        ),
      );
      if (!mounted) return;
    }
    FocusScope.of(context).unfocus();
    Navigator.of(context).pushReplacement<void, void>(
      MaterialPageRoute(
        builder: (context) => RoomDetailScreen(
          room: room,
          repository: repository,
          currentUserId: widget.currentUserId,
          onOpenDiscussion: widget.onOpenDiscussion,
          onOpenProfile: widget.onOpenProfile,
          onOpenDirectMessage: widget.onOpenDirectMessage,
          loadFriendUids: widget.loadFriendUids,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Tạo phòng')),
      body: SafeArea(
        child: Form(
          key: _formKey,
          autovalidateMode: AutovalidateMode.onUserInteraction,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
            children: [
              Text(
                'Tạo không gian thảo luận theo lĩnh vực và chia sẻ mã phòng cho bạn bè.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _roomName,
                decoration: const InputDecoration(
                  labelText: 'Tên phòng',
                  prefixIcon: Icon(PhosphorIconsRegular.doorOpen, size: 19),
                ),
                textCapitalization: TextCapitalization.sentences,
                textInputAction: TextInputAction.next,
                validator: _validateRoomName,
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _subject,
                decoration: const InputDecoration(
                  labelText: 'Lĩnh vực',
                  prefixIcon: Icon(PhosphorIconsRegular.bookOpen, size: 19),
                ),
                textCapitalization: TextCapitalization.sentences,
                textInputAction: TextInputAction.next,
                validator: (value) => _length(value ?? '') > 60
                    ? 'Lĩnh vực tối đa 60 ký tự.'
                    : null,
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _description,
                decoration: const InputDecoration(
                  labelText: 'Mô tả',
                  hintText: 'Không bắt buộc',
                  prefixIcon: Icon(
                    PhosphorIconsRegular.textAlignLeft,
                    size: 19,
                  ),
                  alignLabelWithHint: true,
                ),
                textCapitalization: TextCapitalization.sentences,
                minLines: 3,
                maxLines: 5,
                validator: (value) => _length(value ?? '') > 200
                    ? 'Mô tả tối đa 200 ký tự.'
                    : null,
              ),
              if (widget.repository.supportsDiscovery)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Hiện trong Khám phá'),
                  subtitle: const Text(
                    'Mọi tài khoản có thể xem thông tin phòng và gửi yêu cầu tham gia.',
                  ),
                  value: _discoverable,
                  onChanged: _submitted
                      ? null
                      : (value) => setState(() => _discoverable = value),
                ),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: _submitted ? null : _createRoom,
                child: const Text('Tạo phòng'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

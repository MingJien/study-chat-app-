import 'dart:convert';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../features/realtime_chat/data/chat_repository.dart';
import '../features/realtime_chat/domain/chat.dart';
import '../features/realtime_chat/presentation/chat_widgets.dart';

class EditStudentProfile extends StatefulWidget {
  const EditStudentProfile(this.repo, this.profile, {super.key});
  final ChatRepository repo;
  final Map<String, dynamic> profile;

  @override
  State<EditStudentProfile> createState() => _EditStudentProfileState();
}

class _EditStudentProfileState extends State<EditStudentProfile> {
  final form = GlobalKey<FormState>();
  late final controllers = {
    for (final key in ['displayName', 'className', 'description', 'bio'])
      key: TextEditingController(text: widget.profile[key] as String? ?? ''),
  };
  late final savedPhoto = widget.repo.value('profilePhotos/${widget.repo.uid}');
  String? picture, error;
  bool busy = false, removePhoto = false;

  @override
  void dispose() {
    for (final controller in controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> selectPhoto() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final file = await FilePicker.pickFile(type: FileType.image);
      if (file == null) return;
      final size = await file.length();
      if (size == null || size < 1 || size > 8 * 1024 * 1024) {
        throw const ChatFailure('Chọn ảnh dung lượng tối đa 8 MB.');
      }
      final buffer = await ui.ImmutableBuffer.fromUint8List(
        await file.readAsBytes(),
      );
      final codec = await ui.instantiateImageCodecWithSize(
        buffer,
        getTargetSize: (width, height) => width >= height
            ? ui.TargetImageSize(width: width > 160 ? 160 : width)
            : ui.TargetImageSize(height: height > 160 ? 160 : height),
      );
      try {
        final frame = await codec.getNextFrame();
        try {
          final png = await frame.image.toByteData(
            format: ui.ImageByteFormat.png,
          );
          if (png == null) {
            throw const ChatFailure('Không đọc được ảnh đã chọn.');
          }
          final encoded = base64Encode(
            png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes),
          );
          if (encoded.length > 150000) {
            throw const ChatFailure('Ảnh đại diện quá lớn sau khi xử lý.');
          }
          if (!mounted) return;
          setState(() {
            picture = encoded;
            removePhoto = false;
          });
        } finally {
          frame.image.dispose();
        }
      } finally {
        codec.dispose();
      }
    } catch (e) {
      if (mounted) {
        setState(
          () => error = e is ChatFailure
              ? e.message
              : 'Không đọc được ảnh đã chọn.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> save() async {
    if (!form.currentState!.validate()) return;
    setState(() {
      busy = true;
      error = null;
    });
    final repo = widget.repo;
    final uid = repo.uid;
    final name = controllers['displayName']!.text.trim();
    try {
      await repo.rest.request(uid, 'PATCH', '', {
        for (final entry in controllers.entries)
          'profiles/$uid/${entry.key}': entry.value.text.trim().isEmpty
              ? null
              : entry.value.text.trim(),
        if (picture != null || removePhoto) 'profilePhotos/$uid': picture,
      });
      if (name != repo.auth.currentUser?.displayName) {
        await repo.auth.currentUser?.updateDisplayName(name);
      }
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) setState(() => error = readableError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Chỉnh sửa hồ sơ')),
    body: SafeArea(
      child: Form(
        key: form,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            StreamBuilder(
              stream: savedPhoto,
              builder: (context, snapshot) {
                final encoded =
                    picture ?? (removePhoto ? null : snapshot.data as String?);
                return Column(
                  children: [
                    ChatAvatar(
                      controllers['displayName']!.text,
                      encodedPhoto: encoded,
                      radius: 44,
                    ),
                    TextButton.icon(
                      onPressed: busy ? null : selectPhoto,
                      icon: const Icon(Icons.photo_camera_outlined),
                      label: const Text('Chọn ảnh từ máy'),
                    ),
                    if (encoded != null)
                      TextButton(
                        onPressed: busy
                            ? null
                            : () => setState(() {
                                removePhoto = true;
                                picture = null;
                              }),
                        child: const Text('Xóa ảnh đại diện'),
                      ),
                  ],
                );
              },
            ),
            for (final (key, label, limit) in [
              ('displayName', 'Tên hiển thị', 50),
              ('className', 'Lớp học', 50),
              ('description', 'Mô tả ngắn', 100),
              ('bio', 'Giới thiệu', 150),
            ]) ...[
              const SizedBox(height: 12),
              TextFormField(
                enabled: !busy,
                controller: controllers[key],
                maxLength: limit,
                maxLines: key == 'bio' ? 3 : 1,
                decoration: InputDecoration(labelText: label),
                validator: key == 'displayName'
                    ? (text) => text == null || text.trim().isEmpty
                          ? 'Nhập tên hiển thị.'
                          : null
                    : null,
              ),
            ],
            if (error != null)
              Text(
                error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: busy ? null : save,
              child: Text(busy ? 'Đang xử lý…' : 'Lưu hồ sơ'),
            ),
          ],
        ),
      ),
    ),
  );
}

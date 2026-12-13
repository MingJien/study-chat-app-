import 'dart:convert';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../features/auth_contacts/data/profile_identity.dart';
import '../features/auth_contacts/domain/models.dart';
import '../features/realtime_chat/data/chat_repository.dart';
import '../features/realtime_chat/domain/chat.dart';
import '../features/realtime_chat/presentation/chat_widgets.dart';
import 'legacy_profile_projection.dart';

class EditStudentProfile extends StatefulWidget {
  const EditStudentProfile(this.repo, this.profile, {super.key});
  final ChatRepository repo;
  final Map<String, dynamic> profile;

  @override
  State<EditStudentProfile> createState() => _EditStudentProfileState();
}

class _EditStudentProfileState extends State<EditStudentProfile> {
  final form = GlobalKey<FormState>();
  late final originalId =
      widget.profile['publicId'] as String? ??
      defaultProfileId(widget.repo.uid);
  late final publicId = TextEditingController(text: originalId);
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
    publicId.dispose();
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
          if (encoded.length > 140000) {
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
    final newId = publicId.text.trim() == originalId
        ? null
        : normalizeProfileId(publicId.text);
    try {
      final edits = <String, Object?>{
        'uid': uid,
        'publicId': ?newId,
        for (final entry in controllers.entries)
          entry.key: entry.value.text.trim().isEmpty
              ? null
              : entry.value.text.trim(),
      };
      for (var attempt = 0; attempt < 2; attempt++) {
        final raw = fields(
          await repo.rest.request(uid, 'GET', 'profiles/$uid'),
        );
        if (repo.auth.currentUser?.uid != uid) {
          throw const ChatFailure('Phiên đăng nhập đã thay đổi.');
        }
        final updates = legacyProfileUpdatePaths(uid, raw, edits);
        if (picture != null || removePhoto) {
          updates['profilePhotos/$uid'] = picture;
        }
        try {
          await repo.rest.request(uid, 'PATCH', '', updates);
          break;
        } on ChatFailure catch (error) {
          if (error.message != 'Bạn không có quyền thực hiện thao tác này.') {
            rethrow;
          }
          final limit = profileChangeLimitMessage(raw, name, newId);
          if (limit != null) throw ChatFailure(limit);
          if (newId != null) {
            final claim = await repo.rest.request(
              uid,
              'GET',
              'profileIds/$newId',
            );
            if (claim != null && claim != uid) {
              throw const ChatFailure('ID này đã được sử dụng.');
            }
          }
          if (attempt == 1) rethrow;
        }
      }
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
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Chỉnh sửa hồ sơ')),
      body: SafeArea(
        child: Form(
          key: form,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
            children: [
              StreamBuilder(
                stream: savedPhoto,
                builder: (context, snapshot) {
                  final encoded =
                      picture ??
                      (removePhoto ? null : snapshot.data as String?);
                  final theme = Theme.of(context);
                  final colors = theme.colorScheme;
                  final cardBg = theme.brightness == Brightness.dark
                      ? colors.surfaceContainerLow
                      : colors.surfaceContainerLowest;
                  return Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: cardBg,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: colors.outlineVariant),
                    ),
                    child: Column(
                      children: [
                        ChatAvatar(
                          controllers['displayName']!.text,
                          encodedPhoto: encoded,
                          radius: 44,
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          alignment: WrapAlignment.center,
                          children: [
                            OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size(48, 40),
                              ),
                              onPressed: busy ? null : selectPhoto,
                              icon: const Icon(
                                PhosphorIconsRegular.camera,
                                size: 17,
                              ),
                              label: const Text('Chọn ảnh từ máy'),
                            ),
                            if (encoded != null)
                              TextButton(
                                style: TextButton.styleFrom(
                                  foregroundColor: colors.error,
                                ),
                                onPressed: busy
                                    ? null
                                    : () => setState(() {
                                        removePhoto = true;
                                        picture = null;
                                      }),
                                child: const Text('Xóa ảnh đại diện'),
                              ),
                          ],
                        ),
                      ],
                    ),
                  );
                },
              ),
              const SizedBox(height: 6),
              TextFormField(
                enabled: !busy,
                controller: publicId,
                autocorrect: false,
                validator: (value) => value?.trim() == originalId
                    ? null
                    : ProfileValidation.publicId(value ?? ''),
                decoration: const InputDecoration(
                  labelText: 'Username',
                  prefixText: '@',
                  helperText: 'Tối đa 2 lần đổi trong 30 ngày.',
                ),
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
                  decoration: InputDecoration(
                    labelText: label,
                    helperText: key == 'displayName'
                        ? 'Tối đa 3 lần đổi trong 30 ngày.'
                        : null,
                  ),
                  validator: key == 'displayName'
                      ? (text) => text == null || text.trim().isEmpty
                            ? 'Nhập tên hiển thị.'
                            : null
                      : null,
                ),
              ],
              if (error != null)
                Semantics(
                  container: true,
                  liveRegion: true,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                ),
              const SizedBox(height: 16),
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
}

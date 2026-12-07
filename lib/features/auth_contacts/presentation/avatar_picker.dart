import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:image_picker/image_picker.dart';

import '../domain/models.dart';

const int _avatarSize = 160;

Future<String?> pickStudentAvatar() async {
  final source = await ImagePicker().pickImage(
    source: ImageSource.gallery,
    maxWidth: 512,
    maxHeight: 512,
    imageQuality: 85,
    requestFullMetadata: false,
  );
  if (source == null) return null;
  if (await source.length() > 5 * 1024 * 1024) {
    throw const AuthContactsException(
      'avatar-too-large',
      'Ảnh quá lớn. Hãy chọn ảnh dưới 5 MB.',
    );
  }
  final buffer = await ui.ImmutableBuffer.fromUint8List(
    await source.readAsBytes(),
  );
  try {
    final descriptor = await ui.ImageDescriptor.encoded(buffer);
    try {
      final landscape = descriptor.width >= descriptor.height;
      final codec = await descriptor.instantiateCodec(
        targetWidth: landscape ? math.min(512, descriptor.width) : null,
        targetHeight: landscape ? null : math.min(512, descriptor.height),
      );
      try {
        final frame = await codec.getNextFrame();
        try {
          return await _encodeSquare(frame.image);
        } finally {
          frame.image.dispose();
        }
      } finally {
        codec.dispose();
      }
    } finally {
      descriptor.dispose();
    }
  } finally {
    buffer.dispose();
  }
}

Future<String> _encodeSquare(ui.Image original) async {
  final size = math.min(original.width, original.height).toDouble();
  final crop = ui.Rect.fromCenter(
    center: ui.Offset(original.width / 2, original.height / 2),
    width: size,
    height: size,
  );
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  const area = ui.Rect.fromLTWH(0, 0, _avatarSize * 1.0, _avatarSize * 1.0);
  canvas.drawImageRect(
    original,
    crop,
    area,
    ui.Paint()..filterQuality = ui.FilterQuality.medium,
  );
  final picture = recorder.endRecording();
  try {
    final thumbnail = await picture.toImage(_avatarSize, _avatarSize);
    try {
      final png = await thumbnail.toByteData(format: ui.ImageByteFormat.png);
      final encoded = png == null
          ? ''
          : base64Encode(
              png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes),
            );
      if (!ProfileValidation.isAvatarPhoto(encoded)) {
        throw const AuthContactsException(
          'avatar-invalid',
          'Không thể tạo ảnh đại diện từ ảnh này.',
        );
      }
      return encoded;
    } finally {
      thumbnail.dispose();
    }
  } finally {
    picture.dispose();
  }
}

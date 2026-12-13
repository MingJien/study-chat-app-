import 'dart:convert';

import 'package:flutter/foundation.dart';

@immutable
class AuthIdentity {
  const AuthIdentity({
    required this.uid,
    required this.email,
    this.displayName,
    this.emailVerified = false,
  });
  final String uid;
  final String email;
  final String? displayName;
  final bool emailVerified;
}

@immutable
class StudentProfile {
  const StudentProfile({
    required this.uid,
    required this.displayName,
    required this.email,
    this.avatarId = 'avatar_01',
    this.className = '',
    this.bio = '',
    this.publicId,
  });
  final String uid;
  final String displayName;
  final String email;
  final String avatarId;
  final String className;
  final String bio;
  final String? publicId;
  String get handle => publicId ?? defaultProfileId(uid);

  factory StudentProfile.fromMap(String uid, Map<Object?, Object?> data) =>
      StudentProfile(
        uid: uid,
        displayName: data['displayName'] as String? ?? '',
        email: data['email'] as String? ?? '',
        avatarId: data['avatarId'] as String? ?? 'avatar_01',
        className: data['className'] as String? ?? '',
        bio: data['bio'] as String? ?? '',
        publicId: data['publicId'] as String?,
      );

  Map<String, Object> toMap() => {
    'uid': uid,
    'displayName': displayName,
    'email': email,
    'avatarId': avatarId,
    'className': className,
    'bio': bio,
    'publicId': ?publicId,
  };
}

@immutable
class Contact {
  const Contact({required this.profile, required this.updatedAt});
  final StudentProfile profile;
  final int updatedAt;
}

class ContactsSnapshot {
  const ContactsSnapshot(this.contacts, {required this.isCached});
  final List<Contact> contacts;
  final bool isCached;
}

class AuthContactsException implements Exception {
  const AuthContactsException(this.code, this.message);
  final String code;
  final String message;
  @override
  String toString() => message;
}

class ProfileDraft {
  const ProfileDraft({
    required this.displayName,
    required this.avatarId,
    this.className = '',
    this.bio = '',
    this.photoChange,
    this.publicId,
  });
  final String displayName;
  final String avatarId;
  final String className;
  final String bio;
  final AvatarPhotoChange? photoChange;
  final String? publicId;
}

String defaultProfileId(String uid) => 'id_$uid';

String normalizeProfileId(String value) =>
    value.trim().replaceFirst(RegExp(r'^@'), '').toLowerCase();

/// A null image removes the photo. A null change keeps the saved photo.
class AvatarPhotoChange {
  const AvatarPhotoChange(this.pngBase64);
  final String? pngBase64;
}

abstract final class ProfileValidation {
  static final _publicId = RegExp(r'^[a-z0-9_]{4,24}$');

  static String? publicId(String value) {
    final id = normalizeProfileId(value);
    return _publicId.hasMatch(id) && !id.startsWith('id_')
        ? null
        : 'Dùng 4–24 chữ không dấu, số hoặc dấu _, tránh tiền tố id_.';
  }

  static const avatarIds = ['avatar_01', 'avatar_02', 'avatar_03', 'avatar_04'];
  static const maxAvatarPhotoLength = 140000;
  static final _pngBase64 = RegExp(r'^iVBORw0KGgo[A-Za-z0-9+/]*={0,2}$');

  static bool isAvatarPhoto(String value) {
    if (value.length < 36 ||
        value.length > maxAvatarPhotoLength ||
        value.length % 4 != 0 ||
        !_pngBase64.hasMatch(value)) {
      return false;
    }
    final header = ByteData.sublistView(base64Decode(value.substring(0, 32)));
    final width = header.getUint32(16);
    final height = header.getUint32(20);
    return header.getUint32(12) == 0x49484452 &&
        width >= 1 &&
        width <= 160 &&
        height >= 1 &&
        height <= 160;
  }

  static String? name(String? value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return 'Vui lòng nhập họ tên.';
    if (text.runes.length > 50) return 'Họ tên tối đa 50 ký tự.';
    return null;
  }

  static String? email(String? value) {
    final text = value?.trim() ?? '';
    if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(text)) {
      return 'Vui lòng nhập email hợp lệ.';
    }
    return null;
  }

  static const passwordHint = 'Ít nhất 6 ký tự, gồm chữ và số.';
  static final _passwordLetter = RegExp(r'\p{L}', unicode: true);
  static final _passwordDigit = RegExp(r'[0-9]');

  static String? password(String? value) {
    final text = value ?? '';
    final missing = 6 - text.runes.length;
    if (missing > 0) return 'Cần điền thêm $missing ký tự.';
    if (!_passwordLetter.hasMatch(text) || !_passwordDigit.hasMatch(text)) {
      return 'Mật khẩu phải có cả chữ và số.';
    }
    return null;
  }

  static String? className(String? value) =>
      (value?.trim().runes.length ?? 0) > 50 ? 'Lớp tối đa 50 ký tự.' : null;

  static String? bio(String? value) => (value?.trim().runes.length ?? 0) > 150
      ? 'Giới thiệu tối đa 150 ký tự.'
      : null;

  static void validateDraft(ProfileDraft draft, {String? preservedAvatarId}) {
    final photo = draft.photoChange?.pngBase64;
    final error =
        name(draft.displayName) ??
        (draft.publicId == null ? null : publicId(draft.publicId!)) ??
        className(draft.className) ??
        bio(draft.bio) ??
        (avatarIds.contains(draft.avatarId) ||
                (preservedAvatarId == draft.avatarId &&
                    draft.avatarId.isNotEmpty &&
                    draft.avatarId.length <= 64)
            ? null
            : 'Ảnh đại diện không hợp lệ.') ??
        (photo == null || isAvatarPhoto(photo)
            ? null
            : 'Ảnh đại diện vượt giới hạn hoặc không đọc được.');
    if (error != null) throw AuthContactsException('invalid-profile', error);
  }
}

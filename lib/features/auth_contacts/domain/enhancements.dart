import 'models.dart';

abstract interface class StudentAvatarPhotos {
  bool get supportsAvatarPhotos;
  Stream<String?> watchAvatarPhoto(String uid);
}

abstract interface class AvatarPhotoStore {
  Stream<String?> watchAvatarPhoto(String uid);
  Future<void> updateProfileWithPhoto(
    StudentProfile profile,
    AvatarPhotoChange change,
  );
}

/// Additive TV1 capabilities; the original AuthContactsApi is unchanged.
abstract interface class AuthContactsEnhancements {
  bool get supportsAccountSecurity;
  bool get supportsContactPreferences;
  Future<EmailOtpChallenge> requestEmailOtp(String email);
  Future<void> signInWithEmailOtp(EmailOtpChallenge challenge, String code);
  Future<void> requestPasswordReset(String email);
  Future<void> requestEmailVerification();
  Future<AuthIdentity> refreshAccount();
  Future<void> changePassword(String currentPassword, String newPassword);
  Stream<Map<String, ContactPreference>> watchContactPreferences();
  Future<Map<String, ContactPreference>> getContactPreferences();
  Future<void> saveContactPreference(
    String contactUid, {
    bool? favorite,
    String? note,
  });
}

abstract interface class AccountSecurityGateway {
  Future<void> signInWithCustomToken(String token);
  Future<void> reloadCurrentUser();
  Future<void> changePassword(String currentPassword, String newPassword);
}

abstract interface class AccountEmailGateway {
  Future<EmailOtpChallenge> requestOtp(String email);
  Future<String> verifyOtp(EmailOtpChallenge challenge, String code);
  Future<void> requestPasswordReset(String email);
  Future<void> requestVerification();
  void close();
}

abstract interface class VerifiedRegistrationApi {
  Future<EmailOtpChallenge> requestRegistrationCode(String email);
  Future<void> completeRegistration(
    EmailOtpChallenge challenge,
    String code,
    String name,
    String password,
  );
}

abstract interface class RegistrationEmailGateway {
  Future<EmailOtpChallenge> requestRegistrationCode(String email);
  Future<String> confirmRegistration(
    EmailOtpChallenge challenge,
    String code,
    String name,
    String password,
  );
}

class EmailOtpChallenge {
  const EmailOtpChallenge({
    required this.id,
    required this.email,
    required this.expiresAt,
    required this.resendAt,
  });
  final String id;
  final String email;
  final DateTime expiresAt;
  final DateTime resendAt;
}

class ContactPreference {
  const ContactPreference({this.favorite = false, this.note = ''});
  final bool favorite;
  final String note;
}

abstract interface class ContactPreferenceStore {
  Future<Map<String, ContactPreference>> readPreferences(String ownerUid);
  Future<void> savePreference(
    String ownerUid,
    String contactUid, {
    bool? favorite,
    String? note,
  });
  Future<void> deletePreference(String ownerUid, String contactUid);
}

String foldStudentText(String value) {
  var result = value.toLowerCase();
  const groups = {
    'a': 'àáạảãâầấậẩẫăằắặẳẵ',
    'e': 'èéẹẻẽêềếệểễ',
    'i': 'ìíịỉĩ',
    'o': 'òóọỏõôồốộổỗơờớợởỡ',
    'u': 'ùúụủũưừứựửữ',
    'y': 'ỳýỵỷỹ',
    'd': 'đ',
  };
  for (final entry in groups.entries) {
    result = result.replaceAll(RegExp('[${entry.value}]'), entry.key);
  }
  return result.replaceAll(RegExp(r'[\u0300-\u036f]'), '').trim();
}

abstract final class ProfileQrCodec {
  static bool validUid(String uid) =>
      uid.isNotEmpty &&
      uid.length <= 128 &&
      !RegExp(r'[.#$\[\]/\x00-\x20\x7f]').hasMatch(uid);
  static String encode(String uid) {
    if (!validUid(uid)) {
      throw const AuthContactsException(
        'invalid-qr',
        'UID hồ sơ không hợp lệ.',
      );
    }
    return Uri(
      scheme: 'classroomchat',
      host: 'student',
      pathSegments: [uid],
      queryParameters: {'v': '1'},
    ).toString();
  }

  static String decode(String text) {
    final uri = Uri.tryParse(text.trim());
    if (text.length > 512 ||
        uri == null ||
        uri.scheme != 'classroomchat' ||
        uri.host != 'student' ||
        uri.hasPort ||
        uri.userInfo.isNotEmpty ||
        uri.fragment.isNotEmpty ||
        uri.pathSegments.length != 1 ||
        uri.queryParameters.length != 1 ||
        uri.queryParametersAll['v']?.length != 1 ||
        uri.queryParameters['v'] != '1' ||
        !validUid(uri.pathSegments.single)) {
      throw const AuthContactsException(
        'invalid-qr',
        'Mã QR không phải hồ sơ bạn học hợp lệ.',
      );
    }
    return uri.pathSegments.single;
  }
}

abstract final class ProfileShareLink {
  static String encode(String uid, Uri base, String configured) {
    final web = _isWeb(base) ? base : Uri.tryParse(configured);
    if (web != null && _isWeb(web)) {
      return web
          .replace(queryParameters: {'invite': uid}, fragment: '')
          .toString();
    }
    return ProfileQrCodec.encode(uid);
  }

  static bool _isWeb(Uri uri) =>
      (uri.scheme == 'https' || uri.scheme == 'http') &&
      uri.host.isNotEmpty &&
      uri.userInfo.isEmpty;

  static String? decode(Uri uri) {
    if (uri.scheme == 'classroomchat') {
      try {
        return ProfileQrCodec.decode(uri.toString());
      } on AuthContactsException {
        return null;
      }
    }
    if (!_isWeb(uri) || uri.queryParameters.containsKey('joinRoom')) {
      return null;
    }
    final uid = uri.queryParametersAll['invite'];
    return uid?.length == 1 && ProfileQrCodec.validUid(uid!.single)
        ? uid.single
        : null;
  }
}

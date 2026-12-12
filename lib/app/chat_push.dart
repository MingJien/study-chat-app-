import 'dart:async';

import 'package:firebase_database/firebase_database.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ChatPush {
  ChatPush(this.db, this.uid, this.onOpen);

  static bool get available =>
      !kIsWeb &&
      defaultTargetPlatform == TargetPlatform.android &&
      !const bool.fromEnvironment('FIREBASE_EMULATOR', defaultValue: true);

  final FirebaseDatabase db;
  final String uid;
  final void Function(String, bool, {String? messageId}) onOpen;
  final _prefs = SharedPreferencesAsync();
  FirebaseMessaging get _messaging => FirebaseMessaging.instance;
  StreamSubscription<String>? _tokenChanges;
  StreamSubscription<RemoteMessage>? _opens;
  DatabaseReference? _device;
  bool _stopped = false;

  void _open(RemoteMessage message) {
    final cid = message.data['cid'];
    final roomInvite = message.data['kind'] == 'invitation';
    if (_stopped || message.data['uid'] != uid || cid is! String) return;
    if (!cid.startsWith('room_') && !cid.startsWith('dm_')) return;
    final candidate = message.data['messageId'];
    final messageId =
        message.data['kind'] == 'message' &&
            candidate is String &&
            candidate.isNotEmpty &&
            candidate.length <= 200 &&
            !RegExp(r'[.#$/\[\]\x00-\x1F\x7F]').hasMatch(candidate)
        ? candidate
        : null;
    onOpen(cid, roomInvite, messageId: messageId);
  }

  Future<void> start() async {
    _opens = FirebaseMessaging.onMessageOpenedApp.listen(_open);
    try {
      final initial = await _messaging.getInitialMessage();
      if (initial != null) _open(initial);
      if (_stopped) return;
      final permission = await _messaging.requestPermission();
      if (_stopped ||
          permission.authorizationStatus != AuthorizationStatus.authorized) {
        return;
      }
      final key = 'study-chat-installation/${db.app.options.projectId}';
      var installation = await _prefs.getString(key);
      if (_stopped) return;
      if (installation == null) {
        installation = db.ref().push().key!;
        await _prefs.setString(key, installation);
      }
      if (_stopped) return;
      _device = db.ref('pushDevices/$uid/$installation');
      // The Admin multicast API targets FCM tokens. FIDs use a different API.
      // ignore: deprecated_member_use
      _tokenChanges = _messaging.onTokenRefresh.listen(
        _register,
        onError: (Object _) {},
      );
      // ignore: deprecated_member_use
      final token = await _messaging.getToken();
      if (token != null) await _register(token);
    } catch (error) {
      debugPrint(
        'Study Chat push registration unavailable (${error.runtimeType}).',
      );
    }
  }

  Future<void> _register(String token) async {
    if (_stopped) return;
    try {
      await _device?.set({'token': token, 'updatedAt': ServerValue.timestamp});
    } catch (error) {
      debugPrint(
        'Study Chat push token update unavailable (${error.runtimeType}).',
      );
    }
  }

  void close() {
    _stopped = true;
    unawaited(_tokenChanges?.cancel());
    unawaited(_opens?.cancel());
  }

  Future<void> signOut() async {
    close();
    Future<void> attempt(Future<void> Function() action) async {
      try {
        await action().timeout(const Duration(seconds: 2));
      } catch (_) {
        // A disconnected device may be unable to revoke its registration immediately.
      }
    }

    final device = _device;
    await Future.wait([
      if (device != null) attempt(device.remove),
      // ignore: deprecated_member_use
      attempt(_messaging.deleteToken),
    ]);
  }
}

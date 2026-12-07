import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class HomeBannerStore extends ChangeNotifier {
  HomeBannerStore._();

  static final HomeBannerStore instance = HomeBannerStore._();

  final Map<String, Uint8List?> _cache = {};
  final Set<String> _loaded = {};

  static String storageKey(String uid) => 'home_banner_photo_$uid';

  Uint8List? peek(String uid) => _cache[uid];

  Future<Uint8List?> load(String uid) async {
    if (_loaded.contains(uid)) return _cache[uid];
    try {
      final prefs = await SharedPreferences.getInstance();
      final encoded = prefs.getString(storageKey(uid));
      final decoded = encoded == null || encoded.isEmpty
          ? null
          : base64Decode(encoded);
      _cache[uid] = decoded;
      _loaded.add(uid);
      notifyListeners();
      return decoded;
    } catch (_) {
      return _cache[uid];
    }
  }

  Future<void> save(String uid, Uint8List? bytes) async {
    final normalized = (bytes == null || bytes.isEmpty) ? null : bytes;
    _cache[uid] = normalized;
    _loaded.add(uid);
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      if (normalized == null) {
        await prefs.remove(storageKey(uid));
      } else {
        await prefs.setString(storageKey(uid), base64Encode(normalized));
      }
    } catch (_) {
      // Ignore storage errors in preview or test environments without prefs.
    }
  }

  @visibleForTesting
  void clearMemoryCache() {
    _cache.clear();
    _loaded.clear();
  }
}

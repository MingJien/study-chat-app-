import 'package:flutter/foundation.dart';

class AppSessionController extends ChangeNotifier {
  AppSessionController({String? initialUserId})
    : _currentUserId = initialUserId;

  String? _currentUserId;

  String? get currentUserId => _currentUserId;

  bool get isAuthenticated => (_currentUserId ?? '').trim().isNotEmpty;

  void signIn(String uid) {
    final trimmed = uid.trim();
    if (trimmed.isEmpty || _currentUserId == trimmed) return;
    _currentUserId = trimmed;
    notifyListeners();
  }

  Future<void> signOut() async {
    if (_currentUserId == null) return;
    _currentUserId = null;
    notifyListeners();
  }
}

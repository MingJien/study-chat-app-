import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../features/study_community/study_community.dart';

class SharedPreferencesThemeModeStore implements ThemeModeStore {
  static const String storageKey = 'study_chat_theme_mode';

  @override
  Future<ThemeMode?> loadThemeMode() async {
    final prefs = await SharedPreferences.getInstance();
    final value = prefs.getString(storageKey);
    return switch (value) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      'system' => ThemeMode.system,
      _ => null,
    };
  }

  @override
  Future<void> saveThemeMode(ThemeMode mode) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(storageKey, mode.name);
  }
}

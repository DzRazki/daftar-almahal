// Flutter 3.50 marks the umbrella material import deprecated; Locale and
// ValueNotifier remain available while the app completes its SDK migration.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Stores the user's language choice. "system" follows the device language;
/// unsupported device languages fall back to Arabic through MaterialApp.
class AppLocale {
  AppLocale._();

  static const _preferenceKey = 'metjari_app_language';
  static const _chosenKey = 'metjari_language_chosen';

  /// True once the user has picked a language (first launch only shows the picker).
  static bool hasChosen = false;
  static final ValueNotifier<String> language = ValueNotifier<String>('system');

  static Locale? get locale {
    switch (language.value) {
      case 'ar':
        return const Locale('ar');
      case 'fr':
        return const Locale('fr');
      case 'en':
        return const Locale('en');
      default:
        return null;
    }
  }

  static Future<void> initialize() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_preferenceKey) ?? 'system';
    language.value = const {'system', 'ar', 'fr', 'en'}.contains(saved)
        ? saved
        : 'system';
    hasChosen = (prefs.getBool(_chosenKey) ?? false) || language.value != 'system';
  }

  static Future<void> setLanguage(String value) async {
    if (!const {'system', 'ar', 'fr', 'en'}.contains(value)) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_preferenceKey, value);
    await prefs.setBool(_chosenKey, true);
    language.value = value;
  }
}

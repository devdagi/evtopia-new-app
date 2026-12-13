import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../core/i18n/app_strings.dart';

const _themeModeKey = 'app_theme_mode';

enum AppThemePreference {
  system,
  light,
  dark;

  String get label => switch (this) {
        AppThemePreference.system => 'System'.tr,
        AppThemePreference.light => 'Light'.tr,
        AppThemePreference.dark => 'Dark'.tr,
      };

  IconData get icon => switch (this) {
        AppThemePreference.system => Icons.brightness_auto_rounded,
        AppThemePreference.light => Icons.light_mode_rounded,
        AppThemePreference.dark => Icons.dark_mode_rounded,
      };

  ThemeMode get themeMode => switch (this) {
        AppThemePreference.system => ThemeMode.system,
        AppThemePreference.light => ThemeMode.light,
        AppThemePreference.dark => ThemeMode.dark,
      };

  static AppThemePreference fromThemeMode(ThemeMode mode) => switch (mode) {
        ThemeMode.light => AppThemePreference.light,
        ThemeMode.dark => AppThemePreference.dark,
        ThemeMode.system => AppThemePreference.system,
      };
}

class ThemeModeNotifier extends StateNotifier<ThemeMode> {
  ThemeModeNotifier() : super(ThemeMode.system) {
    _loadSavedTheme();
  }

  AppThemePreference get preference => AppThemePreference.fromThemeMode(state);

  Future<void> _loadSavedTheme() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_themeModeKey);
      if (saved == null) return;
      state = AppThemePreference.values
          .byName(saved)
          .themeMode;
    } catch (_) {
      // Keep default system theme.
    }
  }

  Future<void> setPreference(AppThemePreference preference) async {
    state = preference.themeMode;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_themeModeKey, preference.name);
  }
}

final themeModeProvider =
    StateNotifierProvider<ThemeModeNotifier, ThemeMode>((ref) {
  return ThemeModeNotifier();
});

final themePreferenceProvider = Provider<AppThemePreference>((ref) {
  return AppThemePreference.fromThemeMode(ref.watch(themeModeProvider));
});

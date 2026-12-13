import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/i18n/app_strings.dart';

const appLanguageKey = 'app_language';

/// Reads the saved app language before the first frame (English unless the
/// person chose Amharic, or the phone itself is in Amharic).
Future<String> loadAppLanguage() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(appLanguageKey);
    if (saved == 'am' || saved == 'en') {
      AppStrings.code = saved!;
      return saved;
    }
  } catch (_) {}
  final phone = WidgetsBinding.instance.platformDispatcher.locale.languageCode;
  AppStrings.code = phone == 'am' ? 'am' : 'en';
  return AppStrings.code;
}

/// The app's interface language: 'en' or 'am'.
/// Articles have their own EN / አማ switch and are not changed by this.
class AppLanguageNotifier extends StateNotifier<String> {
  AppLanguageNotifier() : super(AppStrings.code);

  Future<void> set(String lang) async {
    if (lang != 'en' && lang != 'am' || lang == state) return;
    AppStrings.code = lang;
    state = lang;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(appLanguageKey, lang);
    } catch (_) {}
    // Every screen reads its text when it builds: rebuild them all, keeping where the person is.
    WidgetsBinding.instance.addPostFrameCallback((_) => _rebuildAll());
  }

  static void _rebuildAll() {
    void visit(Element e) {
      e.markNeedsBuild();
      e.visitChildren(visit);
    }

    WidgetsBinding.instance.rootElement?.visitChildren(visit);
  }
}

final appLanguageProvider =
    StateNotifierProvider<AppLanguageNotifier, String>((ref) => AppLanguageNotifier());

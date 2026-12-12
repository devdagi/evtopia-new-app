import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _articleLanguageKey = 'article_language';

/// Language articles are shown in: 'am' (Amharic, the default) or 'en' (English).
/// Articles without an Amharic version are shown in their original text.
/// The choice is remembered on the phone.
class ArticleLanguageNotifier extends StateNotifier<String> {
  ArticleLanguageNotifier() : super('am') {
    _load();
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_articleLanguageKey);
      if (saved != null && (saved == 'am' || saved == 'en')) {
        if (saved != state) state = saved;
      }
      // Nothing saved yet: stay on Amharic.
    } catch (_) {
      // Keep Amharic.
    }
  }

  Future<void> set(String lang) async {
    if (lang != 'en' && lang != 'am') return;
    state = lang;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_articleLanguageKey, lang);
    } catch (_) {}
  }

  Future<void> toggle() => set(state == 'am' ? 'en' : 'am');
}

final articleLanguageProvider =
    StateNotifierProvider<ArticleLanguageNotifier, String>((ref) => ArticleLanguageNotifier());

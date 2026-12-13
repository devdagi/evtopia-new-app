import 'package:evtopia/core/i18n/am_strings.dart';
import 'package:evtopia/core/i18n/app_strings.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  tearDown(() => AppStrings.code = 'en');

  test('English keeps the text as written', () {
    AppStrings.code = 'en';
    expect('Sign in'.tr, 'Sign in');
    expect('{n} min read'.trf({'n': 4}), '4 min read');
  });

  test('Amharic uses the translation, and falls back to English', () {
    AppStrings.code = 'am';
    expect('Sign in'.tr, 'ይግቡ');
    expect('Language'.tr, 'ቋንቋ');
    expect('{n} min read'.trf({'n': 4}), '4 ደቂቃ ንባብ');
    expect('Model Y'.tr, 'Model Y');
  });

  test('every placeholder in English is kept in Amharic', () {
    final ph = RegExp(r'\{(\w+)\}');
    amStrings.forEach((en, am) {
      final want = ph.allMatches(en).map((m) => m.group(1)).toSet();
      final got = ph.allMatches(am).map((m) => m.group(1)).toSet();
      expect(got, want, reason: en);
    });
  });
}

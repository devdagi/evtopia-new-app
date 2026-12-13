import 'am_strings.dart';

/// The app's interface language: 'en' (English) or 'am' (Amharic).
///
/// Text is written in English in the code and looked up in [amStrings] when the
/// app is in Amharic, so a string without a translation simply stays English.
class AppStrings {
  AppStrings._();

  static String code = 'en';

  static bool get isAmharic => code == 'am';

  static String tr(String en) => code == 'am' ? (amStrings[en] ?? en) : en;

  /// Like [tr], then fills `{name}` placeholders.
  static String trf(String en, Map<String, Object?> args) {
    var s = tr(en);
    args.forEach((k, v) => s = s.replaceAll('{$k}', '${v ?? ''}'));
    return s;
  }
}

extension TrString on String {
  /// This text in the app's language.
  String get tr => AppStrings.tr(this);

  /// This text in the app's language, with `{name}` placeholders filled.
  String trf(Map<String, Object?> args) => AppStrings.trf(this, args);
}

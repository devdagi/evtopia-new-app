import '../core/i18n/app_strings.dart';
/// Basic input validation helpers.
class Validation {
  Validation._();

  static String? required(String? value, [String fieldName = 'This field']) {
    if (value == null || value.trim().isEmpty) {
      return '{field} is required'.trf({'field': fieldName.tr});
    }
    return null;
  }

  static String? email(String? value) {
    if (value == null || value.trim().isEmpty) return 'Email is required'.tr;
    final emailRegex = RegExp(
      r'^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$',
    );
    if (!emailRegex.hasMatch(value.trim())) {
      return 'Enter a valid email address'.tr;
    }
    return null;
  }

  static String? password(String? value, {int minLength = 6}) {
    if (value == null || value.isEmpty) return 'Password is required'.tr;
    if (value.length < minLength) {
      return 'Password must be at least {n} characters'.trf({'n': minLength});
    }
    return null;
  }

  /// Registration password: matches backend (min 8, letter, upper, lower, number, symbol).
  static String? registrationPassword(String? value) {
    if (value == null || value.isEmpty) return 'Password is required'.tr;
    if (value.length < 8) return 'At least 8 characters'.tr;
    if (!RegExp(r'[a-zA-Z]').hasMatch(value)) return 'Add at least one letter';
    if (!RegExp(r'[a-z]').hasMatch(value)) return 'Add a lowercase letter';
    if (!RegExp(r'[A-Z]').hasMatch(value)) return 'Add an uppercase letter';
    if (!RegExp(r'[0-9]').hasMatch(value)) return 'Add at least one number';
    // Symbol: use normal string to avoid raw-string quote issues (e.g. \' and `)
    if (!RegExp(r'[!@#$%^&*(),.?":{}|<>_\-+=\[\]\\;/' r"'`~]").hasMatch(value)) {
      return 'Add at least one symbol (e.g. !@#\$%)';
    }
    return null;
  }

  static String? phone(String? value) {
    if (value == null || value.trim().isEmpty) return 'Phone is required'.tr;
    final cleaned = value.trim().replaceAll(RegExp(r'[\s\-\(\)]'), '');
    if (cleaned.length < 9) return 'Enter a valid phone number'.tr;
    return null;
  }

  /// OTP: numeric, exactly 6 digits.
  static String? otp(String? value) {
    if (value == null || value.trim().isEmpty) return 'OTP is required'.tr;
    final v = value.trim();
    if (!RegExp(r'^\d{6}$').hasMatch(v)) {
      return 'Enter a valid 6-digit OTP'.tr;
    }
    return null;
  }

  /// Password for reset (evtopia-ecom backend min 6).
  static String? resetPassword(String? value) {
    return password(value, minLength: 6);
  }

  /// Confirm password must match [password].
  static String? confirmPassword(String? value, String password) {
    if (value == null || value.isEmpty) return 'Please confirm your password'.tr;
    if (value != password) return 'Passwords do not match'.tr;
    return null;
  }
}

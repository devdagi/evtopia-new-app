import 'package:dio/dio.dart';

import '../core/network/api_client.dart';
import '../core/constants/api_constants.dart';
import '../utils/api_error.dart';

/// Result of an OTP/password-reset operation.
class OtpResult {
  const OtpResult.success({this.verificationToken})
      : errorMessage = null,
        retryAfterSeconds = null;
  const OtpResult.failure(
    this.errorMessage, {
    this.retryAfterSeconds,
  }) : verificationToken = null;

  final String? verificationToken;
  final String? errorMessage;
  final int? retryAfterSeconds;
  bool get isSuccess => errorMessage == null;
}

/// Detects if input looks like email or phone for API payload.
bool _isEmail(String value) {
  return value.trim().contains('@');
}

/// Handles send OTP, verify OTP, and reset password via API.
class OtpService {
  OtpService(this._api);

  final ApiClient _api;

  /// Send OTP to email or phone. Uses [email] or [phone] in request body.
  Future<OtpResult> sendOtp(String emailOrPhone) async {
    try {
      final data = _isEmail(emailOrPhone)
          ? <String, dynamic>{'email': emailOrPhone.trim()}
          : <String, dynamic>{'phone': emailOrPhone.trim()};

      final response = await _api.dio.post<Map<String, dynamic>>(
        ApiConstants.sendOtpPath,
        data: data,
      );

      if (response.statusCode == 200) {
        return const OtpResult.success();
      }
      return OtpResult.failure(
        _extractMessage(response.data) ?? 'Failed to send OTP.',
      );
    } on DioException catch (e) {
      final details = parseApiError(e, fallback: 'Failed to send OTP.');
      return OtpResult.failure(
        details.message,
        retryAfterSeconds: details.retryAfterSeconds,
      );
    }
  }

  /// Verify OTP. Backend returns data: { token, email_verified }; we need that token for reset.
  Future<OtpResult> verifyOtp(String emailOrPhone, String otp) async {
    try {
      final data = _isEmail(emailOrPhone)
          ? <String, dynamic>{'email': emailOrPhone.trim(), 'otp': otp.trim()}
          : <String, dynamic>{'phone': emailOrPhone.trim(), 'otp': otp.trim()};

      final response = await _api.dio.post<Map<String, dynamic>>(
        ApiConstants.verifyOtpPath,
        data: data,
      );

      if (response.statusCode == 200 && response.data != null) {
        final payload = _payload(response.data as Map<String, dynamic>);
        final token = payload['token'] as String?;
        return OtpResult.success(verificationToken: token ?? '');
      }
      return OtpResult.failure(
        _extractMessage(response.data) ?? 'Invalid or expired OTP.',
      );
    } on DioException catch (e) {
      final details = parseApiError(e, fallback: 'Invalid or expired OTP.');
      return OtpResult.failure(
        details.message,
        retryAfterSeconds: details.retryAfterSeconds,
      );
    }
  }

  /// Reset password (evtopia-ecom: token from verify-otp, password, password_confirmation). Password min 6.
  Future<OtpResult> resetPassword({
    required String token,
    required String newPassword,
    required String confirmPassword,
  }) async {
    try {
      final response = await _api.dio.post<Map<String, dynamic>>(
        ApiConstants.resetPasswordPath,
        data: {
          'token': token,
          'password': newPassword,
          'password_confirmation': confirmPassword,
        },
      );

      if (response.statusCode == 200) {
        return const OtpResult.success();
      }
      return OtpResult.failure(
        _extractMessage(response.data) ?? 'Failed to reset password.',
      );
    } on DioException catch (e) {
      final details = parseApiError(e, fallback: 'Failed to reset password.');
      return OtpResult.failure(
        details.message,
        retryAfterSeconds: details.retryAfterSeconds,
      );
    }
  }

  /// Backend wraps success in { message?, data: { ... } }.
  Map<String, dynamic> _payload(Map<String, dynamic> data) {
    final inner = data['data'];
    if (inner is Map<String, dynamic>) return inner;
    return data;
  }

  String? _extractMessage(dynamic data) {
    return extractApiMessage(data is Map<String, dynamic> ? data : null);
  }
}

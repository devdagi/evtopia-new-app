import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';

import '../core/network/api_client.dart';
import '../core/constants/api_constants.dart';
import '../core/storage/secure_storage.dart';
import '../models/user_model.dart';
import '../models/auth_response_model.dart';
import '../utils/api_error.dart';
import 'fcm_service.dart';
import '../core/i18n/app_strings.dart';

/// Result of an auth operation (success with user + token, or error message).
class AuthResult {
  const AuthResult.success(this.user, this.token, {this.emailVerified = true, this.isNewUser = false, this.profileIncomplete = false})
      : errorMessage = null,
        validationErrors = null,
        unverifiedEmail = null,
        retryAfterSeconds = null;
  AuthResult._failure(
    this.errorMessage,
    this.validationErrors,
    String? unverifiedEmailParam, {
    this.retryAfterSeconds,
  })  : user = null,
        token = null,
        emailVerified = true,
        isNewUser = false,
        profileIncomplete = false,
        unverifiedEmail = unverifiedEmailParam;

  factory AuthResult.failure(
    String errorMessage, [
    Map<String, List<String>>? validationErrors,
    String? unverifiedEmail,
    int? retryAfterSeconds,
  ]) =>
      AuthResult._failure(
        errorMessage,
        validationErrors,
        unverifiedEmail,
        retryAfterSeconds: retryAfterSeconds,
      );

  final UserModel? user;
  final String? token;
  /// From backend registration: false when user must verify email with OTP.
  final bool emailVerified;
  final bool isNewUser;
  final bool profileIncomplete;
  final String? errorMessage;
  final Map<String, List<String>>? validationErrors;
  /// When login returns 403 (email not verified), backend sends OTP and returns this email.
  final String? unverifiedEmail;
  /// Seconds to wait before next OTP verify attempt (HTTP 429 retry_after).
  final int? retryAfterSeconds;

  bool get isSuccess => user != null && token != null;
}

/// Handles registration, login, and token persistence via API.
class AuthService {
  AuthService(this._api);

  final ApiClient _api;

  /// Register a new user.
  /// Returns [AuthResult] with user + token on 200, or error/validation on failure.
  Future<AuthResult> register({
    required String name,
    required String phone,
    required String email,
    required String password,
    String? phoneCode,
    String? country,
  }) async {
    try {
      final deviceKey = await FcmService.instance.currentToken();
      final deviceType = _deviceType();
      final response = await _api.dio.post<Map<String, dynamic>>(
        ApiConstants.registerPath,
        data: {
          'name': name,
          'phone': phone,
          'email': email,
          'password': password,
          if (phoneCode != null && phoneCode.isNotEmpty) 'phone_code': phoneCode,
          if (country != null && country.isNotEmpty) 'country': country,
          if (deviceKey != null && deviceKey.isNotEmpty) 'device_key': deviceKey,
          'device_type': deviceType,
        },
      );

      if (response.statusCode == 200 && response.data != null) {
        final payload = _payload(response.data!);
        final auth = _parseAuthResponse(payload);
        if (auth != null) {
          await _api.setToken(auth.token);
          if (auth.refreshToken != null) await _api.setRefreshToken(auth.refreshToken);
          await cacheUser(auth.user);
          await FcmService.instance.syncTokenWithBackend(scheduleRetries: true);
          final emailVerified = _parseEmailVerified(payload['email_verified']);
          return AuthResult.success(auth.user, auth.token, emailVerified: emailVerified);
        }
      }
      return AuthResult.failure('Registration failed. Please try again.'.tr);
    } on DioException catch (e) {
      return _handleDioError(e);
    }
  }

  /// Log in with email or phone and password (evtopia-ecom accepts either).
  Future<AuthResult> login({
    required String emailOrPhone,
    required String password,
  }) async {
    try {
      final trimmed = emailOrPhone.trim();
      if (trimmed.isEmpty) {
        return AuthResult.failure('Please enter your email or phone number.'.tr);
      }
      
      // CRITICAL: Do not trim password — spaces may be intentional.
      if (password.isEmpty) {
        return AuthResult.failure('Please enter your password.'.tr);
      }
      
      final isEmail = trimmed.contains('@');
      
      // Normalize email to lowercase for consistency with backend
      final identifier = isEmail ? trimmed.toLowerCase() : trimmed;
      
      final deviceKey = await FcmService.instance.currentToken();
      final deviceType = _deviceType();
      final requestData = {
        if (isEmail) 'email': identifier,
        if (!isEmail) 'phone': identifier,
        'password': password,
        if (deviceKey != null && deviceKey.isNotEmpty) 'device_key': deviceKey,
        'device_type': deviceType,
      };
      
      final response = await _api.dio.post<Map<String, dynamic>>(
        ApiConstants.loginPath,
        data: requestData,
      );

      if (response.statusCode == 200 && response.data != null) {
        final payload = _payload(response.data!);
        final auth = _parseAuthResponse(payload);
        if (auth != null) {
          await _api.setToken(auth.token);
          if (auth.refreshToken != null) await _api.setRefreshToken(auth.refreshToken);
          await cacheUser(auth.user);
          await FcmService.instance.syncTokenWithBackend(scheduleRetries: true);
          final emailVerified = _parseEmailVerified(payload['email_verified']);
          return AuthResult.success(auth.user, auth.token, emailVerified: emailVerified);
        }
      }
      return AuthResult.failure('Login failed. Please try again.'.tr);
    } on DioException catch (e) {
      return _handleDioError(e);
    }
  }

  /// Request Email OTP for login
  Future<String?> sendEmailOtp(String email) async {
    try {
      final response = await _api.dio.post<Map<String, dynamic>>(
        ApiConstants.emailOtpSendPath,
        data: {'email': email},
      );
      if (response.statusCode == 200) {
        return null; // success
      }
      return _message(response.data!) ?? 'Failed to send OTP.'.tr;
    } on DioException catch (e) {
      final res = _handleDioError(e);
      return res.errorMessage ?? 'Failed to send OTP.'.tr;
    }
  }

  /// Verify Email OTP and login/register
  Future<AuthResult> verifyEmailOtp(String email, String otp) async {
    try {
      final deviceKey = await FcmService.instance.currentToken();
      final deviceType = _deviceType();
      final response = await _api.dio.post<Map<String, dynamic>>(
        ApiConstants.emailOtpVerifyPath,
        data: {
          'email': email,
          'otp': otp,
          if (deviceKey != null && deviceKey.isNotEmpty) 'device_key': deviceKey,
          'device_type': deviceType,
        },
      );

      if (response.statusCode == 200 && response.data != null) {
        final payload = _payload(response.data!);
        final auth = _parseAuthResponse(payload);
        if (auth != null) {
          await _api.setToken(auth.token);
          if (auth.refreshToken != null) {
            await _api.setRefreshToken(auth.refreshToken);
          }
          await cacheUser(auth.user);
          await FcmService.instance.syncTokenWithBackend(scheduleRetries: true);
          final emailVerified = _parseEmailVerified(payload['email_verified']);
          return AuthResult.success(
            auth.user, 
            auth.token,
            emailVerified: emailVerified,
            isNewUser: auth.isNewUser,
            profileIncomplete: auth.profileIncomplete,
          );
        }
      }
      return AuthResult.failure('Failed to verify OTP.'.tr);
    } on DioException catch (e) {
      return _handleDioError(e);
    }
  }

  /// Clear token and notify backend (POST /api/logout with optional refresh_token to revoke it).
  Future<void> logout() async {
    try {
      await _api.dio.post(
        ApiConstants.logoutPath,
        data: _api.refreshToken != null ? {'refresh_token': _api.refreshToken} : null,
      );
    } on Object {
      // Ignore errors; clear token locally anyway
    }
    await _api.clearToken();
  }

  /// Check if user is logged in (has stored token).
  Future<bool> isLoggedIn() async {
    final token = _api.token;
    return token != null && token.isNotEmpty;
  }

  /// Persist user for offline session restore.
  Future<void> cacheUser(UserModel user) async {
    await SecureStorage.setCachedUserJson(jsonEncode(user.toJson()));
  }

  /// Read last known user (used when /api/me fails due to no network).
  Future<UserModel?> getCachedUser() async {
    try {
      final raw = await SecureStorage.getCachedUserJson();
      if (raw == null || raw.isEmpty) return null;
      final map = jsonDecode(raw);
      if (map is Map<String, dynamic>) {
        return UserModel.fromJson(map);
      }
      if (map is Map) {
        return UserModel.fromJson(Map<String, dynamic>.from(map));
      }
    } on Object {
      // Corrupt cache — ignore and fall through.
    }
    return null;
  }

  Future<void> clearCachedUser() async {
    await SecureStorage.clearCachedUser();
  }

  /// Fetch current user from /api/me (validates token, returns user or null if invalid/expired).
  /// Network failures return null without clearing the token so offline restore can use cache.
  Future<UserModel?> fetchCurrentUser() async {
    try {
      final response = await _api.dio.get<Map<String, dynamic>>(ApiConstants.mePath);
      if (response.statusCode == 200 && response.data != null) {
        final payload = _payload(response.data!);
        final userJson = payload['user'];
        final access = payload['access'];
        if (userJson != null) {
          final user = UserModel.fromJson(userJson as Map<String, dynamic>);
          final newToken = access is Map ? (access['token'] as String?) : null;
          if (newToken != null && newToken.isNotEmpty) {
            await _api.setToken(newToken.startsWith('Bearer ') ? newToken.replaceFirst('Bearer ', '') : newToken);
          }
          await cacheUser(user);
          return user;
        }
      }
    } on DioException catch (e) {
      if (e.response?.statusCode == 401) {
        // Token may be expired while refresh token is still valid: try one manual refresh first.
        final refreshed = await _refreshAccessTokenOnce();
        if (refreshed) {
          try {
            final retry = await _api.dio.get<Map<String, dynamic>>(ApiConstants.mePath);
            if (retry.statusCode == 200 && retry.data != null) {
              final payload = _payload(retry.data!);
              final userJson = payload['user'];
              if (userJson != null) {
                final user = UserModel.fromJson(userJson as Map<String, dynamic>);
                await cacheUser(user);
                return user;
              }
            }
          } on DioException {
            // fall through to clear local auth below
          }
        }
        await _api.clearToken();
      }
    }
    return null;
  }

  Future<bool> _refreshAccessTokenOnce() async {
    final refreshToken = _api.refreshToken;
    if (refreshToken == null || refreshToken.isEmpty) return false;

    try {
      final response = await _api.dio.post<Map<String, dynamic>>(
        ApiConstants.refreshPath,
        data: {'refresh_token': refreshToken},
      );
      if (response.statusCode == 200 && response.data != null) {
        final data = response.data!['data'];
        if (data is Map<String, dynamic>) {
          final access = data['access'];
          final newToken = access is Map ? access['token'] as String? : null;
          final newRefresh = data['refresh_token'] as String?;
          if (newToken != null && newToken.isNotEmpty) {
            await _api.setToken(
              newToken.startsWith('Bearer ')
                  ? newToken.replaceFirst('Bearer ', '')
                  : newToken,
            );
            if (newRefresh != null && newRefresh.isNotEmpty) {
              await _api.setRefreshToken(newRefresh);
            }
            return true;
          }
        }
      }
    } on DioException {
      return false;
    }

    return false;
  }

  /// Backend wraps success in { message, data: { ... } }.
  /// Update user profile. If [profileImage] is provided, sends multipart/form-data with profile_photo.
  Future<AuthResult> updateProfile({
    required String name,
    String? phone,
    String? phoneCode,
    String? gender,
    String? dateOfBirth,
    String? country,
    String? make,
    String? model,
    String? year,
    String? serviceDate,
    String? email,
    File? profileImage,
  }) async {
    try {
      final bool hasFile = profileImage != null && await profileImage.exists();

      if (hasFile) {
        final formData = FormData.fromMap({
          'name': name,
          if (email?.isNotEmpty == true) 'email': email ?? '',
          if (phone?.isNotEmpty == true) 'phone': phone ?? '',
          if (phoneCode?.isNotEmpty == true) 'phone_code': phoneCode ?? '',
          if (gender?.isNotEmpty == true) 'gender': gender!.toLowerCase(),
          if (dateOfBirth?.isNotEmpty == true) 'date_of_birth': dateOfBirth ?? '',
          if (country?.isNotEmpty == true) 'country': country ?? '',
          if (make?.isNotEmpty == true) 'make': make ?? '',
          if (model?.isNotEmpty == true) 'model': model ?? '',
          if (year?.isNotEmpty == true) 'year': year ?? '',
          if (serviceDate?.isNotEmpty == true) 'service_date': serviceDate ?? '',
          'profile_photo': await MultipartFile.fromFile(
            profileImage.path,
            filename: 'profile_${DateTime.now().millisecondsSinceEpoch}.jpg',
          ),
        });

        final response = await _api.dio.post<Map<String, dynamic>>(
          ApiConstants.updateProfilePath,
          data: formData,
        );

        if (response.statusCode == 200 && response.data != null) {
          final payload = _payload(response.data!);
          final userJson = payload['user'];
          if (userJson != null) {
            final user = UserModel.fromJson(userJson as Map<String, dynamic>);
            await cacheUser(user);
            return AuthResult.success(user, _api.token ?? '');
          }
        }
        return AuthResult.failure('Profile update failed.'.tr);
      }

      final response = await _api.dio.post<Map<String, dynamic>>(
        ApiConstants.updateProfilePath,
        data: {
          'name': name,
          if (email?.isNotEmpty == true) 'email': email,
          if (phone?.isNotEmpty == true) 'phone': phone,
          if (phoneCode?.isNotEmpty == true) 'phone_code': phoneCode,
          if (gender?.isNotEmpty == true) 'gender': gender!.toLowerCase(),
          if (dateOfBirth?.isNotEmpty == true) 'date_of_birth': dateOfBirth,
          if (country?.isNotEmpty == true) 'country': country,
          if (make?.isNotEmpty == true) 'make': make,
          if (model?.isNotEmpty == true) 'model': model,
          if (year?.isNotEmpty == true) 'year': year,
          if (serviceDate?.isNotEmpty == true) 'service_date': serviceDate,
        },
      );

      if (response.statusCode == 200 && response.data != null) {
        final payload = _payload(response.data!);
        final userJson = payload['user'];
        if (userJson != null) {
          final user = UserModel.fromJson(userJson as Map<String, dynamic>);
          await cacheUser(user);
          return AuthResult.success(user, _api.token ?? '');
        }
      }
      return AuthResult.failure('Profile update failed.'.tr);
    } on DioException catch (e) {
      return _handleDioError(e);
    }
  }

  /// Change password.
  Future<AuthResult> changePassword({
    required String currentPassword,
    required String newPassword,
    required String confirmPassword,
  }) async {
    try {
      final response = await _api.dio.post<Map<String, dynamic>>(
        ApiConstants.changePasswordPath,
        data: {
          'current_password': currentPassword,
          'password': newPassword,
          'password_confirmation': confirmPassword,
        },
      );

      if (response.statusCode == 200) {
        // Success typically returns a message, we can return success with current user/token
        // Ideally reload user, but for now just success indicator
        return const AuthResult.success(null, ''); 
      }
      return AuthResult.failure(_message(response.data!) ?? 'Failed to change password.'.tr);
    } on DioException catch (e) {
      return _handleDioError(e);
    }
  }

  Map<String, dynamic> _payload(Map<String, dynamic> data) {
    final inner = data['data'];
    if (inner is Map<String, dynamic>) return inner;
    return data;
  }

  String _deviceType() {
    if (Platform.isIOS) return 'ios';
    if (Platform.isAndroid) return 'android';
    return 'unknown';
  }

  /// Parse email_verified from backend (bool, 0/1, or "true"/"false"). After register, default to false so OTP screen shows.
  bool _parseEmailVerified(dynamic value) {
    if (value == null) return false;
    if (value is bool) return value;
    if (value is int) return value == 1;
    if (value is String) return value.toLowerCase() == 'true' || value == '1';
    return false;
  }

  String? _message(Map<String, dynamic> data) {
    return data['message'] as String? ?? data['error'] as String?;
  }

  AuthResponseModel? _parseAuthResponse(Map<String, dynamic> data) {
    try {
      return AuthResponseModel.fromJson(data);
    } catch (_) {
      return null;
    }
  }

  AuthResult _handleDioError(DioException e) {
    final details = parseApiError(e);
    if (e.response?.statusCode == 429) {
      return AuthResult.failure(
        details.message,
        null,
        null,
        details.retryAfterSeconds,
      );
    }

    final data = e.response?.data;
    final msg = details.message;
    // 400 Bad Request (invalid credentials) or 401/403 auth errors: show server message
    final status = e.response?.statusCode;
    if (msg.isNotEmpty && (status == 403 || status == 401 || status == 400)) {
      final payload = data is Map ? _payload(data as Map<String, dynamic>) : null;
      final email = payload?['email'] as String?;
      final unverified = email?.trim().isNotEmpty == true ? email : null;
      return AuthResult.failure(msg, null, unverified);
    }
    if (e.response?.statusCode == 422) {
      if (data is Map<String, dynamic>) {
        final errors = <String, List<String>>{};
        final errorsMap = data['errors'] as Map<String, dynamic>? ?? data;
        for (final entry in errorsMap.entries) {
          if (entry.value is List) {
            errors[entry.key] =
                (entry.value as List).map((e) => e.toString()).toList();
          } else {
            errors[entry.key] = [entry.value.toString()];
          }
        }
        final message = errors.isEmpty
            ? (data['message'] as String?) ?? 'Validation failed.'.tr
            : errors.entries
                .map((e) => '${e.key}: ${e.value.join(", ")}')
                .join('\n');
        return AuthResult.failure(message, errors.isEmpty ? null : errors);
      }
    }

    if (msg.isNotEmpty) return AuthResult.failure(msg);

    return AuthResult.failure('Something went wrong.'.tr);
  }
}

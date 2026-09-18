import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/network/api_client.dart';
import '../models/user_model.dart';
import '../services/auth_service.dart';
import '../services/fcm_service.dart';

const Object _unset = Object();

/// Auth state: authenticated user or null, loading, error, email verification, and skip (guest).
class AuthState {
  const AuthState({
    this.user,
    this.isLoading = false,
    this.isInitializing = false,
    this.errorMessage,
    this.needsEmailVerification = false,
    this.pendingVerificationEmail,
    this.isSkipped = false,
  });

  final UserModel? user;
  final bool isLoading;

  /// True only during initial session restore (_checkAuth). Full-screen loader uses this.
  /// Login/register use [isLoading] so the form stays visible and shows button spinner.
  final bool isInitializing;
  final String? errorMessage;

  /// True after registration when backend returns email_verified: false (OTP sent to email).
  final bool needsEmailVerification;

  /// Email to verify when login returned 403 (unverified). Show OTP screen with this email.
  final String? pendingVerificationEmail;

  /// True when user tapped "Skip" on login — show main app as guest (no auth).
  /// Null-safe for hot reload / existing state that may not have had this field.
  final bool? isSkipped;

  AuthState copyWith({
    Object? user = _unset,
    bool? isLoading,
    bool? isInitializing,
    Object? errorMessage = _unset,
    bool? needsEmailVerification,
    Object? pendingVerificationEmail = _unset,
    bool? isSkipped,
  }) {
    return AuthState(
      user: identical(user, _unset) ? this.user : user as UserModel?,
      isLoading: isLoading ?? this.isLoading,
      isInitializing: isInitializing ?? this.isInitializing,
      errorMessage: identical(errorMessage, _unset)
          ? this.errorMessage
          : errorMessage as String?,
      needsEmailVerification:
          needsEmailVerification ?? this.needsEmailVerification,
      pendingVerificationEmail: identical(pendingVerificationEmail, _unset)
          ? this.pendingVerificationEmail
          : pendingVerificationEmail as String?,
      isSkipped: isSkipped ?? this.isSkipped,
    );
  }

  /// Logged in only when a real user identity is present (id > 0).
  bool get isAuthenticated => user != null && user!.id > 0;

  /// Show main shell when logged in or when user skipped login (guest).
  bool get canShowMainApp => isAuthenticated || (isSkipped == true);

  /// True when user is logged in but email is not verified (show drop-down notice).
  bool get shouldShowVerifyEmailBanner =>
      isAuthenticated && !(user!.emailVerified);
}

/// Provides [ApiClient] (initialized in main).
final apiClientProvider = Provider<ApiClient>((ref) => ApiClient());

/// Provides [AuthService].
final authServiceProvider = Provider<AuthService>((ref) {
  return AuthService(ref.watch(apiClientProvider));
});

bool _isValidCachedUser(UserModel? user) => user != null && user.id > 0;

/// Auth state notifier: register, login, logout, loading & error.
class AuthNotifier extends StateNotifier<AuthState> {
  AuthNotifier(this._authService) : super(const AuthState(isInitializing: true)) {
    _checkAuth();
  }

  final AuthService _authService;

  Future<void> _checkAuth() async {
    state = state.copyWith(isInitializing: true, errorMessage: null);
    try {
      final hasToken = await _authService.isLoggedIn();
      if (!hasToken) {
        await _authService.clearCachedUser();
        state = state.copyWith(
          user: null,
          isInitializing: false,
          errorMessage: null,
        );
        return;
      }

      // Prefer cached user immediately so offline launches don't flash Welcome,
      // then refresh from /api/me in the background when the network is available.
      final cached = await _authService.getCachedUser();
      if (_isValidCachedUser(cached)) {
        state = state.copyWith(
          user: cached,
          isInitializing: false,
          errorMessage: null,
        );
        unawaited(FcmService.instance.syncPendingToken());
        unawaited(_refreshSessionInBackground());
        return;
      }

      // No valid cache yet: try /api/me briefly.
      final user = await _authService
          .fetchCurrentUser()
          .timeout(const Duration(seconds: 4), onTimeout: () => null);
      if (_isValidCachedUser(user)) {
        state = state.copyWith(
          user: user,
          isInitializing: false,
          errorMessage: null,
        );
        unawaited(FcmService.instance.syncPendingToken());
        return;
      }

      final stillLoggedIn = await _authService.isLoggedIn();
      if (!stillLoggedIn) {
        await _authService.clearCachedUser();
        state = state.copyWith(
          user: null,
          isInitializing: false,
          errorMessage: null,
        );
        return;
      }

      // Token exists but no valid user identity — keep token for retry, do NOT
      // invent a fake user. User remains unauthenticated until /api/me succeeds.
      state = state.copyWith(
        user: null,
        isInitializing: false,
        errorMessage: null,
      );
    } catch (_) {
      final stillLoggedIn = await _authService.isLoggedIn();
      if (stillLoggedIn) {
        final cached = await _authService.getCachedUser();
        if (_isValidCachedUser(cached)) {
          state = state.copyWith(
            user: cached,
            isInitializing: false,
            errorMessage: null,
          );
          unawaited(FcmService.instance.syncPendingToken());
          return;
        }
      }
      state = state.copyWith(
        user: null,
        isInitializing: false,
        errorMessage: null,
      );
    }
  }

  Future<void> _refreshSessionInBackground() async {
    try {
      final user = await _authService
          .fetchCurrentUser()
          .timeout(const Duration(seconds: 12), onTimeout: () => null);
      if (_isValidCachedUser(user)) {
        state = state.copyWith(user: user, errorMessage: null);
        unawaited(FcmService.instance.syncPendingToken());
        return;
      }
      // Only log out if the server rejected the token (cleared locally on 401).
      final stillLoggedIn = await _authService.isLoggedIn();
      if (!stillLoggedIn) {
        await _authService.clearCachedUser();
        state = const AuthState();
      }
    } on Object {
      // Keep the cached offline session on network errors.
    }
  }

  Future<AuthResult> register({
    required String name,
    required String phone,
    required String email,
    required String password,
    String? phoneCode,
    String? country,
  }) async {
    state = state.copyWith(isLoading: true, errorMessage: null);
    final result = await _authService.register(
      name: name,
      phone: phone,
      email: email,
      password: password,
      phoneCode: phoneCode,
      country: country,
    );
    state = state.copyWith(isLoading: false);
    if (result.isSuccess &&
        result.user != null &&
        result.token != null &&
        result.user!.id > 0) {
      state = state.copyWith(
        user: result.user,
        errorMessage: null,
        needsEmailVerification: !result.emailVerified,
        isSkipped: false,
      );
      // Register FCM token now that we have a valid auth token
      unawaited(FcmService.instance.syncPendingToken());
    } else {
      state = state.copyWith(errorMessage: result.errorMessage);
    }
    return result;
  }

  Future<AuthResult> login({
    required String emailOrPhone,
    required String password,
  }) async {
    state = state.copyWith(isLoading: true, errorMessage: null);
    final result = await _authService.login(
      emailOrPhone: emailOrPhone,
      password: password,
    );
    state = state.copyWith(isLoading: false);
    if (result.isSuccess &&
        result.user != null &&
        result.token != null &&
        result.user!.id > 0) {
      // Allow unverified users in (same as signup); they can verify from profile tab.
      state = state.copyWith(
        user: result.user,
        errorMessage: null,
        needsEmailVerification: false,
        pendingVerificationEmail: null,
        isSkipped: false,
      );
      unawaited(FcmService.instance.syncPendingToken());
    } else {
      state = state.copyWith(errorMessage: result.errorMessage);
    }
    return result;
  }

  Future<String?> sendEmailOtp(String email) async {
    state = state.copyWith(isLoading: true, errorMessage: null);
    final error = await _authService.sendEmailOtp(email);
    state = state.copyWith(isLoading: false, errorMessage: error);
    return error;
  }

  Future<AuthResult> verifyEmailOtp(String email, String otp) async {
    state = state.copyWith(isLoading: true, errorMessage: null);
    final result = await _authService.verifyEmailOtp(email, otp);
    state = state.copyWith(isLoading: false);
    if (result.isSuccess &&
        result.user != null &&
        result.token != null &&
        result.user!.id > 0) {
      state = state.copyWith(
        user: result.user,
        errorMessage: null,
        needsEmailVerification: false,
        pendingVerificationEmail: null,
        isSkipped: false,
      );
      unawaited(FcmService.instance.syncPendingToken());
    } else {
      state = state.copyWith(errorMessage: result.errorMessage);
    }
    return result;
  }

  Future<void> logout() async {
    await _authService.logout();
    state = const AuthState();
  }

  /// Skip sign-in and show main app as guest (pages that don't require auth).
  void skipLogin() {
    state = state.copyWith(
      isSkipped: true,
      errorMessage: null,
      user: null,
    );
  }

  void clearError() {
    state = state.copyWith(errorMessage: null);
  }

  void setError(String message) {
    state = state.copyWith(errorMessage: message);
  }

  /// Call after user verifies email via OTP (verify-otp API success).
  void markEmailVerified() {
    final u = state.user;
    if (u == null) return;
    state = state.copyWith(
      needsEmailVerification: false,
      user: u.copyWith(emailVerified: true),
    );
  }

  /// Clear email pending verification (after verify from login flow; user can log in again).
  void clearPendingVerificationEmail() {
    state = state.copyWith(pendingVerificationEmail: null);
  }

  /// Update local user after My EV save (without full profile API).
  void setUser(UserModel user) {
    if (user.id <= 0) return;
    state = state.copyWith(user: user, errorMessage: null);
    unawaited(_authService.cacheUser(user));
  }

  Future<bool> updateProfile({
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
    state = state.copyWith(isLoading: true, errorMessage: null);
    final result = await _authService.updateProfile(
      name: name,
      phone: phone,
      phoneCode: phoneCode,
      gender: gender,
      dateOfBirth: dateOfBirth,
      country: country,
      make: make,
      model: model,
      year: year,
      serviceDate: serviceDate,
      email: email,
      profileImage: profileImage,
    );
    state = state.copyWith(isLoading: false);

    if (result.isSuccess &&
        result.user != null &&
        result.user!.id > 0) {
      state = state.copyWith(
        user: result.user,
        errorMessage: null,
      );
      return true;
    } else {
      state = state.copyWith(errorMessage: result.errorMessage);
      return false;
    }
  }

  Future<bool> changePassword({
    required String currentPassword,
    required String newPassword,
    required String confirmPassword,
  }) async {
    state = state.copyWith(isLoading: true, errorMessage: null);
    final result = await _authService.changePassword(
      currentPassword: currentPassword,
      newPassword: newPassword,
      confirmPassword: confirmPassword,
    );
    state = state.copyWith(isLoading: false);

    if (result.errorMessage == null) {
      return true;
    } else {
      state = state.copyWith(errorMessage: result.errorMessage);
      return false;
    }
  }
}

final authProvider =
    StateNotifierProvider<AuthNotifier, AuthState>((ref) {
  return AuthNotifier(ref.watch(authServiceProvider));
});

/// When true, the "Verify your email" drop banner is hidden (user dismissed it).
final verifyBannerDismissedProvider = StateProvider<bool>((ref) => false);

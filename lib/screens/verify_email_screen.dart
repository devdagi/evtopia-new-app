import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/auth_provider.dart';
import '../utils/otp_verify_cooldown.dart';
import '../utils/validation.dart';
import '../widgets/auth_ui_common.dart';
import '../widgets/modern_background.dart';
import '../core/i18n/app_strings.dart';

/// Verify email via OTP. Opened from profile ("Verify my email").
class VerifyEmailScreen extends ConsumerStatefulWidget {
  const VerifyEmailScreen({super.key});

  @override
  ConsumerState<VerifyEmailScreen> createState() => _VerifyEmailScreenState();
}

class _VerifyEmailScreenState extends ConsumerState<VerifyEmailScreen> {
  final _formKey = GlobalKey<FormState>();
  final _otpController = TextEditingController();
  bool _sentOtpFromProfile = false;
  bool _isLoading = false;
  String? _errorMessage;
  int _verifyCooldown = 0;
  late final OtpVerifyCooldown _verifyCooldownController;

  @override
  void initState() {
    super.initState();
    _verifyCooldownController = OtpVerifyCooldown((seconds) {
      if (mounted) {
        setState(() => _verifyCooldown = seconds);
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybeSendOtpFromProfile());
  }

  Future<void> _maybeSendOtpFromProfile() async {
    final authState = ref.read(authProvider);
    final email = authState.user?.email;
    if (email == null || email.isEmpty || authState.pendingVerificationEmail != null) {
      return;
    }
    if (_sentOtpFromProfile) return;
    _sentOtpFromProfile = true;
    await ref.read(authProvider.notifier).sendEmailOtp(email);
  }

  @override
  void dispose() {
    _verifyCooldownController.dispose();
    _otpController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_verifyCooldown > 0) return;
    setState(() => _errorMessage = null);
    if (!_formKey.currentState!.validate()) return;

    final email = ref.read(authProvider).pendingVerificationEmail ??
        ref.read(authProvider).user?.email;
    if (email == null || email.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Email not found. Please log in again.'.tr),
            backgroundColor: Colors.orange,
          ),
        );
      }
      return;
    }

    setState(() => _isLoading = true);
    final result = await ref.read(authProvider.notifier).verifyEmailOtp(
          email,
          _otpController.text.trim(),
        );
    if (!mounted) return;
    setState(() => _isLoading = false);

    if (result.isSuccess) {
      final hadPendingEmail =
          ref.read(authProvider).pendingVerificationEmail != null;
      if (hadPendingEmail) {
        ref.read(authProvider.notifier).clearPendingVerificationEmail();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Email verified. You can now log in.'.tr),
              backgroundColor: AuthUiCommon.primaryGreen,
            ),
          );
        }
      } else {
        ref.read(authProvider.notifier).markEmailVerified();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Email verified. Welcome!'.tr),
              backgroundColor: AuthUiCommon.primaryGreen,
            ),
          );
          Navigator.of(context).pop();
        }
      }
    } else {
      _verifyCooldownController.start(result.retryAfterSeconds ?? 10);
      setState(() => _errorMessage = result.errorMessage ?? 'Verification failed.'.tr);
    }
  }

  Future<void> _resendOtp() async {
    final email = ref.read(authProvider).pendingVerificationEmail ??
        ref.read(authProvider).user?.email;
    if (email == null || email.isEmpty) return;

    setState(() {
      _errorMessage = null;
      _isLoading = true;
    });
    final error = await ref.read(authProvider.notifier).sendEmailOtp(email);
    if (!mounted) return;
    setState(() => _isLoading = false);

    if (error == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('OTP sent. Check your email.'.tr),
          backgroundColor: AuthUiCommon.primaryGreen,
        ),
      );
    } else {
      setState(() => _errorMessage = error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authProvider);
    final email =
        authState.pendingVerificationEmail ?? authState.user?.email ?? '';

    return Scaffold(
      appBar: AppBar(
        title: Text('Verify Email'.tr),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: ModernBackground(
        child: Form(
          key: _formKey,
          child: AuthScaffold(
            title: 'Verify Email'.tr,
            subtitle: 'We sent a verification code to {email}. Enter it below.'.trf({'email': email}),
            children: [
              if (_errorMessage != null) ...[
                AuthErrorBanner(message: _errorMessage!),
                const SizedBox(height: 20),
              ],
              TextFormField(
                controller: _otpController,
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.done,
                maxLength: 6,
                onFieldSubmitted: (_) => _submit(),
                decoration: AuthUiCommon.inputDecoration(context,
                  labelText: 'Verification code'.tr,
                  hintText: '6-digit code'.tr,
                  counterText: '',
                  prefixIcon: const Icon(
                    Icons.pin_outlined,
                    color: AuthUiCommon.primaryGreen,
                  ),
                ),
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 4,
                ),
                textAlign: TextAlign.center,
                validator: Validation.otp,
                enabled: !_isLoading && _verifyCooldown == 0,
              ),
              if (_verifyCooldown > 0) ...[
                const SizedBox(height: 12),
                Text(
                  'Wait {n}s before trying again'.trf({'n': _verifyCooldown}),
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.error,
                    fontWeight: FontWeight.w600,
                  ),
                  textAlign: TextAlign.center,
                ),
              ],
              const SizedBox(height: 24),
              FilledButton(
                onPressed: (_isLoading || _verifyCooldown > 0) ? null : _submit,
                style: AuthUiCommon.primaryButtonStyle(),
                child: _isLoading
                    ? const SizedBox(
                        height: 24,
                        width: 24,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : Text('Verify Account'.tr),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: _isLoading ? null : _resendOtp,
                style: TextButton.styleFrom(
                  foregroundColor: AuthUiCommon.primaryGreen,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                ),
                child: const Text(
                  "Didn't receive a code? Resend",
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

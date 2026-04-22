import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../providers/auth_provider.dart';
import '../widgets/auth_ui_common.dart';
import '../widgets/modern_background.dart';

enum LoginStep { choose, email, otp }

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final GoogleSignIn _googleSignIn = GoogleSignIn.instance;
  bool _googleInitialized = false;

  LoginStep _step = LoginStep.choose;
  bool _isSending = false;
  bool _isVerifying = false;

  final TextEditingController _emailController = TextEditingController();
  final List<TextEditingController> _otpControllers = 
      List.generate(4, (index) => TextEditingController());
  final List<FocusNode> _otpFocusNodes = 
      List.generate(4, (index) => FocusNode());

  int _resendCooldown = 0;
  Timer? _resendTimer;

  // Public OAuth client id
  static const String _googleClientId =
      '365813639617-6kckpe5tk6728vfvj4lomt3ad8bm8plu.apps.googleusercontent.com';

  @override
  void dispose() {
    _resendTimer?.cancel();
    _emailController.dispose();
    for (var c in _otpControllers) {
      c.dispose();
    }
    for (var f in _otpFocusNodes) {
      f.dispose();
    }
    super.dispose();
  }

  void _startResendCooldown() {
    setState(() => _resendCooldown = 60);
    _resendTimer?.cancel();
    _resendTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_resendCooldown > 0) {
        setState(() => _resendCooldown--);
      } else {
        timer.cancel();
      }
    });
  }

  Future<void> _submitGoogle() async {
    ref.read(authProvider.notifier).clearError();
    if (!(_googleInitialized)) {
      await _googleSignIn.initialize(
        clientId: _googleClientId,
        serverClientId: _googleClientId,
      );
      _googleInitialized = true;
    }

    GoogleSignInAccount account;
    try {
      account = await _googleSignIn.authenticate(scopeHint: ['email']);
    } catch (_) {
      ref
          .read(authProvider.notifier)
          .setError('Google sign-in was cancelled or failed. Please try again.');
      return;
    }

    final authentication = account.authentication;
    final idToken = authentication.idToken?.trim() ?? '';
    String tokenToSend = '';
    String tokenType = 'id_token';

    if (idToken.isNotEmpty) {
      tokenToSend = idToken;
      tokenType = 'id_token';
    }

    if (tokenToSend.isEmpty) {
      final scopes = <String>[
        'https://www.googleapis.com/auth/userinfo.email',
        'https://www.googleapis.com/auth/userinfo.profile',
      ];
      try {
        final authorization = await account.authorizationClient
            .authorizeScopes(scopes);
        final fallbackAccessToken = authorization.accessToken.trim();
        if (fallbackAccessToken.isNotEmpty) {
          tokenToSend = fallbackAccessToken;
          tokenType = 'access_token';
        }
      } catch (_) {
        // Handled by empty-token guard below.
      }
    }

    if (tokenToSend.isEmpty) {
      ref.read(authProvider.notifier).setError(
            'Google sign-in failed. No token was returned. Check Google OAuth client setup.',
          );
      return;
    }

    final result = await ref
        .read(authProvider.notifier)
        .loginWithGoogle(token: tokenToSend, tokenType: tokenType);
    if (!mounted) return;
    
    _handleLoginSuccess(result);
  }

  Future<void> _sendOtp() async {
    final email = _emailController.text.trim();
    if (email.isEmpty || !email.contains('@')) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter a valid email address.')),
      );
      return;
    }

    setState(() => _isSending = true);
    final error = await ref.read(authProvider.notifier).sendEmailOtp(email);
    if (!mounted) return;
    setState(() => _isSending = false);

    if (error == null) {
      setState(() {
        _step = LoginStep.otp;
        for (var c in _otpControllers) {
          c.clear();
        }
      });
      _startResendCooldown();
      FocusScope.of(context).requestFocus(_otpFocusNodes[0]);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error)));
    }
  }

  Future<void> _verifyOtp() async {
    final otp = _otpControllers.map((c) => c.text).join();
    if (otp.length < 4) return;

    setState(() => _isVerifying = true);
    final result = await ref
        .read(authProvider.notifier)
        .verifyEmailOtp(_emailController.text.trim(), otp);
    
    if (!mounted) return;
    setState(() => _isVerifying = false);

    if (result.isSuccess) {
      _handleLoginSuccess(result);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(result.errorMessage ?? 'Verification failed.')),
      );
    }
  }

  void _handleLoginSuccess(dynamic result) {
    if (!mounted) return;
    final authState = ref.read(authProvider);
    if (authState.isAuthenticated) {
      if (authState.user != null && !authState.user!.emailVerified) {
        ref.read(verifyBannerDismissedProvider.notifier).state = false;
      }
      
      bool profileIncomplete = false;
      if (result.isNewUser == true || result.profileIncomplete == true || authState.user?.profileIncomplete == true) {
        profileIncomplete = true;
      }

      if (profileIncomplete) {
        Navigator.of(context).pushNamedAndRemoveUntil('/edit-profile', (route) => false);
      } else {
        Navigator.of(context).pushNamedAndRemoveUntil('/', (route) => false);
      }
    }
  }

  void _onSkip() {
    ref.read(authProvider.notifier).skipLogin();
    if (!mounted) return;
    Navigator.of(context).pushNamedAndRemoveUntil('/', (route) => false);
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authProvider);
    final theme = Theme.of(context);

    return Scaffold(
      body: ModernBackground(
        child: SafeArea(
          child: Column(
            children: [
               Expanded(
                child: AuthScaffold(
                  title: _step == LoginStep.choose
                      ? 'Sign in'
                      : _step == LoginStep.email
                          ? 'Enter your email'
                          : 'Check your inbox',
                  subtitle: _step == LoginStep.choose
                      ? 'Choose how you\'d like to continue'
                      : _step == LoginStep.email
                          ? 'We\'ll send a verification code to your inbox'
                          : 'Enter the 4-digit code sent to ${_emailController.text}',
                  children: [
                    if (authState.errorMessage != null && _step == LoginStep.choose) ...[
                      AuthErrorBanner(message: authState.errorMessage!),
                      const SizedBox(height: 20),
                    ],

                    if (_step == LoginStep.choose) ...[
                      FilledButton.icon(
                        icon: const Icon(Icons.g_mobiledata, size: 30),
                        onPressed: authState.isLoading ? null : _submitGoogle,
                        style: AuthUiCommon.primaryButtonStyle().copyWith(
                          backgroundColor: WidgetStateProperty.all(Colors.white),
                          foregroundColor: WidgetStateProperty.all(Colors.black87),
                          side: WidgetStateProperty.all(const BorderSide(color: Colors.black12)),
                        ),
                        label: authState.isLoading
                            ? const SizedBox(height: 24, width: 24, child: CircularProgressIndicator(strokeWidth: 2))
                            : const Text('Continue with Google', style: TextStyle(fontSize: 16)),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(child: Container(height: 1, color: Colors.black12)),
                          const Padding(
                            padding: EdgeInsets.symmetric(horizontal: 8.0),
                            child: Text('OR', style: TextStyle(color: Colors.black38, fontSize: 12)),
                          ),
                          Expanded(child: Container(height: 1, color: Colors.black12)),
                        ],
                      ),
                      const SizedBox(height: 16),
                      FilledButton.icon(
                        icon: const Icon(Icons.email_outlined, size: 20),
                        onPressed: authState.isLoading ? null : () => setState(() => _step = LoginStep.email),
                        style: AuthUiCommon.primaryButtonStyle(),
                        label: const Text('Continue with Email', style: TextStyle(fontSize: 16)),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'By continuing, you agree to our Terms and Privacy Policy.',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodySmall?.copyWith(color: Colors.black54),
                      ),
                    ] else if (_step == LoginStep.email) ...[
                      TextField(
                        controller: _emailController,
                        keyboardType: TextInputType.emailAddress,
                        decoration: const InputDecoration(
                          labelText: 'Email address',
                          hintText: 'you@example.com',
                        ),
                      ),
                      const SizedBox(height: 24),
                      FilledButton(
                        onPressed: _isSending ? null : _sendOtp,
                        style: AuthUiCommon.primaryButtonStyle(),
                        child: _isSending
                            ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                            : const Text('Send verification code', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                      ),
                      const SizedBox(height: 16),
                      TextButton(
                        onPressed: () => setState(() => _step = LoginStep.choose),
                        child: const Text('← Back to sign in options'),
                      ),
                    ] else if (_step == LoginStep.otp) ...[
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: List.generate(4, (index) {
                          return SizedBox(
                            width: 60,
                            height: 60,
                            child: TextField(
                              controller: _otpControllers[index],
                              focusNode: _otpFocusNodes[index],
                              keyboardType: TextInputType.number,
                              textAlign: TextAlign.center,
                              maxLength: 1,
                              style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
                              decoration: InputDecoration(
                                counterText: '',
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
                              ),
                              onChanged: (value) {
                                if (value.isNotEmpty && index < 3) {
                                  FocusScope.of(context).requestFocus(_otpFocusNodes[index + 1]);
                                }
                                if (_otpControllers.every((c) => c.text.isNotEmpty)) {
                                  _verifyOtp();
                                }
                              },
                            ),
                          );
                        }),
                      ),
                      const SizedBox(height: 24),
                      FilledButton(
                        onPressed: _isVerifying || _otpControllers.any((c) => c.text.isEmpty) ? null : _verifyOtp,
                        style: AuthUiCommon.primaryButtonStyle(),
                        child: _isVerifying
                            ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                            : const Text('Verify & sign in', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                      ),
                      const SizedBox(height: 16),
                      if (_resendCooldown > 0)
                        Text('Resend code in ${_resendCooldown}s', textAlign: TextAlign.center, style: theme.textTheme.bodyMedium?.copyWith(color: Colors.black54))
                      else
                        TextButton(
                          onPressed: _sendOtp,
                          child: const Text('Resend code'),
                        ),
                      TextButton(
                        onPressed: () => setState(() {
                          _step = LoginStep.email;
                          for (var c in _otpControllers) {
                            c.clear();
                          }
                        }),
                        child: const Text('← Change email'),
                      ),
                    ]
                  ],
                ),
              ),
              if (_step == LoginStep.choose)
                Padding(
                  padding: const EdgeInsets.only(bottom: 24, left: 24, right: 24),
                  child: OutlinedButton(
                    onPressed: authState.isLoading ? null : _onSkip,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: theme.colorScheme.onSurface.withValues(alpha: 0.85),
                      side: BorderSide(
                        color: theme.colorScheme.outline.withValues(alpha: 0.8),
                        width: 1.5,
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 24),
                      textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
                    ),
                    child: const Text('Skip'),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

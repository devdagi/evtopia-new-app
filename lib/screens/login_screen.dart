import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../providers/auth_provider.dart';
import '../widgets/auth_ui_common.dart';
import '../widgets/modern_background.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final GoogleSignIn _googleSignIn = GoogleSignIn.instance;
  bool _googleInitialized = false;

  // Public OAuth client id (not the secret) from Google Auth Platform.
  // Used so `google_sign_in` can request an `idToken`.
  static const String _googleClientId =
      '365813639617-6kckpe5tk6728vfvj4lomt3ad8bm8plu.apps.googleusercontent.com';

  @override
  void initState() {
    super.initState();
    // Do NOT clear error here: when login fails, AuthWrapper shows loader then
    // rebuilds to LoginScreen again; initState would clear the error before it's shown.
    // Error is cleared when user taps Sign In again (_submit clears it).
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
      // Avoid throwing to the UI; route through the normal auth error
      // path so AuthErrorBanner shows the message.
      await ref
          .read(authProvider.notifier)
          .loginWithGoogle(token: '', tokenType: 'id_token');
      return;
    }

    final idToken = account.authentication.idToken ?? '';
    String tokenToSend = idToken;
    String tokenType = 'id_token';

    if (tokenToSend.isEmpty) {
      // Some Android configurations may not provide `idToken`.
      // Fall back to an OAuth access token and let the backend resolve user info.
      final scopes = <String>[
        'https://www.googleapis.com/auth/userinfo.email',
        'https://www.googleapis.com/auth/userinfo.profile',
      ];
      try {
        final authorization = await account.authorizationClient
            .authorizeScopes(scopes);
        tokenToSend = authorization.accessToken;
        tokenType = 'access_token';
      } catch (_) {
        await ref
            .read(authProvider.notifier)
            .loginWithGoogle(token: '', tokenType: 'id_token');
        return;
      }
    }

    await ref
        .read(authProvider.notifier)
        .loginWithGoogle(token: tokenToSend, tokenType: tokenType);
    if (!mounted) return;
    final authState = ref.read(authProvider);
    if (authState.isAuthenticated &&
        ModalRoute.of(context)?.settings.name == '/login') {
      // If user is unverified, show the same "Verify your email" drop banner as after signup
      if (authState.user != null && !authState.user!.emailVerified) {
        ref.read(verifyBannerDismissedProvider.notifier).state = false;
      }
      Navigator.of(context).pushNamedAndRemoveUntil('/', (route) => false);
    }
  }

  void _onSkip() {
    ref.read(authProvider.notifier).skipLogin();
    if (!mounted) return;
    final routeName = ModalRoute.of(context)?.settings.name;
    if (routeName == '/login') {
      Navigator.of(context).pushNamedAndRemoveUntil('/', (route) => false);
    }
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
                  title: 'Welcome back',
                  subtitle: 'Continue with Google',
                  children: [
                if (authState.errorMessage != null) ...[
                  AuthErrorBanner(message: authState.errorMessage!),
                  const SizedBox(height: 20),
                ],
                FilledButton(
                  onPressed: authState.isLoading ? null : _submitGoogle,
                  style: AuthUiCommon.primaryButtonStyle(),
                  child: authState.isLoading
                      ? const SizedBox(
                          height: 24,
                          width: 24,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text(
                          'Continue with Google',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                ),
                const SizedBox(height: 16),
                Text(
                  'We will use your Google email to sign you in.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: Colors.black54,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
                ),
              ),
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


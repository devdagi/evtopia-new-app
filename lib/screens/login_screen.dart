import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../providers/auth_provider.dart';
import '../providers/theme_provider.dart';
import '../utils/otp_verify_cooldown.dart';
import '../widgets/auth_ui_common.dart';
import '../widgets/theme_mode_tile.dart';
import '../core/i18n/app_strings.dart';

enum LoginStep { choose, email, otp }

List<(IconData, String)> get _hubItems => <(IconData, String)>[
  (Icons.shopping_bag_rounded, 'Buy'.tr),
  (Icons.sell_rounded, 'Sell'.tr),
  (Icons.menu_book_rounded, 'Learn'.tr),
  (Icons.build_circle_outlined, 'Service'.tr),
  (Icons.hub_rounded, 'Connect'.tr),
  (Icons.notifications_rounded, 'Notify'.tr),
];

const _evGreen = Color(0xFF10b981);
const _evGreenDark = Color(0xFF059669);

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> with TickerProviderStateMixin {
  LoginStep _step = LoginStep.choose;
  bool _isSending = false;
  bool _isVerifying = false;
  bool _emailFocused = false;

  final TextEditingController _emailController = TextEditingController();
  final FocusNode _emailFocusNode = FocusNode();
  final List<TextEditingController> _otpControllers = 
      List.generate(6, (index) => TextEditingController());
  final List<FocusNode> _otpFocusNodes = 
      List.generate(6, (index) => FocusNode());

  int _resendCooldown = 0;
  Timer? _resendTimer;
  int _verifyCooldown = 0;
  late final OtpVerifyCooldown _verifyCooldownController;
  late AnimationController _fadeController;
  late AnimationController _slideController;
  late AnimationController _stepSlideController;
  late AnimationController _floatController;
  late Animation<double> _fadeAnimation;
  late Animation<Offset> _slideAnimation;
  late Animation<Offset> _stepSlideAnimation;
  late Animation<double> _stepFadeAnimation;
  late Animation<double> _floatAnimation;

  @override
  void initState() {
    super.initState();
    _fadeController = AnimationController(
      duration: const Duration(milliseconds: 600),
      vsync: this,
    );
    _slideController = AnimationController(
      duration: const Duration(milliseconds: 500),
      vsync: this,
    );
    _stepSlideController = AnimationController(
      duration: const Duration(milliseconds: 450),
      vsync: this,
    );
    _floatController = AnimationController(
      duration: const Duration(milliseconds: 2200),
      vsync: this,
    );

    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _fadeController, curve: Curves.easeOut),
    );
    _slideAnimation = Tween<Offset>(
      begin: const Offset(0, 0.1),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _slideController, curve: Curves.easeOutCubic));

    _stepSlideAnimation = Tween<Offset>(
      begin: const Offset(0.3, 0),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _stepSlideController, curve: Curves.easeOutCubic));
    _stepFadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _stepSlideController, curve: Curves.easeOut),
    );
    _floatAnimation = Tween<double>(begin: -5, end: 5).animate(
      CurvedAnimation(parent: _floatController, curve: Curves.easeInOut),
    );

    _verifyCooldownController = OtpVerifyCooldown((seconds) {
      if (mounted) {
        setState(() => _verifyCooldown = seconds);
      }
    });

    _fadeController.forward();
    _slideController.forward();
    _stepSlideController.value = 1.0;
    _floatController.repeat(reverse: true);

    _emailFocusNode.addListener(() {
      if (!mounted) return;
      setState(() => _emailFocused = _emailFocusNode.hasFocus);
    });
    _restorePendingCode();
  }

  // ── Code sent, then the person left to read their email ──
  // Android may close the app while Gmail is open. We remember the email the
  // code went to, so coming back opens straight on the code step.
  static const _pendingKey = 'pending_email_otp';
  static const _pendingLifetime = Duration(minutes: 10);

  Future<void> _savePendingCode(String email) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_pendingKey, '${DateTime.now().millisecondsSinceEpoch}|$email');
    } catch (_) {}
  }

  Future<void> _clearPendingCode() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_pendingKey);
    } catch (_) {}
  }

  Future<void> _restorePendingCode() async {
    String? saved;
    try {
      saved = (await SharedPreferences.getInstance()).getString(_pendingKey);
    } catch (_) {}
    if (saved == null || !mounted) return;
    final bar = saved.indexOf('|');
    final sentAt = DateTime.fromMillisecondsSinceEpoch(int.tryParse(saved.substring(0, bar < 0 ? 0 : bar)) ?? 0);
    final email = bar < 0 ? '' : saved.substring(bar + 1);
    final age = DateTime.now().difference(sentAt);
    if (email.isEmpty || age.isNegative || age > _pendingLifetime) {
      unawaited(_clearPendingCode());
      return;
    }
    _emailController.text = email;
    setState(() => _step = LoginStep.otp);
    _animateStepIn();
    final wait = 60 - age.inSeconds;
    if (wait > 0) _startResendCooldown(seconds: wait);
    Future.delayed(const Duration(milliseconds: 300), () {
      if (mounted) FocusScope.of(context).requestFocus(_otpFocusNodes[0]);
    });
  }

  @override
  void dispose() {
    _resendTimer?.cancel();
    _verifyCooldownController.dispose();
    _emailController.dispose();
    _emailFocusNode.dispose();
    _fadeController.dispose();
    _slideController.dispose();
    _stepSlideController.dispose();
    _floatController.dispose();
    for (var c in _otpControllers) {
      c.dispose();
    }
    for (var f in _otpFocusNodes) {
      f.dispose();
    }
    super.dispose();
  }

  void _animateTransition() {
    _fadeController.reset();
    _slideController.reset();
    _fadeController.forward();
    _slideController.forward();
  }

  void _animateStepIn() {
    _stepSlideController.reset();
    _stepSlideController.forward();
  }

  void _startResendCooldown({int seconds = 60}) {
    setState(() => _resendCooldown = seconds);
    _resendTimer?.cancel();
    _resendTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_resendCooldown > 0) {
        setState(() => _resendCooldown--);
      } else {
        timer.cancel();
      }
    });
  }

  Future<void> _sendOtp() async {
    final email = _emailController.text.trim();
    if (email.isEmpty || !email.contains('@')) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Please enter a valid email address.'.tr)),
      );
      return;
    }

    setState(() => _isSending = true);
    final error = await ref.read(authProvider.notifier).sendEmailOtp(email);
    if (!mounted) return;
    setState(() => _isSending = false);

    if (error == null) {
      unawaited(_savePendingCode(email));
      setState(() {
        _step = LoginStep.otp;
        for (var c in _otpControllers) {
          c.clear();
        }
      });
      _animateTransition();
      _animateStepIn();
      _startResendCooldown();
      Future.delayed(const Duration(milliseconds: 300), () {
        if (mounted) FocusScope.of(context).requestFocus(_otpFocusNodes[0]);
      });
    } else {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error)));
    }
  }

  void _startVerifyCooldown(int seconds) {
    _verifyCooldownController.start(seconds);
  }

  Future<void> _verifyOtp() async {
    if (_verifyCooldown > 0) return;

    final otp = _otpControllers.map((c) => c.text).join();
    if (otp.length < 6) return;

    setState(() => _isVerifying = true);
    final result = await ref
        .read(authProvider.notifier)
        .verifyEmailOtp(_emailController.text.trim(), otp);
    
    if (!mounted) return;
    setState(() => _isVerifying = false);

    if (result.isSuccess) {
      unawaited(_clearPendingCode());
      _handleLoginSuccess(result);
    } else {
      _startVerifyCooldown(result.retryAfterSeconds ?? 10);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(result.errorMessage ?? 'Verification failed.'.tr)),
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
        Navigator.of(context).pushNamedAndRemoveUntil('/complete-profile', (route) => false);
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
    final theme = Theme.of(context);

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: Stack(
        children: [
          SafeArea(
            child: Column(
              children: [
                if (_step == LoginStep.choose)
                  Align(
                    alignment: Alignment.centerRight,
                    child: Padding(
                      padding: const EdgeInsets.only(right: 8, top: 4),
                      child: IconButton(
                        tooltip: 'Appearance'.tr,
                        onPressed: () => ThemeModeTile.showPicker(context, ref),
                        icon: Icon(
                          ref.watch(themePreferenceProvider).icon,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
                if (_step != LoginStep.choose)
                  Padding(
                    padding: const EdgeInsets.only(top: 48, bottom: 24),
                    child: FadeTransition(
                      opacity: _fadeAnimation,
                      child: _buildLogoWidget(height: 120),
                    ),
                  ),

                if (_step == LoginStep.choose)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 40, 20, 12),
                    child: FadeTransition(
                      opacity: _fadeAnimation,
                      child: _buildWelcomeHeader(theme),
                    ),
                  ),

                Expanded(
                  child: Align(
                    alignment: _step == LoginStep.choose
                        ? Alignment.topCenter
                        : Alignment.center,
                    child: SingleChildScrollView(
                      padding: EdgeInsets.fromLTRB(
                        _step == LoginStep.choose ? 20 : 32,
                        _step == LoginStep.choose ? 4 : 0,
                        _step == LoginStep.choose ? 20 : 32,
                        0,
                      ),
                      child: FadeTransition(
                        opacity: _fadeAnimation,
                        child: SlideTransition(
                          position: _slideAnimation,
                          child: _buildStepContent(theme),
                        ),
                      ),
                    ),
                  ),
                ),

                if (_step == LoginStep.choose)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                    child: FadeTransition(
                      opacity: _fadeAnimation,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'Free to join · No credit card'.tr,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(child: _buildPrimaryJoinButton()),
                              const SizedBox(width: 10),
                              Expanded(child: _buildExploreButton()),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPrimaryJoinButton() {
    return Container(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF1B5E20), AuthUiCommon.primaryGreen],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: AuthUiCommon.primaryGreen.withValues(alpha: 0.35),
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () {
            setState(() => _step = LoginStep.email);
            _animateTransition();
            _animateStepIn();
          },
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 17, horizontal: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.bolt_rounded, size: 20, color: Colors.white),
                const SizedBox(width: 6),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      'Join EVTOPIA Free'.tr,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                        letterSpacing: 0.2,
                      ),
                      textAlign: TextAlign.center,
                      maxLines: 1,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildExploreButton() {
    return Container(
      decoration: BoxDecoration(
        color: AuthUiCommon.primaryGreen.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AuthUiCommon.primaryGreen, width: 1.5),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: _onSkip,
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 17, horizontal: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.explore_outlined, size: 19, color: AuthUiCommon.primaryGreen),
                const SizedBox(width: 5),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      'Browse as Guest'.tr,
                      style: TextStyle(
                        color: AuthUiCommon.primaryGreen,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                      textAlign: TextAlign.center,
                      maxLines: 1,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStepContent(ThemeData theme) {
    switch (_step) {
      case LoginStep.choose:
        return _buildChooseStep(theme);
      case LoginStep.email:
        return SlideTransition(
          position: _stepSlideAnimation,
          child: FadeTransition(
            opacity: _stepFadeAnimation,
            child: _buildEmailStep(theme),
          ),
        );
      case LoginStep.otp:
        return SlideTransition(
          position: _stepSlideAnimation,
          child: FadeTransition(
            opacity: _stepFadeAnimation,
            child: _buildOtpStep(theme),
          ),
        );
    }
  }

  Widget _buildWelcomeHeader(ThemeData theme) {
    final titleStyle = theme.textTheme.headlineSmall?.copyWith(
      fontWeight: FontWeight.w800,
      color: theme.colorScheme.onSurface,
      fontSize: 32,
      height: 1.2,
      letterSpacing: -0.3,
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        RichText(
          textAlign: TextAlign.center,
          text: TextSpan(
            style: titleStyle,
            children: [
              WidgetSpan(
                alignment: PlaceholderAlignment.middle,
                child: Image.asset(
                  'assets/images/appp.png',
                  height: 72,
                  fit: BoxFit.contain,
                  errorBuilder: (context, error, stackTrace) {
                    return Text(
                      'EVtopia'.tr,
                      style: titleStyle?.copyWith(color: _evGreenDark),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildTagline(ThemeData theme) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: Text(
        'Ethiopia\'s Electric Mobility Ecosystem'.tr,
        style: theme.textTheme.titleMedium?.copyWith(
          fontWeight: FontWeight.w600,
          color: theme.colorScheme.onSurfaceVariant,
          fontSize: 22,
          height: 1.35,
        ),
        textAlign: TextAlign.center,
      ),
    );
  }

  Widget _buildChooseStep(ThemeData theme) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _buildTagline(theme),
        const SizedBox(height: 20),
        _buildEcosystemHub(theme),
      ],
    );
  }

  Widget _buildEcosystemHub(ThemeData theme) {
    const hubHeight = 300.0;
    const centerSize = 128.0;
    final chipBg = theme.colorScheme.surfaceContainerLow;
    final chipBorder = _evGreen.withValues(alpha: theme.brightness == Brightness.dark ? 0.28 : 0.18);

    return SizedBox(
      height: hubHeight,
      width: double.infinity,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          Positioned.fill(
            child: CustomPaint(
              painter: _HubSpokePainter(
                color: _evGreen.withValues(alpha: theme.brightness == Brightness.dark ? 0.22 : 0.14),
              ),
            ),
          ),
          _buildCenterLogoHub(centerSize),
          Positioned(top: 20, left: 4, child: _buildHubChip(0, chipBg, chipBorder, theme)),
          Positioned(top: 20, right: 4, child: _buildHubChip(1, chipBg, chipBorder, theme)),
          Positioned(
            top: hubHeight / 2 - 24,
            left: 0,
            child: _buildHubChip(2, chipBg, chipBorder, theme),
          ),
          Positioned(
            top: hubHeight / 2 - 24,
            right: 0,
            child: _buildHubChip(3, chipBg, chipBorder, theme),
          ),
          Positioned(bottom: 0, left: 12, child: _buildHubChip(4, chipBg, chipBorder, theme)),
          Positioned(bottom: 0, right: 12, child: _buildHubChip(5, chipBg, chipBorder, theme)),
        ],
      ),
    );
  }

  Widget _buildCenterLogoHub(double size) {
    return AnimatedBuilder(
      animation: _floatAnimation,
      builder: (context, child) {
        return Transform.translate(
          offset: Offset(0, _floatAnimation.value * 0.45),
          child: child,
        );
      },
      child: SizedBox(
        width: size,
        height: size,
        child: Center(
          child: _buildLogoWidget(height: size * 0.92),
        ),
      ),
    )
        .animate()
        .fadeIn(duration: 500.ms)
        .scale(begin: const Offset(0.88, 0.88), end: const Offset(1, 1), curve: Curves.easeOutBack);
  }

  Widget _buildHubChip(
    int index,
    Color background,
    Color borderColor,
    ThemeData theme,
  ) {
    final (icon, label) = _hubItems[index];
    final floatDirection = index.isEven ? 1.0 : -1.0;
    final isLeft = index.isEven;

    return AnimatedBuilder(
      animation: _floatAnimation,
      builder: (context, child) {
        return Transform.translate(
          offset: Offset(0, _floatAnimation.value * floatDirection * 0.3),
          child: child,
        );
      },
      child: Container(
        width: 126,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: borderColor),
          boxShadow: [
            BoxShadow(
              color: _evGreen.withValues(alpha: theme.brightness == Brightness.dark ? 0.06 : 0.1),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 20, color: _evGreenDark),
            const SizedBox(width: 7),
            Flexible(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: theme.colorScheme.onSurface,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    )
        .animate()
        .fadeIn(duration: 450.ms, delay: (65 * index).ms)
        .slideX(
          begin: isLeft ? -0.12 : 0.12,
          end: 0,
          duration: 450.ms,
          delay: (65 * index).ms,
          curve: Curves.easeOutCubic,
        );
  }

  Widget _buildLogoWidget({required double height}) {
    return Image.asset(
      'assets/png/logo.png',
      height: height,
      errorBuilder: (context, error, stackTrace) {
        return Container(
          height: height,
          width: height,
          decoration: BoxDecoration(
            color: const Color(0xFF10b981).withValues(alpha: 0.1),
            shape: BoxShape.circle,
          ),
          child: Icon(
            Icons.electric_car_rounded,
            size: height * 0.5,
            color: const Color(0xFF10b981),
          ),
        );
      },
    );
  }

  Widget _buildEmailStep(ThemeData theme) {
    final cs = theme.colorScheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'Enter your email'.tr,
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.bold,
            color: cs.onSurface,
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 12),
        Text(
          'We will send a verification code'.tr,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: cs.onSurfaceVariant,
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 40),
        TextField(
          controller: _emailController,
          focusNode: _emailFocusNode,
          keyboardType: TextInputType.emailAddress,
          autofocus: true,
          textAlign: TextAlign.center,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w500,
          ),
          decoration: InputDecoration(
            hintText: 'you@example.com',
            hintStyle: TextStyle(
              color: cs.onSurfaceVariant.withValues(alpha: 0.6),
              fontWeight: FontWeight.normal,
            ),
            filled: true,
            fillColor: _emailFocused
                ? const Color(0xFF10b981).withValues(alpha: 0.06)
                : cs.surfaceContainerHighest,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(
                color: cs.outlineVariant,
                width: 1.5,
              ),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(
                color: cs.outlineVariant,
                width: 1.5,
              ),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: const BorderSide(
                color: Color(0xFF10b981),
                width: 2.5,
              ),
            ),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 24,
              vertical: 20,
            ),
            suffixIcon: _emailFocused
                ? const Icon(Icons.email_outlined, color: Color(0xFF10b981), size: 20)
                : null,
          ),
          onSubmitted: (_) => _sendOtp(),
        ),
        const SizedBox(height: 24),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton(
            onPressed: _isSending ? null : _sendOtp,
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF10b981),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 18),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              elevation: 0,
              disabledBackgroundColor: cs.surfaceContainerHighest,
            ),
            child: _isSending
                ? const SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(
                      color: Colors.white,
                      strokeWidth: 2,
                    ),
                  )
                : Text(
                    'Send Code'.tr,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
          ),
        ),
        const SizedBox(height: 16),
        TextButton(
          onPressed: () {
            setState(() => _step = LoginStep.choose);
            _animateTransition();
            _animateStepIn();
          },
          child: Text(
            '← Back'.tr,
            style: TextStyle(
              color: cs.onSurfaceVariant,
              fontSize: 15,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildOtpStep(ThemeData theme) {
    final cs = theme.colorScheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'Check your inbox'.tr,
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.bold,
            color: cs.onSurface,
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 12),
        Text(
          'Enter the 6-digit code sent to'.tr,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: cs.onSurfaceVariant,
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 4),
        Text(
          _emailController.text,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: const Color(0xFF10b981),
            fontWeight: FontWeight.w600,
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 40),
        Row(
          children: List.generate(6, (index) {
            return Expanded(
              child: Padding(
                padding: EdgeInsets.only(
                  left: index == 0 ? 0 : 4,
                  right: index == 5 ? 0 : 4,
                ),
                child: SizedBox(
                  height: 52,
                  child: TextField(
                    controller: _otpControllers[index],
                    focusNode: _otpFocusNodes[index],
                    keyboardType: TextInputType.number,
                    textAlign: TextAlign.center,
                    maxLength: 1,
                    style: TextStyle(
                      fontSize: MediaQuery.sizeOf(context).width < 360 ? 20 : 24,
                      fontWeight: FontWeight.bold,
                    ),
                    decoration: InputDecoration(
                      counterText: '',
                      filled: true,
                      fillColor: cs.surfaceContainerHighest,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(
                          color: Color(0xFF10b981),
                          width: 2,
                        ),
                      ),
                      contentPadding: EdgeInsets.zero,
                    ),
                    onChanged: (value) {
                      if (_verifyCooldown > 0) return;
                      if (value.isNotEmpty && index < 5) {
                        FocusScope.of(context).requestFocus(_otpFocusNodes[index + 1]);
                      }
                      if (_otpControllers.every((c) => c.text.isNotEmpty)) {
                        _verifyOtp();
                      }
                    },
                    onTap: () {
                      _otpControllers[index].selection = TextSelection.fromPosition(
                        TextPosition(offset: _otpControllers[index].text.length),
                      );
                    },
                  ),
                ),
              ),
            );
          }),
        ),
        const SizedBox(height: 32),
        if (_verifyCooldown > 0)
          Text(
            'Wait {n}s before trying again'.trf({'n': _verifyCooldown}),
            style: TextStyle(
              color: cs.error,
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
            textAlign: TextAlign.center,
          )
        else if (_isVerifying)
          const CircularProgressIndicator(
            color: Color(0xFF10b981),
            strokeWidth: 2,
          )
        else if (_resendCooldown > 0)
          Text(
            'Resend code in {n}s'.trf({'n': _resendCooldown}),
            style: TextStyle(
              color: cs.onSurfaceVariant,
              fontSize: 14,
            ),
          )
        else
          TextButton(
            onPressed: _sendOtp,
            child: Text(
              'Resend code'.tr,
              style: TextStyle(
                color: Color(0xFF10b981),
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        const SizedBox(height: 16),
        TextButton(
          onPressed: () {
            unawaited(_clearPendingCode());
            setState(() {
              _step = LoginStep.email;
              for (var c in _otpControllers) {
                c.clear();
              }
            });
            _animateTransition();
            _animateStepIn();
          },
          child: Text(
            '← Change email'.tr,
            style: TextStyle(
              color: cs.onSurfaceVariant,
              fontSize: 15,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ],
    );
  }
}

class _HubSpokePainter extends CustomPainter {
  _HubSpokePainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.4
      ..style = PaintingStyle.stroke;

    final ends = [
      Offset(size.width * 0.24, 38),
      Offset(size.width * 0.76, 38),
      Offset(54, size.height / 2),
      Offset(size.width - 54, size.height / 2),
      Offset(size.width * 0.28, size.height - 18),
      Offset(size.width * 0.72, size.height - 18),
    ];

    for (final end in ends) {
      canvas.drawLine(center, end, paint);
      canvas.drawCircle(end, 3, Paint()..color = color.withValues(alpha: 0.55));
    }

    canvas.drawCircle(
      center,
      6,
      Paint()..color = color.withValues(alpha: 0.35),
    );
  }

  @override
  bool shouldRepaint(covariant _HubSpokePainter oldDelegate) =>
      oldDelegate.color != color;
}
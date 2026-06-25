import 'dart:async';
import 'package:dotted_border/dotted_border.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/auth_provider.dart';

enum LoginStep { choose, email, otp }

const _welcomeFeatures = [
  ('⚡', 'Marketplace'),
  ('🔋', 'Battery Check'),
  ('🛠', 'Maintenance'),
  ('📍', 'Charging'),
  ('📚', 'Learning'),
  ('👥', 'Community'),
];

const _evGreen = Color(0xFF10b981);
const _evGreenLight = Color(0xFFecfdf5);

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
      List.generate(4, (index) => TextEditingController());
  final List<FocusNode> _otpFocusNodes = 
      List.generate(4, (index) => FocusNode());

  int _resendCooldown = 0;
  Timer? _resendTimer;
  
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

    _fadeController.forward();
    _slideController.forward();
    _stepSlideController.value = 1.0;
    _floatController.repeat(reverse: true);

    _emailFocusNode.addListener(() {
      setState(() => _emailFocused = _emailFocusNode.hasFocus);
    });
  }

  @override
  void dispose() {
    _resendTimer?.cancel();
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
      backgroundColor: _step == LoginStep.choose ? _evGreenLight : Colors.white,
      body: Stack(
        children: [
          if (_step == LoginStep.choose) const _WelcomeBackground(),
          SafeArea(
            child: Column(
              children: [
                if (_step != LoginStep.choose)
                  Padding(
                    padding: const EdgeInsets.only(top: 48, bottom: 24),
                    child: FadeTransition(
                      opacity: _fadeAnimation,
                      child: _buildLogoWidget(height: 120),
                    ),
                  ),

                Expanded(
                  child: Center(
                    child: SingleChildScrollView(
                      padding: EdgeInsets.symmetric(
                        horizontal: _step == LoginStep.choose ? 20 : 32,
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
                    padding: const EdgeInsets.only(bottom: 28, left: 20, right: 20),
                    child: FadeTransition(
                      opacity: _fadeAnimation,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _buildSocialProof(),
                          const SizedBox(height: 16),
                          _buildPrimaryJoinButton(),
                          const SizedBox(height: 12),
                          _buildExploreButton(),
                          const SizedBox(height: 12),
                          Text(
                            'By continuing, you agree to our Terms and Privacy Policy',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: Colors.grey.shade500,
                              fontSize: 11,
                            ),
                            textAlign: TextAlign.center,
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
      width: double.infinity,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF1a1a1a), Color(0xFF000000)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.25),
            blurRadius: 12,
            offset: const Offset(0, 6),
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
          child: const Padding(
            padding: EdgeInsets.symmetric(vertical: 18),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.bolt_rounded, size: 22, color: Colors.white),
                SizedBox(width: 10),
                Text(
                  'Join EVTOPIA Free',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                    letterSpacing: 0.3,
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
    return SizedBox(
      width: double.infinity,
      child: OutlinedButton(
        onPressed: _onSkip,
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(vertical: 18),
          backgroundColor: Colors.white.withValues(alpha: 0.7),
          side: BorderSide(color: _evGreen.withValues(alpha: 0.35), width: 1.5),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
        child: Text(
          'Explore First',
          style: TextStyle(
            color: Colors.grey.shade800,
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }

  Widget _buildSocialProof() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.75),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _evGreen.withValues(alpha: 0.2)),
        boxShadow: [
          BoxShadow(
            color: _evGreen.withValues(alpha: 0.08),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Text('⚡', style: TextStyle(fontSize: 20)),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              "Be Part of Ethiopia's EV Revolution",
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: Colors.grey.shade800,
                height: 1.3,
              ),
              textAlign: TextAlign.center,
            ),
          ),
        ],
      ),
    ).animate().fadeIn(duration: 500.ms, delay: 400.ms).slideY(begin: 0.15, end: 0);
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

  Widget _buildChooseStep(ThemeData theme) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(height: 8),
        Text(
          'The Future of Electric\nMobility in Ethiopia\nStarts Here',
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.bold,
            color: Colors.black87,
            height: 1.25,
            fontSize: 24,
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 12),
        Text(
          "Buy, Service, Learn and Connect with Ethiopia's fastest-growing EV community.",
          style: theme.textTheme.bodyMedium?.copyWith(
            color: Colors.grey.shade700,
            height: 1.45,
            fontSize: 15,
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 28),
        _buildLogoFeatureHub(),
      ],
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

  Widget _buildLogoFeatureHub() {
    const rowGap = 14.0;
    const logoSize = 108.0;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _buildHubRow(
          left: _buildFeatureChip(_welcomeFeatures[0], 0),
          center: const SizedBox(width: logoSize),
          right: _buildFeatureChip(_welcomeFeatures[1], 1),
        ),
        const SizedBox(height: rowGap),
        _buildHubRow(
          left: _buildFeatureChip(_welcomeFeatures[2], 2),
          center: _buildLogoWidget(height: logoSize),
          right: _buildFeatureChip(_welcomeFeatures[3], 3),
        ),
        const SizedBox(height: rowGap),
        _buildHubRow(
          left: _buildFeatureChip(_welcomeFeatures[4], 4),
          center: const SizedBox(width: logoSize),
          right: _buildFeatureChip(_welcomeFeatures[5], 5),
        ),
      ],
    );
  }

  Widget _buildHubRow({
    required Widget left,
    required Widget center,
    required Widget right,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Align(
            alignment: Alignment.centerLeft,
            child: left,
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: center,
        ),
        Expanded(
          child: Align(
            alignment: Alignment.centerRight,
            child: right,
          ),
        ),
      ],
    );
  }

  Widget _buildFeatureChip((String, String) feature, int index) {
    final (emoji, label) = feature;
    final floatDirection = index.isEven ? 1.0 : -1.0;

    return AnimatedBuilder(
      animation: _floatAnimation,
      builder: (context, child) {
        return Transform.translate(
          offset: Offset(0, _floatAnimation.value * floatDirection),
          child: child,
        );
      },
      child: DottedBorder(
        borderType: BorderType.RRect,
        radius: const Radius.circular(16),
        dashPattern: const [6, 4],
        color: _evGreen.withValues(alpha: 0.35),
        strokeWidth: 1.4,
        padding: EdgeInsets.zero,
        child: Container(
          width: 118,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.92),
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: _evGreen.withValues(alpha: 0.1),
                blurRadius: 8,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(emoji, style: const TextStyle(fontSize: 28, height: 1.1)),
              const SizedBox(height: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: Colors.grey.shade900,
                  height: 1.2,
                ),
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    )
        .animate()
        .fadeIn(
          duration: 450.ms,
          delay: (80 * index).ms,
          curve: Curves.easeOut,
        )
        .slideY(
          begin: 0.2,
          end: 0,
          duration: 450.ms,
          delay: (80 * index).ms,
          curve: Curves.easeOutCubic,
        );
  }

  Widget _buildEmailStep(ThemeData theme) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'Enter your email',
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.bold,
            color: Colors.black87,
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 12),
        Text(
          'We will send a verification code',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: Colors.grey.shade600,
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
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w500,
          ),
          decoration: InputDecoration(
            hintText: 'you@example.com',
            hintStyle: TextStyle(
              color: Colors.grey.shade400,
              fontWeight: FontWeight.normal,
            ),
            filled: true,
            fillColor: _emailFocused
                ? const Color(0xFF10b981).withValues(alpha: 0.06)
                : Colors.grey.shade50,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(
                color: Colors.grey.shade200,
                width: 1.5,
              ),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(
                color: Colors.grey.shade200,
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
              disabledBackgroundColor: Colors.grey.shade300,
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
                : const Text(
                    'Send Code',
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
            '← Back',
            style: TextStyle(
              color: Colors.grey.shade700,
              fontSize: 15,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildOtpStep(ThemeData theme) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'Check your inbox',
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.bold,
            color: Colors.black87,
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 12),
        Text(
          'Enter the 4-digit code sent to',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: Colors.grey.shade600,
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
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(4, (index) {
            return Container(
              margin: EdgeInsets.only(
                left: index == 0 ? 0 : 8,
                right: index == 3 ? 0 : 8,
              ),
              child: SizedBox(
                width: 64,
                height: 64,
                child: TextField(
                  controller: _otpControllers[index],
                  focusNode: _otpFocusNodes[index],
                  keyboardType: TextInputType.number,
                  textAlign: TextAlign.center,
                  maxLength: 1,
                  style: const TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.bold,
                  ),
                  decoration: InputDecoration(
                    counterText: '',
                    filled: true,
                    fillColor: Colors.grey.shade50,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: BorderSide.none,
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: const BorderSide(
                        color: Color(0xFF10b981),
                        width: 2,
                      ),
                    ),
                    contentPadding: EdgeInsets.zero,
                  ),
                  onChanged: (value) {
                    if (value.isNotEmpty && index < 3) {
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
            );
          }),
        ),
        const SizedBox(height: 32),
        if (_isVerifying)
          const CircularProgressIndicator(
            color: Color(0xFF10b981),
            strokeWidth: 2,
          )
        else if (_resendCooldown > 0)
          Text(
            'Resend code in ${_resendCooldown}s',
            style: TextStyle(
              color: Colors.grey.shade600,
              fontSize: 14,
            ),
          )
        else
          TextButton(
            onPressed: _sendOtp,
            child: const Text(
              'Resend code',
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
            '← Change email',
            style: TextStyle(
              color: Colors.grey.shade700,
              fontSize: 15,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ],
    );
  }
}

class _WelcomeBackground extends StatelessWidget {
  const _WelcomeBackground();

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: Stack(
        fit: StackFit.expand,
        children: [
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0xFFFAFFFE),
                  Color(0xFFecfdf5),
                  Color(0xFFd1fae5),
                ],
                stops: [0.0, 0.55, 1.0],
              ),
            ),
          ),
          CustomPaint(
            painter: _CircuitPatternPainter(
              color: _evGreen.withValues(alpha: 0.05),
            ),
          ),
          CustomPaint(
            painter: _CitySilhouettePainter(
              color: _evGreen.withValues(alpha: 0.07),
            ),
          ),
          Positioned(
            right: -20,
            bottom: 120,
            child: Icon(
              Icons.ev_station_rounded,
              size: 180,
              color: _evGreen.withValues(alpha: 0.05),
            ),
          ),
          Positioned(
            left: -30,
            top: 80,
            child: Icon(
              Icons.bolt_rounded,
              size: 140,
              color: _evGreen.withValues(alpha: 0.04),
            ),
          ),
        ],
      ),
    );
  }
}

class _CircuitPatternPainter extends CustomPainter {
  _CircuitPatternPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.2
      ..style = PaintingStyle.stroke;

    final nodePaint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    const spacing = 56.0;
    for (double x = 0; x < size.width; x += spacing) {
      for (double y = 0; y < size.height * 0.75; y += spacing) {
        if ((x / spacing + y / spacing).toInt() % 3 != 0) continue;

        final path = Path()
          ..moveTo(x, y)
          ..lineTo(x + spacing * 0.6, y)
          ..lineTo(x + spacing * 0.6, y + spacing * 0.45);

        canvas.drawPath(path, paint);
        canvas.drawCircle(Offset(x, y), 2.2, nodePaint);
        canvas.drawCircle(Offset(x + spacing * 0.6, y + spacing * 0.45), 2.2, nodePaint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _CircuitPatternPainter oldDelegate) =>
      oldDelegate.color != color;
}

class _CitySilhouettePainter extends CustomPainter {
  _CitySilhouettePainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    final baseY = size.height * 0.88;
    final buildings = [
      (0.04, 0.10, 0.55),
      (0.10, 0.07, 0.42),
      (0.16, 0.09, 0.62),
      (0.24, 0.12, 0.48),
      (0.35, 0.08, 0.70),
      (0.42, 0.11, 0.52),
      (0.52, 0.14, 0.78),
      (0.63, 0.09, 0.58),
      (0.72, 0.11, 0.65),
      (0.82, 0.08, 0.45),
      (0.90, 0.10, 0.60),
    ];

    for (final (xRatio, wRatio, hRatio) in buildings) {
      final rect = Rect.fromLTWH(
        size.width * xRatio,
        baseY - size.height * hRatio,
        size.width * wRatio,
        size.height * hRatio,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(2)),
        paint,
      );
    }

    canvas.drawRect(
      Rect.fromLTWH(0, baseY, size.width, size.height - baseY),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant _CitySilhouettePainter oldDelegate) =>
      oldDelegate.color != color;
}
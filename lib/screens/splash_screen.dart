import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';

/// Same colour as the phone's own launch screen (Android launch_background,
/// iOS LaunchScreen.storyboard), so the hand-over is seamless.
const kSplashBackground = Color(0xFF08140E);

/// Shows [SplashScreen] when the app starts, until [ready] is true and the
/// animation has played, then fades to [child]. Only the first time in a run:
/// later rebuilds go straight to [child].
class SplashGate extends StatefulWidget {
  const SplashGate({super.key, required this.ready, required this.child});

  /// True once the app knows what to show (session restored or not).
  final bool ready;
  final Widget child;

  @override
  State<SplashGate> createState() => _SplashGateState();
}

class _SplashGateState extends State<SplashGate> {
  /// Shortest time the splash stays, so the animation isn't cut off.
  static const _minimum = Duration(milliseconds: 1900);

  /// Longest wait, so a slow network never keeps people on the splash.
  static const _maximum = Duration(seconds: 6);

  static bool _shownThisRun = false;

  bool _minDone = false;
  bool _timedOut = false;
  Timer? _minTimer;
  Timer? _maxTimer;

  bool get _showSplash => !_shownThisRun && !(_minDone && (widget.ready || _timedOut));

  @override
  void initState() {
    super.initState();
    if (_shownThisRun) return;
    _minTimer = Timer(_minimum, () {
      if (mounted) setState(() => _minDone = true);
    });
    _maxTimer = Timer(_maximum, () {
      if (mounted) setState(() => _timedOut = true);
    });
  }

  @override
  void didUpdateWidget(covariant SplashGate oldWidget) {
    super.didUpdateWidget(oldWidget);
    _markDoneIfFinished();
  }

  void _markDoneIfFinished() {
    if (!_shownThisRun && !_showSplash) {
      _shownThisRun = true;
      _minTimer?.cancel();
      _maxTimer?.cancel();
    }
  }

  @override
  void dispose() {
    _minTimer?.cancel();
    _maxTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final splash = _showSplash;
    if (!splash) _markDoneIfFinished();
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 420),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      child: splash
          ? const SplashScreen(key: ValueKey('splash'))
          : KeyedSubtree(key: const ValueKey('app'), child: widget.child),
    );
  }
}

/// Dark green launch screen: the logo breathes in a soft green glow, moves up
/// as the white EVTOPIA name and tagline appear, and a thin bar charges at the
/// bottom.
class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  static const _green = Color(0xFF22C55E);

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final bottom = MediaQuery.paddingOf(context).bottom;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: kSplashBackground,
      ),
      child: Material(
        color: kSplashBackground,
        child: Stack(
          fit: StackFit.expand,
          children: [
            // Soft green glow behind the logo.
            Center(
              child: Container(
                width: size.width * 1.1,
                height: size.width * 1.1,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      _green.withValues(alpha: 0.28),
                      _green.withValues(alpha: 0.08),
                      _green.withValues(alpha: 0),
                    ],
                    stops: const [0, 0.45, 1],
                  ),
                ),
              )
                  .animate()
                  .fadeIn(duration: 700.ms, curve: Curves.easeOut)
                  .scale(begin: const Offset(0.6, 0.6), end: const Offset(1, 1), duration: 900.ms, curve: Curves.easeOutCubic)
                  // Then it breathes gently until the app is ready.
                  .animate(delay: 900.ms, onPlay: (c) => c.repeat(reverse: true))
                  .scale(begin: const Offset(1, 1), end: const Offset(1.08, 1.08), duration: 1400.ms, curve: Curves.easeInOut),
            ),

            // Logo, name and tagline. The logo starts exactly where the phone's
            // launch screen drew it (centre, 110 wide) and then moves up.
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Image.asset('assets/images/splash_mark.png', width: 110, filterQuality: FilterQuality.high)
                      .animate()
                      .scale(begin: const Offset(1, 1), end: const Offset(1.08, 1.08), duration: 380.ms, curve: Curves.easeOut)
                      .then()
                      .scale(begin: const Offset(1, 1), end: const Offset(1 / 1.08, 1 / 1.08), duration: 320.ms, curve: Curves.easeInOut),
                  // Name and tagline grow in under the logo, nudging it upward.
                  _Reveal(
                    delay: 450.ms,
                    child: Padding(
                      padding: const EdgeInsets.only(top: 26),
                      child: Column(
                        children: [
                          Image.asset('assets/images/splash_wordmark.png', width: 210, filterQuality: FilterQuality.high)
                              .animate(delay: 500.ms)
                              .fadeIn(duration: 450.ms)
                              .slideY(begin: 0.6, end: 0, duration: 500.ms, curve: Curves.easeOutCubic),
                          const SizedBox(height: 12),
                          Text(
                            'Driving the Future, Honoring the Past',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.62),
                              fontSize: 13,
                              letterSpacing: 0.4,
                              fontWeight: FontWeight.w500,
                            ),
                          )
                              .animate(delay: 750.ms)
                              .fadeIn(duration: 450.ms)
                              .slideY(begin: 0.8, end: 0, duration: 500.ms, curve: Curves.easeOutCubic),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // Charging bar at the bottom.
            Positioned(
              left: 0,
              right: 0,
              bottom: 48 + bottom,
              child: Center(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(3),
                  child: SizedBox(
                    width: 128,
                    height: 4,
                    child: Stack(
                      children: [
                        Container(color: Colors.white.withValues(alpha: 0.10)),
                        FractionallySizedBox(
                          widthFactor: 1,
                          alignment: Alignment.centerLeft,
                          child: Container(
                            decoration: const BoxDecoration(
                              gradient: LinearGradient(colors: [Color(0xFF16A05A), _green, Color(0xFF86EFAC)]),
                            ),
                          ),
                        )
                            .animate(onPlay: (c) => c.repeat())
                            .scaleX(begin: 0, end: 1, alignment: Alignment.centerLeft, duration: 1500.ms, curve: Curves.easeInOutCubic)
                            .then()
                            .fadeOut(duration: 250.ms),
                      ],
                    ),
                  ),
                ),
              ).animate(delay: 900.ms).fadeIn(duration: 400.ms),
            ),
          ],
        ),
      ),
    );
  }
}

/// Grows its child's height from zero after [delay], so the content above it
/// glides upward instead of jumping.
class _Reveal extends StatefulWidget {
  const _Reveal({required this.delay, required this.child});

  final Duration delay;
  final Widget child;

  @override
  State<_Reveal> createState() => _RevealState();
}

class _RevealState extends State<_Reveal> {
  bool _open = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer(widget.delay, () {
      if (mounted) setState(() => _open = true);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedSize(
      duration: const Duration(milliseconds: 600),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: _open ? widget.child : const SizedBox(width: 210),
    );
  }
}

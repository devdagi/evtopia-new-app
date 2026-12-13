import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/i18n/app_strings.dart';
import '../providers/app_language_provider.dart';
import 'splash_screen.dart' show kSplashBackground;

const _onboardingSeenKey = 'onboarding_seen_v1';

/// True once the person has finished or skipped the welcome screens.
/// Read before the first frame by [loadOnboardingSeen].
bool onboardingSeen = true;

/// Reads whether the welcome screens were already shown on this phone.
Future<void> loadOnboardingSeen() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    onboardingSeen = prefs.getBool(_onboardingSeenKey) ?? false;
  } catch (_) {
    onboardingSeen = true; // never block the app on storage trouble
  }
}

/// Whether the welcome screens are finished in this run (drives AuthWrapper).
final onboardingDoneProvider = StateProvider<bool>((ref) => onboardingSeen);

/// People who are already signed in (e.g. after an app update) never need the
/// welcome screens, even if they sign out later.
void markOnboardingSeenQuietly() {
  if (!onboardingSeen) _markOnboardingSeen();
}

Future<void> _markOnboardingSeen() async {
  onboardingSeen = true;
  try {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_onboardingSeenKey, true);
  } catch (_) {}
}

class _Page {
  const _Page({
    required this.icon,
    required this.title,
    required this.body,
    required this.chips,
  });

  final IconData icon;
  final String title;
  final String body;
  final List<(IconData, String)> chips;
}

/// Welcome screens shown once, the first time the app opens after install:
/// what EVTOPIA does, with the app language chosen right at the top.
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key, required this.onDone});

  /// Called after "Get started" or "Skip"; the app then shows login or home.
  final VoidCallback onDone;

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  static const _green = Color(0xFF22C55E);
  static const _greenDeep = Color(0xFF16A05A);

  final _pager = PageController();
  int _page = 0;

  List<_Page> get _pages => [
        _Page(
          icon: Icons.electric_car_rounded,
          title: 'Find your next EV'.tr,
          body: 'Browse electric cars in Ethiopia, compare prices and specs, and save the ones you love.'.tr,
          chips: [
            (Icons.sell_outlined, 'Prices'.tr),
            (Icons.battery_charging_full_rounded, 'Range'.tr),
            (Icons.favorite_border_rounded, 'Favorites'.tr),
          ],
        ),
        _Page(
          icon: Icons.storefront_rounded,
          title: 'Visit trusted showrooms'.tr,
          body: 'See verified showrooms and what they have in stock, then call or get directions.'.tr,
          chips: [
            (Icons.verified_rounded, 'Verified'.tr),
            (Icons.near_me_outlined, 'Directions'.tr),
            (Icons.call_outlined, 'Call'.tr),
          ],
        ),
        _Page(
          icon: Icons.garage_rounded,
          title: 'Care for your EV'.tr,
          body: 'Add your car to My EV, book a service and follow its battery health reports.'.tr,
          chips: [
            (Icons.build_outlined, 'Service'.tr),
            (Icons.health_and_safety_outlined, 'Battery health'.tr),
            (Icons.menu_book_outlined, 'EV guides'.tr),
          ],
        ),
      ];

  bool get _isLast => _page == _pages.length - 1;

  @override
  void dispose() {
    _pager.dispose();
    super.dispose();
  }

  Future<void> _finish() async {
    HapticFeedback.mediumImpact();
    await _markOnboardingSeen();
    if (mounted) widget.onDone();
  }

  void _next() {
    if (_isLast) {
      _finish();
      return;
    }
    HapticFeedback.selectionClick();
    _pager.nextPage(duration: const Duration(milliseconds: 420), curve: Curves.easeOutCubic);
  }

  @override
  Widget build(BuildContext context) {
    final lang = ref.watch(appLanguageProvider);
    final pages = _pages;
    final top = MediaQuery.paddingOf(context).top;
    final bottom = MediaQuery.paddingOf(context).bottom;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: kSplashBackground,
      ),
      child: Scaffold(
        backgroundColor: kSplashBackground,
        body: Column(
          children: [
            // Language and Skip.
            Padding(
              padding: EdgeInsets.fromLTRB(20, top + 12, 12, 0),
              child: Row(
                children: [
                  _LanguageSwitch(
                    lang: lang,
                    onChanged: (l) {
                      HapticFeedback.selectionClick();
                      ref.read(appLanguageProvider.notifier).set(l);
                    },
                  ),
                  const Spacer(),
                  AnimatedOpacity(
                    duration: const Duration(milliseconds: 200),
                    opacity: _isLast ? 0 : 1,
                    child: TextButton(
                      onPressed: _isLast ? null : _finish,
                      style: TextButton.styleFrom(foregroundColor: Colors.white.withValues(alpha: 0.75)),
                      child: Text('Skip'.tr, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: PageView.builder(
                controller: _pager,
                itemCount: pages.length,
                onPageChanged: (i) => setState(() => _page = i),
                itemBuilder: (context, i) => _PageView(page: pages[i], key: ValueKey('page-$i-$lang')),
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(24, 8, 24, 20 + bottom),
              child: Column(
                children: [
                  // Page dots: the current one is a long green pill.
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(pages.length, (i) {
                      final active = i == _page;
                      return AnimatedContainer(
                        duration: const Duration(milliseconds: 300),
                        curve: Curves.easeOutCubic,
                        margin: const EdgeInsets.symmetric(horizontal: 4),
                        width: active ? 26 : 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: active ? _green : Colors.white.withValues(alpha: 0.22),
                          borderRadius: BorderRadius.circular(4),
                        ),
                      );
                    }),
                  ),
                  const SizedBox(height: 26),
                  SizedBox(
                    width: double.infinity,
                    height: 56,
                    child: FilledButton(
                      onPressed: _next,
                      style: FilledButton.styleFrom(
                        backgroundColor: _greenDeep,
                        foregroundColor: Colors.white,
                        shape: const StadiumBorder(),
                        elevation: 0,
                      ),
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 220),
                        child: Row(
                          key: ValueKey(_isLast),
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              _isLast ? 'Get started'.tr : 'Next'.tr,
                              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                            ),
                            const SizedBox(width: 8),
                            Icon(_isLast ? Icons.bolt_rounded : Icons.arrow_forward_rounded, size: 20),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One welcome page: a glowing picture made of icons, then the title and text.
class _PageView extends StatelessWidget {
  const _PageView({super.key, required this.page});

  final _Page page;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final art = (box.maxHeight * 0.52).clamp(200.0, 320.0);
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 28),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              SizedBox(width: art, height: art, child: _Art(page: page, size: art)),
              const SizedBox(height: 28),
              Text(
                page.title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 27,
                  height: 1.15,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.6,
                ),
              ).animate().fadeIn(duration: 400.ms, delay: 120.ms).slideY(begin: 0.25, end: 0, duration: 450.ms, delay: 120.ms, curve: Curves.easeOutCubic),
              const SizedBox(height: 12),
              Text(
                page.body,
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white.withValues(alpha: 0.66), fontSize: 15, height: 1.5),
              ).animate().fadeIn(duration: 400.ms, delay: 220.ms).slideY(begin: 0.25, end: 0, duration: 450.ms, delay: 220.ms, curve: Curves.easeOutCubic),
            ],
          ),
        );
      },
    );
  }
}

/// Big green icon in glowing rings, with three small labels floating around it.
class _Art extends StatelessWidget {
  const _Art({required this.page, required this.size});

  final _Page page;
  final double size;

  static const _green = Color(0xFF22C55E);

  @override
  Widget build(BuildContext context) {
    final positions = [
      Alignment(-0.95, -0.62),
      Alignment(0.98, -0.12),
      Alignment(-0.78, 0.82),
    ];
    return Stack(
      clipBehavior: Clip.none,
      alignment: Alignment.center,
      children: [
        // Glow.
        Container(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(colors: [
              _green.withValues(alpha: 0.30),
              _green.withValues(alpha: 0.06),
              _green.withValues(alpha: 0),
            ], stops: const [0, 0.5, 1]),
          ),
        ).animate(onPlay: (c) => c.repeat(reverse: true)).scale(
              begin: const Offset(0.94, 0.94),
              end: const Offset(1.04, 1.04),
              duration: 2200.ms,
              curve: Curves.easeInOut,
            ),
        // Rings.
        for (final f in [0.78, 0.56])
          Container(
            width: size * f,
            height: size * f,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white.withValues(alpha: f == 0.78 ? 0.06 : 0.10)),
            ),
          ),
        // Main icon.
        Container(
          width: size * 0.38,
          height: size * 0.38,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF34D27A), Color(0xFF0F7A43)],
            ),
            boxShadow: [BoxShadow(color: _green.withValues(alpha: 0.45), blurRadius: 30, offset: const Offset(0, 10))],
          ),
          child: Icon(page.icon, color: Colors.white, size: size * 0.18),
        ).animate().scale(begin: const Offset(0.6, 0.6), end: const Offset(1, 1), duration: 500.ms, curve: Curves.easeOutBack),
        // Floating labels.
        for (var i = 0; i < page.chips.length && i < positions.length; i++)
          Align(
            alignment: positions[i],
            child: _Chip(icon: page.chips[i].$1, label: page.chips[i].$2)
                .animate(delay: (260 + i * 110).ms)
                .fadeIn(duration: 380.ms)
                .scale(begin: const Offset(0.7, 0.7), end: const Offset(1, 1), duration: 420.ms, curve: Curves.easeOutBack)
                .then()
                .animate(onPlay: (c) => c.repeat(reverse: true))
                .moveY(begin: 0, end: i.isEven ? -6 : 6, duration: (1700 + i * 300).ms, curve: Curves.easeInOut),
          ),
      ],
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 7, 13, 7),
      decoration: BoxDecoration(
        color: const Color(0xFF13241B),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.35), blurRadius: 16, offset: const Offset(0, 6))],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 26,
            height: 26,
            decoration: BoxDecoration(
              color: const Color(0xFF22C55E).withValues(alpha: 0.16),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 15, color: const Color(0xFF4ADE80)),
          ),
          const SizedBox(width: 7),
          Text(
            label,
            style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}

/// "EN | አማ" switch for the app language.
class _LanguageSwitch extends StatelessWidget {
  const _LanguageSwitch({required this.lang, required this.onChanged});

  final String lang;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    Widget option(String code, String label) {
      final selected = lang == code;
      return GestureDetector(
        onTap: () => onChanged(code),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: selected ? const Color(0xFF16A05A) : Colors.transparent,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: selected ? Colors.white : Colors.white.withValues(alpha: 0.6),
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      );
    }

    return Semantics(
      label: 'Language'.tr,
      child: Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.07),
          borderRadius: BorderRadius.circular(21),
          border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [option('en', 'English'), option('am', 'አማርኛ')],
        ),
      ),
    );
  }
}

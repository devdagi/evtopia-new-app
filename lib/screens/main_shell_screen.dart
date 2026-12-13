import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';
import 'package:flutter/services.dart';

import '../providers/auth_provider.dart';
import '../providers/home_provider.dart';
import '../providers/notification_provider.dart';
import '../core/navigation/notification_router.dart';
import '../services/fcm_service.dart';
import 'blogs_screen.dart';
import 'home_tab_screen.dart';
import 'my_car_screen.dart';
import 'products_screen.dart';
import 'profile_screen.dart';
import '../core/i18n/app_strings.dart';
import '../widgets/auth_required.dart';

/// Invisible widget that polls notification count every 20 seconds. Must be built
/// under a [ProviderScope] so [ref] is available.
class _NotificationPollingController extends ConsumerStatefulWidget {
  const _NotificationPollingController();

  @override
  ConsumerState<_NotificationPollingController> createState() =>
      _NotificationPollingControllerState();
}

class _NotificationPollingControllerState
    extends ConsumerState<_NotificationPollingController> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _startPolling());
  }

  void _startPolling() {
    _timer?.cancel();
    final userId = ref.read(authProvider).user?.id;
    if (userId == null || userId <= 0) return;
    _timer = Timer.periodic(const Duration(seconds: 20), (_) {
      if (!mounted) {
        _timer?.cancel();
        return;
      }
      final uid = ref.read(authProvider).user?.id;
      if (uid != null && uid > 0) {
        ref.read(notificationProvider.notifier).refreshUnreadCount(uid);
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

/// Bottom tab positions; [mainTabRequestNotifier] takes these numbers.
abstract final class MainTab {
  static const home = 0;
  static const evs = 1;
  static const myEv = 2;
  static const articles = 3;
  static const profile = 4;
}

/// Main shell after login: bottom nav with Home, EV's, My EV, Articles, Profile.
class MainShellScreen extends ConsumerStatefulWidget {
  const MainShellScreen({super.key});

  @override
  ConsumerState<MainShellScreen> createState() => _MainShellScreenState();
}

class _MainShellScreenState extends ConsumerState<MainShellScreen> {
  int _currentIndex = 0;
  /// Lazy tabs: only build screens after user has visited that tab (reduces initial jank).
  final Set<int> _visitedTabs = {0};
  bool _homeCounted = false;

  @override
  void initState() {
    super.initState();
    mainTabRequestNotifier.addListener(_onTabRequest);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(FcmService.instance.syncPendingToken());
      // Open a page a notification tap asked for before the app was ready.
      if (mounted) {
        _homeCounted = true;
        NotificationRouter.homeReady();
      }
    });
  }

  @override
  void dispose() {
    if (_homeCounted) NotificationRouter.homeGone();
    mainTabRequestNotifier.removeListener(_onTabRequest);
    super.dispose();
  }

  void _onTabRequest() {
    final index = mainTabRequestNotifier.value;
    if (index != null && index >= 0 && index < _tabs.length && mounted) {
      mainTabRequestNotifier.value = null;
      if (index == MainTab.myEv && !requireAuth(context, ref, intendedRoute: '/my-car')) return;
      setState(() {
        _visitedTabs.add(index);
        _currentIndex = index;
      });
    }
  }

  void _onTabTap(int index) {
    // My EV needs an account: send guests to sign in instead.
    if (index == MainTab.myEv && !requireAuth(context, ref, intendedRoute: '/my-car')) return;
    setState(() {
      _visitedTabs.add(index);
      _currentIndex = index;
    });
  }

  // A getter so the names follow the app language when it changes.
  static List<_NavItem> get _tabs => [
    _NavItem(label: 'Home'.tr, icon: Icons.home_rounded, outlinedIcon: Icons.home_outlined),
    _NavItem(label: 'EVs'.tr, icon: Icons.electric_car_rounded, outlinedIcon: Icons.electric_car_outlined),
    _NavItem(label: 'My EV'.tr, icon: Icons.directions_car_filled_rounded, outlinedIcon: Icons.directions_car_outlined),
    _NavItem(label: 'Articles'.tr, icon: Icons.article_rounded, outlinedIcon: Icons.article_outlined),
    _NavItem(label: 'Profile'.tr, icon: Icons.person_rounded, outlinedIcon: Icons.person_outline_rounded),
  ];

  @override
  Widget build(BuildContext context) {
    final signedIn = ref.watch(authProvider).isAuthenticated;
    // Signed out while on My EV: go back Home.
    if (!signedIn && _currentIndex == MainTab.myEv) {
      _currentIndex = MainTab.home;
    }
    return Scaffold(
      extendBody: true,
      body: Consumer(
        builder: (context, ref, _) {
          final showBanner = ref.watch(authProvider).shouldShowVerifyEmailBanner;
          final dismissed = ref.watch(verifyBannerDismissedProvider);
          return Stack(
            children: [
              IndexedStack(
                index: _currentIndex,
                children: [
                  if (_visitedTabs.contains(0)) const HomeTabScreen() else const SizedBox.shrink(),
                  if (_visitedTabs.contains(1)) const ProductsScreen() else const SizedBox.shrink(),
                  if (_visitedTabs.contains(MainTab.myEv) && signedIn) const _MyEvTab() else const SizedBox.shrink(),
                  if (_visitedTabs.contains(MainTab.articles)) const BlogsScreen() else const SizedBox.shrink(),
                  if (_visitedTabs.contains(MainTab.profile)) const ProfileScreen() else const SizedBox.shrink(),
                ],
              ),
              const Positioned(left: 0, top: 0, child: _NotificationPollingController()),
              if (showBanner && !dismissed)
                Positioned(
                  left: 0,
                  right: 0,
                  top: 0,
                  child: _VerifyEmailDropBanner(
                    onDismiss: () {
                      ref.read(verifyBannerDismissedProvider.notifier).state = true;
                    },
                  ),
                ),
            ],
          );
        },
      ),
      bottomNavigationBar: _CurvedBottomNav(
        currentIndex: _currentIndex,
        onTap: _onTabTap,
        items: _tabs,
      ),
    );
  }
}

/// Drop-from-top banner: "Verify your email" with action to go to verify flow. Can be dismissed (hide).
class _VerifyEmailDropBanner extends StatefulWidget {
  const _VerifyEmailDropBanner({this.onDismiss});

  final VoidCallback? onDismiss;

  @override
  State<_VerifyEmailDropBanner> createState() => _VerifyEmailDropBannerState();
}

class _VerifyEmailDropBannerState extends State<_VerifyEmailDropBanner>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<Offset> _slide;
  final AudioPlayer _notificationPlayer = AudioPlayer();
  static const _displayDuration = Duration(seconds: 4);
  static const _notificationSoundAsset = 'assets/sounds/notification.mp3';

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 350),
    );
    _slide = Tween<Offset>(
      begin: const Offset(0, -1),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic));
    _controller.forward().then((_) {
      if (mounted) _playNotificationSound();
    });
    // Auto-hide: after display duration, slide up then dismiss
    Future.delayed(_displayDuration, () async {
      if (!mounted) return;
      await _controller.reverse();
      if (mounted) widget.onDismiss?.call();
    });
  }

  Future<void> _playNotificationSound() async {
    try {
      // Avoid noisy ExoPlayer errors when the asset is missing or not audio.
      await rootBundle.load(_notificationSoundAsset);
      await _notificationPlayer.setAsset(_notificationSoundAsset);
      await _notificationPlayer.play();
    } catch (_) {
      // Ignore if asset missing or playback fails
    }
  }

  @override
  void dispose() {
    _notificationPlayer.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return SlideTransition(
      position: _slide,
      child: Padding(
        padding: EdgeInsets.only(
          top: MediaQuery.of(context).padding.top + 8,
          left: 16,
          right: 16,
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
            child: Container(
              padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: isDark
                      ? [
                          theme.colorScheme.surfaceContainerHigh.withValues(alpha: 0.92),
                          theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.88),
                        ]
                      : [
                          theme.colorScheme.surface.withValues(alpha: 0.98),
                          theme.colorScheme.surfaceContainerLow.withValues(alpha: 0.95),
                        ],
                ),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.08)
                      : Colors.white.withValues(alpha: 0.7),
                  width: 1,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: isDark ? 0.35 : 0.12),
                    blurRadius: 24,
                    offset: const Offset(0, 8),
                    spreadRadius: -4,
                  ),
                ],
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primaryContainer.withValues(alpha: 0.6),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(
                      Icons.mark_email_unread_rounded,
                      color: theme.colorScheme.onPrimaryContainer,
                      size: 26,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Verify your email'.tr,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.2,
                            color: theme.colorScheme.onSurface,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Tap to secure your account'.tr,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: () {
                      Navigator.of(context).pushNamed('/verify-email');
                    },
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                      minimumSize: Size.zero,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      backgroundColor: theme.colorScheme.primary,
                    ),
                    child: Text('Verify'.tr),
                  ),
                  if (widget.onDismiss != null) ...[
                    const SizedBox(width: 4),
                    Material(
                      color: Colors.transparent,
                      child: InkWell(
                        onTap: widget.onDismiss,
                        borderRadius: BorderRadius.circular(10),
                        child: Padding(
                          padding: const EdgeInsets.all(8),
                          child: Icon(
                            Icons.close_rounded,
                            size: 20,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// My EV as a tab. It has its own bottom buttons (Save, Book a service), so it
/// sits above the floating tab bar instead of under it.
class _MyEvTab extends StatelessWidget {
  const _MyEvTab();

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    return ColoredBox(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: Padding(
        padding: EdgeInsets.only(bottom: _CurvedBottomNav.occupied + bottom),
        child: MediaQuery.removePadding(
          context: context,
          removeBottom: true,
          child: const MyCarScreen(),
        ),
      ),
    );
  }
}

class _NavItem {
  const _NavItem({required this.label, required this.icon, IconData? outlinedIcon})
      : outlinedIcon = outlinedIcon ?? icon;
  final String label;
  final IconData icon;
  final IconData outlinedIcon;
}

/// Floating, frosted tab bar. Every tab shows its icon and name; a soft green
/// pill slides to the open tab. My EV sits in the middle as a raised green
/// button, and Profile gets a red dot when there are unread notifications.
class _CurvedBottomNav extends ConsumerWidget {
  const _CurvedBottomNav({
    required this.currentIndex,
    required this.onTap,
    required this.items,
  });

  final int currentIndex;
  final ValueChanged<int> onTap;
  final List<_NavItem> items;

  /// Height of the bar itself (the My EV button rises above it).
  static const barHeight = 66.0;

  /// Space the bar takes above the phone's own bottom inset.
  static const occupied = barHeight + 10;

  static const _green = Color(0xFF16A05A);
  static const _greenDark = Color(0xFF4ADE80);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = isDark ? _greenDark : _green;
    final surface = isDark ? const Color(0xFF1A1F24) : Colors.white;
    final border = isDark ? Colors.white.withValues(alpha: 0.08) : const Color(0xFFE6E8EB);
    final idle = isDark ? Colors.white.withValues(alpha: 0.55) : const Color(0xFF6B7280);
    final fadeColor = isDark ? const Color(0xFF0F1216) : Colors.white;
    final unread = ref.watch(notificationProvider.select((s) => s.unreadCount));
    final centerIndex = items.length ~/ 2;

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [fadeColor.withValues(alpha: 0), fadeColor.withValues(alpha: 0.9), fadeColor],
          stops: const [0, 0.5, 1],
        ),
      ),
      padding: EdgeInsets.fromLTRB(14, 22, 14, 10 + MediaQuery.paddingOf(context).bottom),
      child: SizedBox(
        height: barHeight,
        // Measured here (not inside the Stack) so the highlight can be a direct
        // Positioned child of the Stack.
        child: LayoutBuilder(
          builder: (context, box) {
            final slot = box.maxWidth / items.length;
            return Stack(
          clipBehavior: Clip.none,
          children: [
            // The frosted bar.
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(26),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: isDark ? 0.45 : 0.10),
                      blurRadius: 26,
                      offset: const Offset(0, 10),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(26),
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                    child: Container(
                      decoration: BoxDecoration(
                        color: surface.withValues(alpha: isDark ? 0.86 : 0.92),
                        borderRadius: BorderRadius.circular(26),
                        border: Border.all(color: border),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            // Sliding highlight behind the open tab (hidden for the middle button).
            AnimatedPositioned(
                  duration: const Duration(milliseconds: 320),
                  curve: Curves.easeOutBack,
                  left: slot * currentIndex + (slot - 54) / 2,
                  top: 8,
                  child: AnimatedOpacity(
                    duration: const Duration(milliseconds: 200),
                    opacity: currentIndex == centerIndex ? 0 : 1,
                    child: Container(
                      width: 54,
                      height: 30,
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: isDark ? 0.18 : 0.12),
                        borderRadius: BorderRadius.circular(15),
                      ),
                    ),
                  ),
                ),
            Row(
              children: List.generate(items.length, (i) {
                final item = items[i];
                final selected = i == currentIndex;
                final center = i == centerIndex;
                return Expanded(
                  child: Semantics(
                    button: true,
                    selected: selected,
                    label: item.label,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        if (!selected) HapticFeedback.selectionClick();
                        onTap(i);
                      },
                      child: center
                          ? _CenterTab(item: item, selected: selected, accent: accent, idle: idle, isDark: isDark)
                          : _Tab(
                              item: item,
                              selected: selected,
                              accent: accent,
                              idle: idle,
                              showDot: i == items.length - 1 && unread > 0,
                            ),
                    ),
                  ),
                );
              }),
            ),
          ],
            );
          },
        ),
      ),
    );
  }
}

/// A regular tab: icon in the highlight, name under it.
class _Tab extends StatelessWidget {
  const _Tab({
    required this.item,
    required this.selected,
    required this.accent,
    required this.idle,
    required this.showDot,
  });

  final _NavItem item;
  final bool selected;
  final Color accent;
  final Color idle;
  final bool showDot;

  @override
  Widget build(BuildContext context) {
    final color = selected ? accent : idle;
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        SizedBox(
          height: 30,
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: [
              AnimatedScale(
                scale: selected ? 1.08 : 1,
                duration: const Duration(milliseconds: 260),
                curve: Curves.easeOutBack,
                child: Icon(selected ? item.icon : item.outlinedIcon, size: 23, color: color),
              ),
              if (showDot)
                Positioned(
                  top: 2,
                  right: -5,
                  child: Container(
                    width: 9,
                    height: 9,
                    decoration: BoxDecoration(
                      color: const Color(0xFFEF4444),
                      shape: BoxShape.circle,
                      border: Border.all(color: Theme.of(context).colorScheme.surface, width: 1.5),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 3),
        _TabLabel(text: item.label, color: color, bold: selected),
      ],
    );
  }
}

/// The middle tab (My EV): a raised green button above the bar.
class _CenterTab extends StatelessWidget {
  const _CenterTab({
    required this.item,
    required this.selected,
    required this.accent,
    required this.idle,
    required this.isDark,
  });

  final _NavItem item;
  final bool selected;
  final Color accent;
  final Color idle;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final fg = isDark ? const Color(0xFF04140A) : Colors.white;
    // The button rises above the bar; the name stays on the bar's baseline.
    return Stack(
      clipBehavior: Clip.none,
      alignment: Alignment.topCenter,
      children: [
        Positioned(
          top: -20,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 260),
            curve: Curves.easeOutCubic,
            width: 54,
            height: 54,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: isDark
                    ? const [Color(0xFF4ADE80), Color(0xFF22C55E)]
                    : const [Color(0xFF22B867), Color(0xFF0F7A43)],
              ),
              border: Border.all(
                color: isDark ? const Color(0xFF0F1216) : Colors.white,
                width: 4,
              ),
              boxShadow: [
                BoxShadow(
                  color: accent.withValues(alpha: selected ? 0.55 : 0.32),
                  blurRadius: selected ? 18 : 12,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: AnimatedScale(
              scale: selected ? 1.1 : 1,
              duration: const Duration(milliseconds: 260),
              curve: Curves.easeOutBack,
              // Car with a small lightning bolt: "your EV".
              child: SizedBox(
                width: 30,
                height: 30,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned(
                      left: 0,
                      bottom: 1,
                      child: Icon(Icons.directions_car_filled_rounded, size: 25, color: fg),
                    ),
                    Positioned(
                      right: -2,
                      top: -1,
                      child: Container(
                        width: 15,
                        height: 15,
                        decoration: BoxDecoration(
                          color: fg,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.bolt_rounded,
                          size: 12,
                          color: isDark ? const Color(0xFF22C55E) : const Color(0xFF16A05A),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 9,
          child: Center(child: _TabLabel(text: item.label, color: selected ? accent : idle, bold: selected)),
        ),
      ],
    );
  }
}

class _TabLabel extends StatelessWidget {
  const _TabLabel({required this.text, required this.color, required this.bold});

  final String text;
  final Color color;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: AnimatedDefaultTextStyle(
          duration: const Duration(milliseconds: 200),
          style: TextStyle(
            color: color,
            fontSize: 11.5,
            height: 1.1,
            fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
            letterSpacing: 0.1,
          ),
          child: Text(text, maxLines: 1, textScaler: TextScaler.noScaling),
        ),
      ),
    );
  }
}

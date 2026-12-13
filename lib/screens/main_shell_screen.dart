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
    _NavItem(label: 'My EV'.tr, icon: Icons.bolt_rounded, outlinedIcon: Icons.bolt_outlined),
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

/// Dark floating tab bar. Tabs show only their icon; the open tab grows into a
/// green pill with its name. Profile gets a red dot for unread notifications.
class _CurvedBottomNav extends ConsumerWidget {
  const _CurvedBottomNav({
    required this.currentIndex,
    required this.onTap,
    required this.items,
  });

  final int currentIndex;
  final ValueChanged<int> onTap;
  final List<_NavItem> items;

  /// Height of the bar.
  static const barHeight = 64.0;

  /// Space the bar takes above the phone's own bottom inset.
  static const occupied = barHeight + 12;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    // Near-black in light mode; a lifted charcoal in dark mode so it still
    // stands out from the page.
    final barColor = isDark ? const Color(0xFF232A31) : const Color(0xFF111316);
    final fadeColor = isDark ? const Color(0xFF0F1216) : Colors.white;
    final unread = ref.watch(notificationProvider.select((s) => s.unreadCount));

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [fadeColor.withValues(alpha: 0), fadeColor.withValues(alpha: 0.85), fadeColor],
          stops: const [0, 0.5, 1],
        ),
      ),
      padding: EdgeInsets.fromLTRB(16, 18, 16, 12 + MediaQuery.paddingOf(context).bottom),
      child: Container(
        height: barHeight,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(
          color: barColor,
          borderRadius: BorderRadius.circular(32),
          border: isDark ? Border.all(color: Colors.white.withValues(alpha: 0.07)) : null,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.5 : 0.22),
              blurRadius: 24,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: List.generate(items.length, (i) {
            final selected = i == currentIndex;
            return _PillTab(
              item: items[i],
              selected: selected,
              showDot: i == items.length - 1 && unread > 0,
              barColor: barColor,
              onTap: () {
                if (!selected) HapticFeedback.selectionClick();
                onTap(i);
              },
            );
          }),
        ),
      ),
    );
  }
}

/// One tab: a round icon button that grows into a green pill with the name
/// when it's the open tab.
class _PillTab extends StatelessWidget {
  const _PillTab({
    required this.item,
    required this.selected,
    required this.showDot,
    required this.barColor,
    required this.onTap,
  });

  final _NavItem item;
  final bool selected;
  final bool showDot;
  final Color barColor;
  final VoidCallback onTap;

  static const _green = Color(0xFF16A05A);

  @override
  Widget build(BuildContext context) {
    final iconColor = selected ? Colors.white : Colors.white.withValues(alpha: 0.6);
    return Semantics(
      button: true,
      selected: selected,
      label: item.label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOutCubic,
          height: 48,
          padding: EdgeInsets.symmetric(horizontal: selected ? 16 : 10),
          decoration: BoxDecoration(
            color: selected ? _green : Colors.transparent,
            borderRadius: BorderRadius.circular(24),
            boxShadow: selected
                ? [BoxShadow(color: _green.withValues(alpha: 0.45), blurRadius: 14, offset: const Offset(0, 4))]
                : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Icon(selected ? item.icon : item.outlinedIcon, size: 23, color: iconColor),
                  if (showDot)
                    Positioned(
                      top: -1,
                      right: -2,
                      child: Container(
                        width: 9,
                        height: 9,
                        decoration: BoxDecoration(
                          color: const Color(0xFFEF4444),
                          shape: BoxShape.circle,
                          border: Border.all(color: selected ? _green : barColor, width: 1.5),
                        ),
                      ),
                    ),
                ],
              ),
              AnimatedSize(
                duration: const Duration(milliseconds: 300),
                curve: Curves.easeOutCubic,
                child: selected
                    ? Padding(
                        padding: const EdgeInsets.only(left: 8),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 72),
                          child: Text(
                            item.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textScaler: TextScaler.noScaling,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.1,
                            ),
                          ),
                        ),
                      )
                    : const SizedBox.shrink(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

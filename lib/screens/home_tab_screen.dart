import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/banner_model.dart';
import '../models/home_data_model.dart';
import '../models/post_model.dart';
import '../models/product_model.dart';
import '../models/service_model.dart';
import '../providers/auth_provider.dart';
import '../providers/home_provider.dart';
import '../providers/my_car_provider.dart';
import '../providers/notification_provider.dart';
import '../utils/force_refresh.dart';
import '../utils/image_url.dart';
import '../utils/catalog_navigation.dart';
import '../utils/safe_url.dart';
import '../core/constants/api_constants.dart';
import '../widgets/auth_required.dart';
import '../widgets/dealer_badge.dart';
import '../widgets/home_showroom_card.dart';
import '../widgets/optimized_network_image.dart';
import '../widgets/skeleton_loader.dart';
import '../widgets/verified_by_evtopia_badge.dart';
import 'dealers_screen.dart';
import 'service_detail_screen.dart';
import '../core/i18n/app_strings.dart';

/// Home tab content: Banner, Quick Actions, Latest Products, Top Liked EVs, Our Service, Blog.
class HomeTabScreen extends ConsumerStatefulWidget {
  const HomeTabScreen({super.key});

  @override
  ConsumerState<HomeTabScreen> createState() => _HomeTabScreenState();
}

class _HomeTabScreenState extends ConsumerState<HomeTabScreen> {
  bool _notificationCountRefreshed = false;

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authProvider).user;
    if (user != null && !_notificationCountRefreshed) {
      _notificationCountRefreshed = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        ref.read(notificationProvider.notifier).refreshUnreadCount(user.id);
      });
    }
    final homeAsync = ref.watch(homeDataProvider);

    return RefreshIndicator(
      color: const Color(0xFF2E7D32),
      onRefresh: () async {
        await ForceRefresh.clearImageCaches();
        ref.invalidate(homeDataProvider);
        if (user != null) ref.invalidate(showroomProvider);
        ref.invalidate(productsProvider);
        ref.invalidate(latestProductsProvider);
        ref.invalidate(topLikedProductsProvider);
        if (user != null) {
          ref.read(notificationProvider.notifier).refreshUnreadCount(
                user.id,
                forceRefresh: true,
              );
        }
        await ref.read(homeDataProvider.future);
        await ref.read(productsProvider.future);
        await ref.read(latestProductsProvider.future);
        await ref.read(topLikedProductsProvider.future);
      },
      child: homeAsync.when(
        data: (data) => _Content(data: data),
        loading: () => const SkeletonHomePage(),
        error: (err, stack) => Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.errorContainer.withValues(alpha: 0.3),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(Icons.cloud_off_rounded, size: 48, color: Theme.of(context).colorScheme.error),
                ),
                const SizedBox(height: 16),
                Text(
                  'Failed to load Home data'.tr,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                Text(
                  'Please check your network connection and try again.'.tr,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
                ),
                const SizedBox(height: 20),
                FilledButton.icon(
                  onPressed: () async {
                    await ForceRefresh.clearImageCaches();
                    ref.invalidate(homeDataProvider);
                  },
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF2E7D32),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: Text('Try Again'.tr),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Content extends ConsumerWidget {
  const _Content({required this.data});

  final HomeDataModel? data;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (data == null) {
      return Center(child: Text('No data available'.tr));
    }
    final d = data!;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final user = ref.watch(authProvider).user;

    return CustomScrollView(
      physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
      slivers: [
        // App Bar & Welcoming Header. While the customer's car is at the EVTOPIA showroom,
        // its live panel slides down from the top of the screen and covers all of it.
        SliverToBoxAdapter(
          child: Stack(
            children: [
          Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: isDark
                    ? [
                        const Color(0xFF1B5E20).withValues(alpha: 0.15),
                        colorScheme.surface,
                      ]
                    : [
                        const Color(0xFF2E7D32).withValues(alpha: 0.08),
                        colorScheme.surface,
                      ],
              ),
            ),
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 12, 18, 16),
                child: Column(
                  children: [
                    Row(
                      children: [
                        SizedBox(
                          height: 38,
                          child: Image.asset(
                            'assets/images/evtopia.png',
                            fit: BoxFit.contain,
                            errorBuilder: (context, error, stackTrace) => Row(
                              children: [
                                const Icon(Icons.bolt_rounded, color: Color(0xFF2E7D32), size: 28),
                                const SizedBox(width: 6),
                                Text(
                                  'Evtopia',
                                  style: theme.textTheme.headlineSmall?.copyWith(
                                    fontWeight: FontWeight.w900,
                                    color: colorScheme.onSurface,
                                    letterSpacing: -0.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const Spacer(),
                        // Brings the showroom panel back after it was closed with X.
                        if (user != null) const ShowroomPanelButton(),
                        Consumer(
                          builder: (context, ref, _) {
                            final unreadCount = ref.watch(notificationProvider).unreadCount;
                            return Container(
                              decoration: BoxDecoration(
                                color: isDark
                                    ? colorScheme.surfaceContainerHighest.withValues(alpha: 0.6)
                                    : Colors.white,
                                shape: BoxShape.circle,
                                boxShadow: [
                                  if (!isDark)
                                    BoxShadow(
                                      color: Colors.black.withValues(alpha: 0.05),
                                      blurRadius: 10,
                                      offset: const Offset(0, 4),
                                    ),
                                ],
                              ),
                              child: Badge(
                                isLabelVisible: unreadCount > 0,
                                label: Text('${unreadCount > 99 ? 99 : unreadCount}'),
                                backgroundColor: const Color(0xFFE53935),
                                child: IconButton(
                                  onPressed: () {
                                    if (!requireAuth(
                                      context,
                                      ref,
                                      intendedRoute: '/notifications',
                                    )) {
                                      return;
                                    }
                                    Navigator.of(context)
                                        .pushNamed('/notifications');
                                  },
                                  icon: Icon(
                                    Icons.notifications_none_rounded,
                                    color: colorScheme.onSurface,
                                    size: 22,
                                  ),
                                  tooltip: 'Notifications'.tr,
                                ),
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    // Greeting
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                user != null ? 'Welcome back, {name} 👋'.trf({'name': user.name.split(' ').first}) : 'Welcome to Evtopia 👋'.tr,
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  color: colorScheme.onSurface,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Explore smart electric mobility'.tr,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
              if (user != null) const HomeShowroomCard(),
            ],
          ),
        ),

        // Quick Actions Row
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              // Five equal columns; long names wrap onto two lines.
              children: <Widget>[
                _QuickActionButton(
                  icon: Icons.garage_outlined,
                  label: 'My EV'.tr,
                  onTap: () {
                    if (!requireAuth(
                      context,
                      ref,
                      intendedRoute: '/my-car',
                    )) {
                      return;
                    }
                    Navigator.of(context).pushNamed('/my-car');
                  },
                ),
                _QuickActionButton(
                  icon: Icons.storefront_outlined,
                  label: 'Showrooms'.tr,
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const DealersScreen()),
                  ),
                ),
                _QuickActionButton(
                  icon: Icons.handyman_outlined,
                  label: 'Services'.tr,
                  onTap: () => Navigator.of(context).pushNamed('/our-service'),
                ),
                _QuickActionButton(
                  icon: Icons.favorite_outline,
                  label: 'Favorites'.tr,
                  onTap: () {
                    if (!requireAuth(
                      context,
                      ref,
                      intendedRoute: '/liked-evs',
                    )) {
                      return;
                    }
                    Navigator.of(context).pushNamed('/liked-evs');
                  },
                ),
                _QuickActionButton(
                  icon: Icons.apps_rounded,
                  label: 'Ecosystem Apps'.tr,
                  onTap: () => Navigator.of(context).pushNamed('/apps'),
                ),
              ].map<Widget>((w) => Expanded(child: w)).toList(),
            ),
          ),
        ),

        // Promotional Banner Carousel
        if (d.banners.isNotEmpty) ...[
          _BannerSection(banners: d.banners),
          const SliverToBoxAdapter(child: SizedBox(height: 24)),
        ],

        // Most viewed EVs
        if (d.popularProducts.isNotEmpty) ...[
          SliverToBoxAdapter(
            child: _SectionHeader(
              title: 'Most Viewed EVs'.tr,
              subtitle: 'Trending based on customer views'.tr,
              icon: Icons.local_fire_department_rounded,
              onActionTap: () {
                productSortTypeNotifier.value = 'popular_products';
                mainTabRequestNotifier.value = 1;
              },
            ),
          ),
          SliverToBoxAdapter(
            child: SizedBox(
              height: _CarCard.height + 26,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                clipBehavior: Clip.none,
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 22),
                itemCount: d.popularProducts.length,
                separatorBuilder: (_, __) => const SizedBox(width: 14),
                itemBuilder: (context, i) => RepaintBoundary(
                  child: _CarCard(
                    product: d.popularProducts[i],
                    rank: i + 1,
                    onTap: () => openCatalogProduct(context, d.popularProducts[i]),
                  ),
                ),
              ),
            ),
          ),
        ],

        // Community favorites (top 5 leaderboard)
        const SliverToBoxAdapter(child: _TopLikedSection()),

        // Our services
        SliverToBoxAdapter(
          child: _SectionHeader(
            title: 'Our Services'.tr,
            subtitle: 'Professional EV maintenance & quick assistance'.tr,
            icon: Icons.handyman_rounded,
            onActionTap: () => Navigator.of(context).pushNamed('/our-service'),
          ),
        ),
        if (d.popularServices.isEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: Text('No services available'.tr)),
            ),
          )
        else
          SliverToBoxAdapter(
            child: SizedBox(
              height: 232,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                clipBehavior: Clip.none,
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 22),
                itemCount: d.popularServices.length,
                separatorBuilder: (_, __) => const SizedBox(width: 14),
                itemBuilder: (context, i) {
                  final s = d.popularServices[i];
                  return RepaintBoundary(
                    child: _ServiceCard(
                      service: s,
                      onTap: () => _openServiceDetail(context, s),
                    ),
                  );
                },
              ),
            ),
          ),

        // Recently added EVs
        SliverToBoxAdapter(
          child: _SectionHeader(
            title: 'Recently Added EVs'.tr,
            subtitle: 'Explore the latest electric listings'.tr,
            icon: Icons.fiber_new_rounded,
            onActionTap: () {
              productSortByNotifier.value = 'newest';
              mainTabRequestNotifier.value = 1;
            },
          ),
        ),
        const SliverToBoxAdapter(child: _ProductsSection()),

        // Knowledge & insights
        SliverToBoxAdapter(
          child: _SectionHeader(
            title: 'Knowledge & Insights'.tr,
            subtitle: 'Guides, EV news & technology stories'.tr,
            icon: Icons.auto_stories_rounded,
            onActionTap: () => mainTabRequestNotifier.value = 2, // Articles tab
          ),
        ),
        if (d.posts.isEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: Text('No blog articles available'.tr)),
            ),
          )
        else
          SliverToBoxAdapter(
            child: _InsightsBlock(
              posts: d.posts.length > 10 ? d.posts.sublist(0, 10) : d.posts,
              onOpen: (post) => Navigator.of(context).pushNamed('/blog-detail', arguments: post.id),
            ),
          ),

        const SliverToBoxAdapter(child: SizedBox(height: 110)),
      ],
    );
  }
}

class _QuickActionButton extends StatelessWidget {
  const _QuickActionButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primaryColor = isDark ? const Color(0xFF81C784) : const Color(0xFF2E7D32);
    final bgColor = isDark
        ? theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.6)
        : const Color(0xFFF4F6F4);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Material(
          color: bgColor,
          shape: const CircleBorder(),
          elevation: isDark ? 0 : 1,
          shadowColor: Colors.black.withValues(alpha: 0.04),
          child: InkWell(
            onTap: onTap,
            customBorder: const CircleBorder(),
            child: Container(
              width: 54,
              height: 54,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.08)
                      : primaryColor.withValues(alpha: 0.15),
                ),
              ),
              child: Icon(icon, color: primaryColor, size: 22),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          label,
          textAlign: TextAlign.center,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.labelSmall?.copyWith(
            fontWeight: FontWeight.w600,
            fontSize: 11,
            height: 1.2,
            color: theme.colorScheme.onSurface,
            letterSpacing: -0.1,
          ),
        ),
      ],
    );
  }
}

class _BannerSection extends StatefulWidget {
  const _BannerSection({required this.banners});

  final List<BannerModel> banners;

  @override
  State<_BannerSection> createState() => _BannerSectionState();
}

class _BannerSectionState extends State<_BannerSection> {
  static const _interval = Duration(seconds: 5);

  late final PageController _controller;
  int _index = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _controller = PageController();
    _startAutoSlide();
  }

  @override
  void didUpdateWidget(covariant _BannerSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.banners.length != widget.banners.length) {
      if (_index >= widget.banners.length) _index = 0;
      _startAutoSlide();
    }
  }

  /// Moves to the next banner every few seconds, looping back to the first.
  void _startAutoSlide() {
    _timer?.cancel();
    if (widget.banners.length < 2) return;
    _timer = Timer.periodic(_interval, (_) {
      if (!mounted || !_controller.hasClients) return;
      final next = (_index + 1) % widget.banners.length;
      _controller.animateToPage(next, duration: const Duration(milliseconds: 550), curve: Curves.easeInOutCubic);
    });
  }

  void _stopAutoSlide() {
    _timer?.cancel();
    _timer = null;
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SliverToBoxAdapter(
      child: SizedBox(
        height: 180,
        child: Stack(
          children: [
            NotificationListener<ScrollNotification>(
              onNotification: (n) {
                if (n is ScrollStartNotification && n.dragDetails != null) _stopAutoSlide();
                if (n is ScrollEndNotification && _timer == null) _startAutoSlide();
                return false;
              },
              child: PageView.builder(
              controller: _controller,
              itemCount: widget.banners.length,
              onPageChanged: (i) => setState(() => _index = i),
              itemBuilder: (context, i) {
                final b = widget.banners[i];
                final url = imageUrl(b.thumbnail);
                final card = Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(24),
                    child: Stack(
                      children: [
                        Positioned.fill(
                          child: url.isEmpty
                              ? Container(
                                  color: theme.colorScheme.surfaceContainerHighest,
                                  child: Center(child: Text(b.title ?? 'Banner'.tr)),
                                )
                              : LayoutBuilder(
                                  builder: (_, c) => OptimizedNetworkImage(
                                    url: url,
                                    cacheWidth: c.maxWidth,
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, __, ___) => Container(
                                      color: theme.colorScheme.surfaceContainerHighest,
                                      child: Center(child: Text(b.title ?? 'Banner'.tr)),
                                    ),
                                  ),
                                ),
                        ),
                        if (_isVideoBanner(b.ctaUrl))
                          Positioned(
                            top: 12,
                            right: 12,
                            child: Container(
                              padding: const EdgeInsets.fromLTRB(8, 5, 11, 5),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.55),
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(Icons.play_arrow_rounded, size: 17, color: Colors.white),
                                  const SizedBox(width: 3),
                                  Text(
                                    'Video'.tr,
                                    style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w700),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        // Dark Gradient Scrim
                        Positioned.fill(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  Colors.black.withValues(alpha: 0.05),
                                  Colors.black.withValues(alpha: 0.75),
                                ],
                              ),
                            ),
                          ),
                        ),
                        if ((b.title ?? '').isNotEmpty)
                          Positioned(
                            left: 18,
                            right: 18,
                            bottom: 20,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  b.title!,
                                  style: theme.textTheme.titleLarge?.copyWith(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w900,
                                    height: 1.1,
                                  ),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                const SizedBox(height: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF2E7D32),
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                  child: Text(
                                    (b.ctaText ?? '').trim().isNotEmpty
                                        ? b.ctaText!.trim().tr
                                        : 'Explore Now'.tr,
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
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
                return GestureDetector(
                  onTap: () => _openBannerLink(context, b.ctaUrl),
                  child: card,
                );
              },
            ),
            ),
            if (widget.banners.length > 1)
              Positioned(
                left: 0,
                right: 0,
                bottom: 12,
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.4),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: List.generate(widget.banners.length, (i) {
                        final active = i == _index;
                        return AnimatedContainer(
                          duration: const Duration(milliseconds: 250),
                          margin: const EdgeInsets.symmetric(horizontal: 3),
                          height: 6,
                          width: active ? 18 : 6,
                          decoration: BoxDecoration(
                            color: active ? const Color(0xFF69F0AE) : Colors.white.withValues(alpha: 0.6),
                            borderRadius: BorderRadius.circular(99),
                          ),
                        );
                      }),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────── Section styling ───────────────────────────
// Clean white cards with soft shadows; green for prices and actions.
// Follows the app's light / dark theme.

const _secRed = Color(0xFFE5484D);

class _SecTone {
  _SecTone(BuildContext context) : isDark = Theme.of(context).brightness == Brightness.dark;

  final bool isDark;

  Color get card => isDark ? const Color(0xFF1A1F24) : Colors.white;
  Color get soft => isDark ? const Color(0xFF232A31) : const Color(0xFFF1F3F5);
  Color get line => isDark ? Colors.white.withValues(alpha: 0.08) : const Color(0xFFEAECEF);
  Color get text => isDark ? const Color(0xFFE8EAED) : const Color(0xFF111316);
  Color get muted => isDark ? Colors.white.withValues(alpha: 0.6) : const Color(0xFF6B7280);
  Color get faint => isDark ? Colors.white.withValues(alpha: 0.35) : const Color(0xFFA0A6AE);
  Color get accent => isDark ? const Color(0xFF4ADE80) : const Color(0xFF16A05A);
  Color get onAccent => isDark ? const Color(0xFF04140A) : Colors.white;

  List<BoxShadow> get shadow => isDark
      ? const []
      : [BoxShadow(color: Colors.black.withValues(alpha: 0.07), blurRadius: 18, offset: const Offset(0, 6))];
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.title,
    this.subtitle,
    this.icon,
    this.onActionTap,
  });

  final String title;
  final String? subtitle;
  final IconData? icon;
  final VoidCallback? onActionTap;

  @override
  Widget build(BuildContext context) {
    final t = _SecTone(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 26, 12, 12),
      child: Row(
        children: [
          if (icon != null) ...[
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: t.accent.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(13),
              ),
              child: Icon(icon, size: 21, color: t.accent),
            ),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: t.text, fontSize: 18, fontWeight: FontWeight.w800, letterSpacing: -0.3),
                ),
                if ((subtitle ?? '').isNotEmpty) ...[
                  const SizedBox(height: 1),
                  Text(
                    subtitle!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: t.muted, fontSize: 12),
                  ),
                ],
              ],
            ),
          ),
          if (onActionTap != null)
            TextButton(
              onPressed: onActionTap,
              style: TextButton.styleFrom(
                foregroundColor: t.accent,
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 8),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('See all'.tr, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                  SizedBox(width: 2),
                  Icon(Icons.chevron_right_rounded, size: 18),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

// ─────────────────────────── Shared bits ───────────────────────────

String _priceOf(ProductModel p) {
  final hasDiscount = p.discountPrice != null && p.discountPrice! > 0;
  return '${'ETB'.tr} ${formatPrice(hasDiscount ? p.discountPrice! : p.price)}';
}

String _compactCount(int n) => n > 999 ? '${(n / 1000).toStringAsFixed(1)}k' : '$n';

Widget _sellerBadge(ProductModel product) {
  if (product.isDealerListing) {
    return DealerBadge(name: product.dealerName, logo: product.dealerLogo, compact: true);
  }
  if (product.verifiedByEvtopia) return const VerifiedByEvtopiaBadge(compact: true);
  return const SizedBox.shrink();
}

class _Photo extends StatelessWidget {
  const _Photo({required this.url, required this.cacheWidth});

  final String url;
  final double cacheWidth;

  @override
  Widget build(BuildContext context) {
    final t = _SecTone(context);
    final fallback = ColoredBox(
      color: t.soft,
      child: Center(child: Icon(Icons.electric_car_rounded, size: 36, color: t.faint)),
    );
    if (url.isEmpty) return fallback;
    return ColoredBox(
      color: t.soft,
      child: OptimizedNetworkImage(
        url: url,
        cacheWidth: cacheWidth,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => fallback,
      ),
    );
  }
}

class _CardShell extends StatelessWidget {
  const _CardShell({required this.child, required this.onTap, this.width, this.height, this.radius = 22});

  final Widget child;
  final VoidCallback? onTap;
  final double? width;
  final double? height;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final t = _SecTone(context);
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: t.card,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: t.line),
        boxShadow: t.shadow,
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(radius),
        clipBehavior: Clip.antiAlias,
        child: InkWell(onTap: onTap, child: child),
      ),
    );
  }
}

// ─────────────────────────── Most viewed ───────────────────────────

class _CarCard extends StatelessWidget {
  const _CarCard({required this.product, required this.onTap, this.rank});

  final ProductModel product;
  final VoidCallback onTap;
  final int? rank;

  static const double height = 236;

  @override
  Widget build(BuildContext context) {
    final t = _SecTone(context);
    final views = product.visitCount ?? 0;
    final likes = product.favoritesCount ?? 0;
    final location = (product.dealerLocation ?? '').trim();
    final hasDiscount = (product.discountPercentage ?? 0) > 0;
    final range = (product.drivingRange ?? '').trim();
    // Detail line: location, else dealer, else range, else year, else views.
    final IconData infoIcon;
    final String infoText;
    if (location.isNotEmpty) {
      infoIcon = Icons.place_outlined;
      infoText = location;
    } else if (product.isDealerListing && (product.dealerName ?? '').isNotEmpty) {
      infoIcon = Icons.storefront_outlined;
      infoText = product.dealerName!;
    } else if (range.isNotEmpty) {
      infoIcon = Icons.bolt_rounded;
      infoText = range;
    } else if (product.year != null) {
      infoIcon = Icons.calendar_today_rounded;
      infoText = '${product.year}';
    } else {
      infoIcon = Icons.visibility_outlined;
      infoText = '{n} views'.trf({'n': _compactCount(views)});
    }

    return _CardShell(
      width: 200,
      height: height,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    _Photo(url: imageUrl(product.thumbnail), cacheWidth: 200),
                    if (views > 0)
                      Positioned(
                        left: 7,
                        top: 7,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.5),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.visibility_rounded, size: 11, color: Colors.white),
                              const SizedBox(width: 4),
                              Text(
                                _compactCount(views),
                                style: const TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w700),
                              ),
                            ],
                          ),
                        ),
                      ),
                    Positioned(
                      right: 7,
                      top: 7,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (hasDiscount) ...[
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                              decoration: BoxDecoration(color: _secRed, borderRadius: BorderRadius.circular(8)),
                              child: Text(
                                '-${product.discountPercentage!.toStringAsFixed(0)}%',
                                style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w800),
                              ),
                            ),
                            const SizedBox(width: 5),
                          ],
                          _sellerBadge(product),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 10, 4, 2),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    product.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: t.text, fontSize: 14, fontWeight: FontWeight.w700, letterSpacing: -0.2),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    _priceOf(product),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: t.accent, fontSize: 14, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Icon(infoIcon, size: 13, color: t.muted),
                      const SizedBox(width: 3),
                      Expanded(
                        child: Text(
                          infoText,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: t.muted, fontSize: 11.5),
                        ),
                      ),
                      if (likes > 0) ...[
                        const Icon(Icons.favorite_rounded, size: 12, color: _secRed),
                        const SizedBox(width: 3),
                        Text(
                          _compactCount(likes),
                          style: TextStyle(color: t.text, fontSize: 11.5, fontWeight: FontWeight.w700),
                        ),
                      ],
                    ],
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

// ─────────────────────────── Community favorites ───────────────────────────

class _TopLikedSection extends ConsumerWidget {
  const _TopLikedSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(topLikedProductsProvider);
    final header = _SectionHeader(
      title: 'Community Favorites'.tr,
      subtitle: 'Most liked EVs by the community'.tr,
      icon: Icons.favorite_rounded,
      onActionTap: () {
        productSortByNotifier.value = 'most_liked';
        mainTabRequestNotifier.value = 1;
      },
    );

    return async.when(
      data: (res) {
        if (res == null || res.products.isEmpty) return const SizedBox.shrink();
        final products = res.products.take(10).toList();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            header,
            SizedBox(
              height: _FavoriteCard.height + 22,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                clipBehavior: Clip.none,
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 18),
                itemCount: products.length,
                separatorBuilder: (_, __) => const SizedBox(width: 12),
                itemBuilder: (context, i) => RepaintBoundary(
                  child: _FavoriteCard(
                    product: products[i],
                    rank: i + 1,
                    onTap: () => openCatalogProduct(context, products[i]),
                  ),
                ),
              ),
            ),
          ],
        );
      },
      loading: () => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          header,
          const SizedBox(
            height: _FavoriteCard.height,
            child: SkeletonHorizontalCards(cardWidth: 172, cardHeight: _FavoriteCard.height, itemCount: 3),
          ),
        ],
      ),
      error: (_, __) => const SizedBox.shrink(),
    );
  }
}

/// Photo-filled card: rank badge, like count, name and price over the photo.
class _FavoriteCard extends StatelessWidget {
  const _FavoriteCard({required this.product, required this.rank, required this.onTap});

  final ProductModel product;
  final int rank;
  final VoidCallback onTap;

  static const double height = 248;

  @override
  Widget build(BuildContext context) {
    final t = _SecTone(context);
    final likes = product.favoritesCount ?? 0;
    final medal = switch (rank) {
      1 => const Color(0xFFF2B33D),
      2 => const Color(0xFFC3CCD4),
      3 => const Color(0xFFD99A66),
      _ => Colors.white,
    };

    return Container(
      width: 172,
      height: height,
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(24), boxShadow: t.shadow),
      child: Material(
        borderRadius: BorderRadius.circular(24),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Stack(
            fit: StackFit.expand,
            children: [
              _Photo(url: imageUrl(product.thumbnail), cacheWidth: 180),
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.black.withValues(alpha: 0.25),
                      Colors.transparent,
                      Colors.black.withValues(alpha: 0.85),
                    ],
                    stops: const [0, 0.35, 1],
                  ),
                ),
              ),
              // Rank badge
              Positioned(
                top: 10,
                left: 10,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.45),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: medal.withValues(alpha: rank <= 3 ? 0.9 : 0.3)),
                  ),
                  child: Text(
                    '#$rank',
                    style: TextStyle(color: medal, fontSize: 12, fontWeight: FontWeight.w900),
                  ),
                ),
              ),
              // Like count
              Positioned(
                top: 10,
                right: 10,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.favorite_rounded, size: 12, color: _secRed),
                      const SizedBox(width: 3),
                      Text(
                        _compactCount(likes),
                        style: const TextStyle(color: Color(0xFF111316), fontSize: 11.5, fontWeight: FontWeight.w800),
                      ),
                    ],
                  ),
                ),
              ),
              Positioned(
                left: 12,
                right: 12,
                bottom: 12,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Align(alignment: Alignment.centerLeft, child: _sellerBadge(product)),
                    const SizedBox(height: 6),
                    Text(
                      product.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14.5,
                        height: 1.2,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.2,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      _priceOf(product),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Color(0xFF6EE7A8), fontSize: 13, fontWeight: FontWeight.w800),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────── Services ───────────────────────────

class _ServiceCard extends StatelessWidget {
  const _ServiceCard({required this.service, this.onTap});

  final ServiceModel service;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = _SecTone(context);
    final category = (service.categories != null && service.categories!.isNotEmpty) ? service.categories!.first : null;

    return _CardShell(
      width: 260,
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                _Photo(url: imageUrl(service.thumbnail), cacheWidth: 260),
                if (category != null)
                  Positioned(
                    top: 10,
                    left: 10,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.5),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        category,
                        style: const TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 10, 12),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        service.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: t.text, fontSize: 14.5, fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        (service.shortDescription ?? '').isNotEmpty ? service.shortDescription! : 'Request service'.tr,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: t.muted, fontSize: 11.5),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(color: t.accent, shape: BoxShape.circle),
                  child: Icon(Icons.arrow_forward_rounded, size: 18, color: t.onAccent),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

void _openServiceDetail(BuildContext context, ServiceModel service) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (ctx) => ServiceDetailScreen(serviceId: service.id),
    ),
  );
}

// ─────────────────────────── Recently added ───────────────────────────

class _ProductsSection extends ConsumerWidget {
  const _ProductsSection();

  static const double _sectionHeight = 146;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(latestProductsProvider);

    return async.when(
      data: (res) {
        if (res == null || res.products.isEmpty) return const _ProductsEmpty();
        final products = res.products.take(10).toList();
        return SizedBox(
          height: _sectionHeight,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 22),
            itemCount: products.length,
            separatorBuilder: (_, __) => const SizedBox(width: 12),
            itemBuilder: (context, i) => RepaintBoundary(
              child: _RecentCard(
                product: products[i],
                onTap: () => openCatalogProduct(context, products[i]),
              ),
            ),
          ),
        );
      },
      loading: () => const SizedBox(
        height: _sectionHeight,
        child: SkeletonHorizontalCards(cardWidth: 250, cardHeight: 120, itemCount: 3),
      ),
      error: (e, st) => _ProductsError(
        onRetry: () async {
          await ForceRefresh.clearImageCaches();
          ref.invalidate(latestProductsProvider);
        },
      ),
    );
  }
}

class _RecentCard extends StatelessWidget {
  const _RecentCard({required this.product, required this.onTap});

  final ProductModel product;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = _SecTone(context);
    final showDiscount = product.discountPrice != null && product.discountPrice! > 0;

    return _CardShell(
      width: 260,
      radius: 20,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: 100,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    _Photo(url: imageUrl(product.thumbnail), cacheWidth: 120),
                    Positioned(
                      left: 6,
                      top: 6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(color: t.accent, borderRadius: BorderRadius.circular(6)),
                        child: Text(
                          'NEW',
                          style: TextStyle(color: t.onAccent, fontSize: 9, fontWeight: FontWeight.w900, letterSpacing: 0.6),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    product.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: t.text, fontSize: 14, height: 1.2, fontWeight: FontWeight.w700),
                  ),
                  if (product.isDealerListing && product.dealerName != null) ...[
                    const SizedBox(height: 3),
                    Text(
                      'Sold by {name}'.trf({'name': product.dealerName}),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: t.muted, fontSize: 11),
                    ),
                  ],
                  const SizedBox(height: 7),
                  Text(
                    _priceOf(product),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: t.accent, fontSize: 13.5, fontWeight: FontWeight.w800),
                  ),
                  if (showDiscount)
                    Text(
                      '${'ETB'.tr} ${formatPrice(product.price)}',
                      maxLines: 1,
                      style: TextStyle(color: t.faint, fontSize: 10.5, decoration: TextDecoration.lineThrough),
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

class _ProductsEmpty extends StatelessWidget {
  const _ProductsEmpty();

  @override
  Widget build(BuildContext context) {
    final t = _SecTone(context);
    return SizedBox(
      height: 120,
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.electric_car_rounded, size: 36, color: t.faint),
            const SizedBox(height: 8),
            Text('No EVs listed right now'.tr, style: TextStyle(color: t.muted)),
          ],
        ),
      ),
    );
  }
}

class _ProductsError extends StatelessWidget {
  const _ProductsError({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final t = _SecTone(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
      child: Center(
        child: Column(
          children: [
            Icon(Icons.cloud_off_rounded, size: 36, color: _secRed.withValues(alpha: 0.8)),
            const SizedBox(height: 8),
            Text("Couldn't load EVs", style: TextStyle(color: t.muted)),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: Text('Retry'.tr),
              style: FilledButton.styleFrom(
                backgroundColor: t.accent,
                foregroundColor: t.onAccent,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────── Knowledge & insights ───────────────────────────

/// Magazine-style carousel: category chips filter the cards (on this page only).
class _InsightsBlock extends StatefulWidget {
  const _InsightsBlock({required this.posts, required this.onOpen});

  final List<PostModel> posts;
  final ValueChanged<PostModel> onOpen;

  @override
  State<_InsightsBlock> createState() => _InsightsBlockState();
}

class _InsightsBlockState extends State<_InsightsBlock> {
  String? _category; // null = All

  List<String> get _categories {
    final seen = <String>{};
    final out = <String>[];
    for (final p in widget.posts) {
      for (final c in p.categories) {
        final name = c.trim();
        if (name.isNotEmpty && seen.add(name.toLowerCase())) out.add(name);
      }
    }
    return out.take(6).toList();
  }

  @override
  Widget build(BuildContext context) {
    final t = _SecTone(context);
    final cats = _categories;
    final visible = _category == null
        ? widget.posts
        : widget.posts
            .where((p) => p.categories.any((c) => c.trim().toLowerCase() == _category!.toLowerCase()))
            .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (cats.length > 1)
          SizedBox(
            height: 38,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                _InsightChip(label: 'All'.tr, selected: _category == null, onTap: () => setState(() => _category = null)),
                for (final c in cats)
                  _InsightChip(
                    label: c,
                    selected: _category == c,
                    onTap: () => setState(() => _category = c),
                  ),
              ],
            ),
          ),
        SizedBox(
          height: _ArticleCard.height + 30,
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 250),
            child: ListView.separated(
              key: ValueKey(_category ?? 'all'),
              scrollDirection: Axis.horizontal,
              clipBehavior: Clip.none,
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 18),
              itemCount: visible.length,
              separatorBuilder: (_, __) => const SizedBox(width: 14),
              itemBuilder: (context, i) => RepaintBoundary(
                child: _ArticleCard(post: visible[i], onTap: () => widget.onOpen(visible[i])),
              ),
            ),
          ),
        ),
        if (visible.isEmpty)
          Padding(
            padding: const EdgeInsets.all(16),
            child: Center(child: Text('No articles in this category yet'.tr, style: TextStyle(color: t.muted))),
          ),
      ],
    );
  }
}

class _InsightChip extends StatelessWidget {
  const _InsightChip({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = _SecTone(context);
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Material(
        color: selected ? t.accent : t.card,
        shape: StadiumBorder(side: BorderSide(color: selected ? t.accent : t.line)),
        child: InkWell(
          onTap: onTap,
          customBorder: const StadiumBorder(),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Center(
              child: Text(
                label,
                style: TextStyle(
                  color: selected ? t.onAccent : t.text,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ArticleCard extends StatelessWidget {
  const _ArticleCard({required this.post, required this.onTap});

  final PostModel post;
  final VoidCallback onTap;

  static const double height = 300;

  /// Rough reading time from the article text (about 200 words per minute).
  int? get _readMinutes {
    final raw = (post.description ?? post.shortDescription ?? '').replaceAll(RegExp(r'<[^>]*>'), ' ');
    final words = raw.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length;
    if (words < 40) return null;
    return (words / 200).ceil();
  }

  @override
  Widget build(BuildContext context) {
    final t = _SecTone(context);
    final category = post.categories.isNotEmpty ? post.categories.first : null;
    final summary = (post.shortDescription ?? '').trim();
    final minutes = _readMinutes;
    final meta = [
      if ((post.createdAt ?? '').isNotEmpty) post.createdAt!,
      if (minutes != null) '{n} min read'.trf({'n': minutes}),
    ].join('  ·  ');

    return _CardShell(
      width: 272,
      height: height,
      radius: 24,
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 148,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(18),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    _Photo(url: imageUrl(post.banner), cacheWidth: 280),
                    if (category != null)
                      Positioned(
                        left: 8,
                        top: 8,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.92),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            category,
                            style: const TextStyle(
                              color: Color(0xFF111316),
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    post.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: t.text, fontSize: 15, height: 1.25, fontWeight: FontWeight.w800, letterSpacing: -0.2),
                  ),
                  if (summary.isNotEmpty) ...[
                    const SizedBox(height: 5),
                    Text(
                      summary,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: t.muted, fontSize: 12, height: 1.35),
                    ),
                  ],
                  const Spacer(),
                  Row(
                    children: [
                      Icon(Icons.schedule_rounded, size: 13, color: t.faint),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          meta.isEmpty ? 'Evtopia insights'.tr : meta,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: t.faint, fontSize: 11.5, fontWeight: FontWeight.w500),
                        ),
                      ),
                      Container(
                        width: 30,
                        height: 30,
                        decoration: BoxDecoration(color: t.accent.withValues(alpha: 0.14), shape: BoxShape.circle),
                        child: Icon(Icons.arrow_forward_rounded, size: 16, color: t.accent),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Opens a banner's button link (set in Admin → Banners → CTA URL). Website
/// paths with an app screen open that screen; anything else opens in the app.
void _openBannerLink(BuildContext context, String? link) {
  final raw = (link ?? '').trim();
  if (raw.isEmpty) return;
  final uri = Uri.tryParse(raw);
  final isEvtopia = uri != null && (!uri.hasScheme || uri.host.endsWith('evtopia.co'));
  if (isEvtopia) {
    final path = uri.path.toLowerCase().replaceAll(RegExp(r'/+$'), '');
    switch (path) {
      case '':
      case '/home':
        return;
      case '/services':
      case '/our-service':
      case '/our-services':
        Navigator.of(context).pushNamed('/our-service');
        return;
      case '/all_products':
      case '/all-products':
      case '/products':
      case '/shop':
        mainTabRequestNotifier.value = 1;
        return;
      case '/blogs':
      case '/blog':
        mainTabRequestNotifier.value = 2; // Articles tab
        return;
      case '/dealers':
      case '/showrooms':
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => const DealersScreen()));
        return;
      case '/apps':
        Navigator.of(context).pushNamed('/apps');
        return;
    }
  }
  // TikTok, YouTube, Instagram and Facebook always leave the app: they open in
  // their own app when installed, otherwise in the phone's browser.
  if (uri != null && _isSocialVideoLink(uri)) {
    _openOutside(context, uri);
    return;
  }
  final full = uri != null && !uri.hasScheme ? '${ApiConstants.baseUrl}${raw.startsWith('/') ? '' : '/'}$raw' : raw;
  openLinkInApp(context, full);
}

Future<void> _openOutside(BuildContext context, Uri uri) async {
  var opened = false;
  try {
    opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {}
  if (!opened && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Could not open link'.tr), behavior: SnackBarBehavior.floating),
    );
  }
}

const _socialVideoHosts = ['tiktok.com', 'youtube.com', 'youtu.be', 'instagram.com', 'facebook.com', 'fb.watch'];

bool _isSocialVideoLink(Uri uri) {
  final host = uri.host.toLowerCase();
  return _socialVideoHosts.any((h) => host == h || host.endsWith('.$h'));
}

/// True when a banner's link points to a video (shows a play badge on it).
bool _isVideoBanner(String? link) {
  final uri = Uri.tryParse((link ?? '').trim());
  return uri != null && uri.hasScheme && _isSocialVideoLink(uri);
}

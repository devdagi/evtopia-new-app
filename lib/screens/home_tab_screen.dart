import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/banner_model.dart';
import '../models/home_data_model.dart';
import '../models/post_model.dart';
import '../models/product_model.dart';
import '../models/service_model.dart';
import '../providers/auth_provider.dart';
import '../providers/home_provider.dart';
import '../providers/notification_provider.dart';
import '../utils/force_refresh.dart';
import '../utils/image_url.dart';
import '../utils/catalog_navigation.dart';
import '../widgets/auth_required.dart';
import '../widgets/dealer_badge.dart';
import '../widgets/optimized_network_image.dart';
import '../widgets/skeleton_loader.dart';
import '../widgets/verified_by_evtopia_badge.dart';
import 'dealers_screen.dart';
import 'service_detail_screen.dart';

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
                  'Failed to load Home data',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                Text(
                  'Please check your network connection and try again.',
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
                  label: const Text('Try Again'),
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
      return const Center(child: Text('No data available'));
    }
    final d = data!;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final user = ref.watch(authProvider).user;

    return CustomScrollView(
      physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
      slivers: [
        // App Bar & Welcoming Header
        SliverToBoxAdapter(
          child: Container(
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
                                  tooltip: 'Notifications',
                                ),
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    // Greeting & Search bar
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                user != null ? 'Welcome back, ${user.name.split(' ').first} 👋' : 'Welcome to Evtopia 👋',
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  color: colorScheme.onSurface,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Explore smart electric mobility',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    // Search Bar Field
                    const _HomeSearchField(),
                  ],
                ),
              ),
            ),
          ),
        ),

        // Quick Actions Row
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _QuickActionButton(
                  icon: Icons.directions_car_outlined,
                  label: 'Browse EVs',
                  onTap: () => mainTabRequestNotifier.value = 1,
                ),
                _QuickActionButton(
                  icon: Icons.storefront_outlined,
                  label: 'Showrooms',
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const DealersScreen()),
                  ),
                ),
                _QuickActionButton(
                  icon: Icons.handyman_outlined,
                  label: 'Services',
                  onTap: () => Navigator.of(context).pushNamed('/our-service'),
                ),
                _QuickActionButton(
                  icon: Icons.favorite_outline,
                  label: 'Favorites',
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
                  icon: Icons.auto_stories_outlined,
                  label: 'Insights',
                  onTap: () => mainTabRequestNotifier.value = 2,
                ),
              ],
            ),
          ),
        ),

        // Promotional Banner Carousel
        if (d.banners.isNotEmpty) ...[
          _BannerSection(banners: d.banners),
          const SliverToBoxAdapter(child: SizedBox(height: 24)),
        ],

        // Popular Products Section
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: _PopularProductsSection(products: d.popularProducts),
          ),
        ),

        const SliverToBoxAdapter(child: SizedBox(height: 28)),

        // Top Liked EVs section
        const SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: _TopLikedSection(),
          ),
        ),

        const SliverToBoxAdapter(child: SizedBox(height: 28)),

        // Our Service Header
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: _SectionHeader(
              title: 'Our Services',
              subtitle: 'Professional EV maintenance & quick assistance',
              onActionTap: () => Navigator.of(context).pushNamed('/our-service'),
              actionLabel: 'View All',
            ),
          ),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 14)),

        // Services Horizontal Slider
        if (d.popularServices.isEmpty)
          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: Text('No services available')),
            ),
          )
        else
          SliverToBoxAdapter(
            child: SizedBox(
              height: 210,
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                itemCount: d.popularServices.length,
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

        const SliverToBoxAdapter(child: SizedBox(height: 28)),

        // Recently Posted Section
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: _SectionHeader(
              title: 'Recently Added EVs',
              subtitle: 'Explore the latest electric listings',
              onActionTap: () {
                productSortByNotifier.value = 'newest';
                mainTabRequestNotifier.value = 1;
              },
              actionLabel: 'View All',
            ),
          ),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 14)),
        const SliverToBoxAdapter(child: _ProductsSection()),

        const SliverToBoxAdapter(child: SizedBox(height: 28)),

        // Knowledge & Insight Section Header
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: _SectionHeader(
              title: 'Knowledge & Insights',
              subtitle: 'Guides, EV news & technology stories',
              onActionTap: () => mainTabRequestNotifier.value = 2,
              actionLabel: 'View All',
            ),
          ),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 14)),

        if (d.posts.isEmpty)
          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: Text('No blog articles available')),
            ),
          )
        else
          SliverToBoxAdapter(
            child: SizedBox(
              height: 230,
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                itemCount: d.posts.length > 5 ? 5 : d.posts.length,
                itemBuilder: (context, i) {
                  final post = d.posts[i];
                  return RepaintBoundary(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: SizedBox(
                        width: 260,
                        child: InkWell(
                          onTap: () => Navigator.of(context).pushNamed('/blog-detail', arguments: post.id),
                          borderRadius: BorderRadius.circular(20),
                          child: _PostCard(post: post),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),

        const SliverToBoxAdapter(child: SizedBox(height: 80)),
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
          style: theme.textTheme.labelSmall?.copyWith(
            fontWeight: FontWeight.w600,
            fontSize: 11,
            color: theme.colorScheme.onSurface,
            letterSpacing: -0.1,
          ),
        ),
      ],
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.title,
    this.subtitle,
    this.onActionTap,
    this.actionLabel = 'See All',
    this.trailing,
  });

  final String title;
  final String? subtitle;
  final VoidCallback? onActionTap;
  final String actionLabel;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Container(
          width: 4,
          height: 22,
          decoration: BoxDecoration(
            color: const Color(0xFF2E7D32),
            borderRadius: BorderRadius.circular(4),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w900,
                  fontSize: 18,
                  letterSpacing: -0.2,
                ),
              ),
              if (subtitle != null && subtitle!.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  subtitle!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontSize: 12,
                  ),
                ),
              ],
            ],
          ),
        ),
        if (trailing != null)
          trailing!
        else if (onActionTap != null)
          InkWell(
            onTap: onActionTap,
            borderRadius: BorderRadius.circular(20),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: const Color(0xFF2E7D32).withValues(alpha: isDark ? 0.2 : 0.08),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    actionLabel,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: const Color(0xFF2E7D32),
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(width: 4),
                  const Icon(
                    Icons.arrow_forward_ios_rounded,
                    size: 10,
                    color: Color(0xFF2E7D32),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// Popular Products horizontal section
class _PopularProductsSection extends StatelessWidget {
  const _PopularProductsSection({required this.products});

  final List<ProductModel> products;
  static const double _sectionHeight = 212;

  @override
  Widget build(BuildContext context) {
    if (products.isEmpty) {
      return const SizedBox.shrink();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SectionHeader(
          title: 'Most Viewed EVs',
          subtitle: 'Trending based on customer views',
          onActionTap: () {
            productSortTypeNotifier.value = 'popular_products';
            mainTabRequestNotifier.value = 1;
          },
        ),
        const SizedBox(height: 14),
        SizedBox(
          height: _sectionHeight,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: products.length,
            separatorBuilder: (_, __) => const SizedBox(width: 14),
            itemBuilder: (context, i) => RepaintBoundary(
              child: _ProductCard(
                product: products[i],
                onTap: () => openCatalogProduct(context, products[i]),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _GlassChip extends StatelessWidget {
  const _GlassChip({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        child: Text(
          text,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: Colors.white,
                fontWeight: FontWeight.w700,
                fontSize: 10,
              ),
        ),
      ),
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
  late final PageController _controller;
  int _index = 0;

  @override
  void initState() {
    super.initState();
    _controller = PageController();
  }

  @override
  void dispose() {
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
            PageView.builder(
              controller: _controller,
              itemCount: widget.banners.length,
              onPageChanged: (i) => setState(() => _index = i),
              itemBuilder: (context, i) {
                final b = widget.banners[i];
                final url = imageUrl(b.thumbnail);
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(24),
                    child: Stack(
                      children: [
                        Positioned.fill(
                          child: url.isEmpty
                              ? Container(
                                  color: theme.colorScheme.surfaceContainerHighest,
                                  child: Center(child: Text(b.title ?? 'Banner')),
                                )
                              : LayoutBuilder(
                                  builder: (_, c) => OptimizedNetworkImage(
                                    url: url,
                                    cacheWidth: c.maxWidth,
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, __, ___) => Container(
                                      color: theme.colorScheme.surfaceContainerHighest,
                                      child: Center(child: Text(b.title ?? 'Banner')),
                                    ),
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
                                  child: const Text(
                                    'Explore Now',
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
              },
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

class _ServiceCard extends StatelessWidget {
  const _ServiceCard({required this.service, this.onTap});

  final ServiceModel service;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final url = imageUrl(service.thumbnail);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: SizedBox(
        width: 220,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.08),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: Material(
            color: theme.colorScheme.surface,
            child: InkWell(
              onTap: onTap,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: url.isEmpty
                        ? const ColoredBox(color: Colors.grey, child: SizedBox.expand())
                        : OptimizedNetworkImage(
                            url: url,
                            cacheWidth: 220,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => const ColoredBox(color: Colors.grey, child: SizedBox.expand()),
                          ),
                  ),
                  Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.black.withValues(alpha: 0.15),
                            Colors.black.withValues(alpha: 0.85),
                          ],
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    left: 14,
                    right: 14,
                    bottom: 14,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (service.categories != null && service.categories!.isNotEmpty) ...[
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: service.categories!
                                .take(2)
                                .map((c) => _GlassChip(text: c))
                                .toList(),
                          ),
                          const SizedBox(height: 8),
                        ],
                        Text(
                          service.name,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w900,
                            color: Colors.white,
                            height: 1.2,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (service.shortDescription != null && service.shortDescription!.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            service.shortDescription!,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: Colors.white.withValues(alpha: 0.85),
                              fontSize: 11,
                              height: 1.3,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Text(
                              'Request Service',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: const Color(0xFF69F0AE),
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(width: 4),
                            const Icon(
                              Icons.arrow_forward_rounded,
                              color: Color(0xFF69F0AE),
                              size: 14,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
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

class _ProductsSection extends ConsumerWidget {
  const _ProductsSection();

  static const double _sectionHeight = 212;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final async = ref.watch(latestProductsProvider);

    return async.when(
      data: (res) {
        if (res == null || res.products.isEmpty) {
          return _ProductsEmpty(theme: theme);
        }
        final products = res.products.take(10).toList();
        return SizedBox(
          height: _sectionHeight,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: products.length,
            separatorBuilder: (_, __) => const SizedBox(width: 14),
            itemBuilder: (context, i) => RepaintBoundary(
              child: _ProductCard(
                product: products[i],
                onTap: () => openCatalogProduct(context, products[i]),
              ),
            ),
          ),
        );
      },
      loading: () => const SizedBox(
        height: _sectionHeight,
        child: SkeletonHorizontalCards(cardWidth: 180, cardHeight: 220, itemCount: 4),
      ),
      error: (e, st) => _ProductsError(
        theme: theme,
        onRetry: () async {
          await ForceRefresh.clearImageCaches();
          ref.invalidate(latestProductsProvider);
        },
      ),
    );
  }
}

class _ProductsEmpty extends StatelessWidget {
  const _ProductsEmpty({required this.theme});

  final ThemeData theme;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 160,
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.electric_car_rounded,
              size: 40,
              color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.5),
            ),
            const SizedBox(height: 10),
            Text(
              "No EVs listed right now",
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProductsError extends StatelessWidget {
  const _ProductsError({required this.theme, required this.onRetry});

  final ThemeData theme;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.cloud_off_rounded,
              size: 40,
              color: theme.colorScheme.error.withValues(alpha: 0.8),
            ),
            const SizedBox(height: 8),
            Text(
              "Couldn't load EVs",
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('Retry'),
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF2E7D32),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProductCard extends StatelessWidget {
  const _ProductCard({required this.product, required this.onTap});

  final ProductModel product;
  final VoidCallback onTap;

  static const double _cardWidth = 185;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final url = imageUrl(product.thumbnail);
    final showDiscount = product.discountPrice != null && product.discountPrice! > 0;
    const primaryGreen = Color(0xFF2E7D32);

    return SizedBox(
      width: _cardWidth,
      child: Container(
        decoration: BoxDecoration(
          color: isDark
              ? theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.5)
              : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isDark
                ? Colors.white.withValues(alpha: 0.08)
                : theme.dividerColor.withValues(alpha: 0.3),
          ),
          boxShadow: [
            if (!isDark)
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.04),
                blurRadius: 14,
                offset: const Offset(0, 6),
              ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(20),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                ClipRRect(
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
                  child: AspectRatio(
                    aspectRatio: 1.4,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        if (url.isEmpty)
                          ColoredBox(
                            color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
                            child: Icon(
                              Icons.electric_car_rounded,
                              size: 44,
                              color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.4),
                            ),
                          )
                        else
                          OptimizedNetworkImage(
                            url: url,
                            cacheWidth: 185,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => ColoredBox(
                              color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
                              child: Icon(
                                Icons.broken_image_outlined,
                                size: 36,
                                color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.5),
                              ),
                            ),
                          ),
                        if (product.visitCount != null && product.visitCount! > 0)
                          Positioned(
                            top: 8,
                            left: 8,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.55),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(Icons.visibility_rounded, size: 11, color: Colors.white),
                                  const SizedBox(width: 4),
                                  Text(
                                    '${product.visitCount}',
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 10,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        Positioned(
                          top: 8,
                          right: 8,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              if (showDiscount) ...[
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: primaryGreen,
                                    borderRadius: BorderRadius.circular(10),
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.black.withValues(alpha: 0.15),
                                        blurRadius: 6,
                                        offset: const Offset(0, 2),
                                      ),
                                    ],
                                  ),
                                  child: Text(
                                    product.discountPercentage != null
                                        ? '-${product.discountPercentage!.toStringAsFixed(0)}%'
                                        : 'SALE',
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w800,
                                      fontSize: 10,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                              ],
                              if (product.isDealerListing)
                                DealerBadge(
                                  name: product.dealerName,
                                  logo: product.dealerLogo,
                                  compact: true,
                                )
                              else if (product.verifiedByEvtopia)
                                const VerifiedByEvtopiaBadge(compact: true),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        product.name,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                          height: 1.25,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (product.isDealerListing && product.dealerName != null) ...[
                        const SizedBox(height: 4),
                        Text(
                          'Sold by ${product.dealerName}',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            fontWeight: FontWeight.w600,
                            fontSize: 10,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                      const SizedBox(height: 6),
                      Text(
                        showDiscount
                            ? 'ETB ${product.discountPrice!.toStringAsFixed(0).replaceAllMapped(RegExp(r"(\d{1,3})(?=(\d{3})+(?!\d))"), (m) => "${m[1]},")}'
                            : 'ETB ${product.price.toStringAsFixed(0).replaceAllMapped(RegExp(r"(\d{1,3})(?=(\d{3})+(?!\d))"), (m) => "${m[1]},")}',
                        style: theme.textTheme.titleSmall?.copyWith(
                          color: primaryGreen,
                          fontWeight: FontWeight.w900,
                          fontSize: 12,
                        ),
                      ),
                      if (showDiscount) ...[
                        const SizedBox(height: 2),
                        Text(
                          'ETB ${product.price.toStringAsFixed(0).replaceAllMapped(RegExp(r"(\d{1,3})(?=(\d{3})+(?!\d))"), (m) => "${m[1]},")}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            decoration: TextDecoration.lineThrough,
                            fontSize: 10,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PostCard extends StatelessWidget {
  const _PostCard({required this.post});

  final PostModel post;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final url = imageUrl(post.banner);
    final category = post.categories.isNotEmpty ? post.categories.first : null;

    return Container(
      decoration: BoxDecoration(
        color: isDark
            ? theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.5)
            : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.08)
              : theme.dividerColor.withValues(alpha: 0.3),
        ),
        boxShadow: [
          if (!isDark)
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            height: 115,
            child: Stack(
              children: [
                Positioned.fill(
                  child: url.isEmpty
                      ? const ColoredBox(color: Colors.grey, child: SizedBox.expand())
                      : OptimizedNetworkImage(
                          url: url,
                          cacheWidth: 260,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => const ColoredBox(color: Colors.grey, child: SizedBox.expand()),
                        ),
                ),
                if (category != null && category.isNotEmpty)
                  Positioned(
                    top: 10,
                    left: 10,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.65),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        category,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 10,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (post.createdAt != null) ...[
                  Row(
                    children: [
                      Icon(Icons.schedule_rounded, size: 12, color: theme.colorScheme.onSurfaceVariant),
                      const SizedBox(width: 4),
                      Text(
                        post.createdAt!,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                          fontSize: 10,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                ],
                Text(
                  post.title,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                    height: 1.25,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                if (post.shortDescription != null && post.shortDescription!.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    post.shortDescription!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      fontSize: 11,
                      height: 1.3,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Top Liked EVs section
class _TopLikedSection extends ConsumerWidget {
  const _TopLikedSection();

  static const double _sectionHeight = 235;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(topLikedProductsProvider);
    return async.when(
      data: (res) {
        if (res == null || res.products.isEmpty) return const SizedBox.shrink();
        final products = res.products.take(10).toList();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _SectionHeader(
              title: 'Community Favorites',
              subtitle: 'Most liked EVs by the community',
              onActionTap: () {
                productSortByNotifier.value = 'most_liked';
                mainTabRequestNotifier.value = 1;
              },
              trailing: const Icon(Icons.favorite_rounded, color: Color(0xFFE53935), size: 20),
            ),
            const SizedBox(height: 14),
            SizedBox(
              height: _sectionHeight,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: products.length,
                separatorBuilder: (_, __) => const SizedBox(width: 14),
                itemBuilder: (context, i) {
                  final product = products[i];
                  return RepaintBoundary(
                    child: _TopLikedCard(
                      product: product,
                      rank: i + 1,
                      onTap: () => openCatalogProduct(context, product),
                    ),
                  );
                },
              ),
            ),
          ],
        );
      },
      loading: () => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: const [
          _SectionHeader(title: 'Community Favorites', subtitle: 'Most liked EVs by the community'),
          SizedBox(height: 14),
          SizedBox(
            height: _sectionHeight,
            child: SkeletonHorizontalCards(cardWidth: 180, cardHeight: 220, itemCount: 4),
          ),
        ],
      ),
      error: (_, __) => const SizedBox.shrink(),
    );
  }
}

class _TopLikedCard extends StatelessWidget {
  const _TopLikedCard({required this.product, required this.rank, required this.onTap});

  final ProductModel product;
  final int rank;
  final VoidCallback onTap;

  static const double _cardWidth = 185;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final url = imageUrl(product.thumbnail);
    final likes = product.favoritesCount ?? 0;

    return SizedBox(
      width: _cardWidth,
      child: Container(
        decoration: BoxDecoration(
          color: isDark
              ? colorScheme.surfaceContainerHighest.withValues(alpha: 0.5)
              : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isDark
                ? Colors.white.withValues(alpha: 0.08)
                : theme.dividerColor.withValues(alpha: 0.3),
          ),
          boxShadow: [
            if (!isDark)
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.04),
                blurRadius: 14,
                offset: const Offset(0, 6),
              ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(20),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                ClipRRect(
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
                  child: AspectRatio(
                    aspectRatio: 1.35,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        url.isEmpty
                            ? ColoredBox(
                                color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
                                child: Icon(Icons.electric_car_rounded, size: 40,
                                    color: colorScheme.onSurfaceVariant.withValues(alpha: 0.3)),
                              )
                            : OptimizedNetworkImage(
                                url: url, cacheWidth: 185, fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) => ColoredBox(
                                  color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
                                  child: Icon(Icons.broken_image_outlined, size: 36,
                                      color: colorScheme.onSurfaceVariant.withValues(alpha: 0.4)),
                                ),
                              ),
                        Positioned(
                          top: 8, left: 8,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: const Color(0xFF2E7D32),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              '#$rank Top',
                              style: const TextStyle(
                                color: Colors.white, fontSize: 10, fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          top: 8, right: 8,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.94),
                              borderRadius: BorderRadius.circular(20),
                              boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.1), blurRadius: 4)],
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.favorite_rounded, color: Color(0xFFE53935), size: 12),
                                const SizedBox(width: 3),
                                Text(
                                  likes > 999 ? '${(likes / 1000).toStringAsFixed(1)}k' : '$likes',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: Colors.black87,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 10,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        if (product.isDealerListing)
                          Positioned(
                            bottom: 8,
                            left: 8,
                            child: DealerBadge(
                              name: product.dealerName,
                              logo: product.dealerLogo,
                              compact: true,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        product.name,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.bold, fontSize: 13, height: 1.25,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '${formatPrice(product.price)} ETB',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: const Color(0xFF2E7D32),
                          fontWeight: FontWeight.w900,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _HomeSearchField extends StatefulWidget {
  const _HomeSearchField();

  @override
  State<_HomeSearchField> createState() => _HomeSearchFieldState();
}

class _HomeSearchFieldState extends State<_HomeSearchField> {
  final _controller = TextEditingController();

  @override
  void initState() {
    super.initState();
    _controller.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submitSearch(String query) {
    FocusScope.of(context).unfocus();
    final text = query.trim();
    if (text.isNotEmpty) {
      productSearchQueryNotifier.value = text;
    }
    mainTabRequestNotifier.value = 1;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return Container(
      decoration: BoxDecoration(
        color: isDark
            ? colorScheme.surfaceContainerHighest.withValues(alpha: 0.6)
            : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.1)
              : theme.dividerColor.withValues(alpha: 0.3),
        ),
        boxShadow: [
          if (!isDark)
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
        ],
      ),
      child: TextField(
        controller: _controller,
        textInputAction: TextInputAction.search,
        onSubmitted: _submitSearch,
        style: theme.textTheme.bodyMedium?.copyWith(
          color: colorScheme.onSurface,
          fontWeight: FontWeight.w600,
        ),
        decoration: InputDecoration(
          hintText: 'Search EVs...',
          hintStyle: theme.textTheme.bodyMedium?.copyWith(
            color: colorScheme.onSurfaceVariant.withValues(alpha: 0.7),
          ),
          prefixIcon: IconButton(
            icon: const Icon(Icons.search_rounded, color: Color(0xFF2E7D32), size: 22),
            onPressed: () => _submitSearch(_controller.text),
          ),
          suffixIcon: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_controller.text.isNotEmpty)
                IconButton(
                  icon: Icon(Icons.close_rounded, size: 18, color: colorScheme.onSurfaceVariant),
                  onPressed: () {
                    _controller.clear();
                  },
                ),
              IconButton(
                icon: Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: const Color(0xFF2E7D32).withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(Icons.arrow_forward_rounded, color: Color(0xFF2E7D32), size: 16),
                ),
                onPressed: () => _submitSearch(_controller.text),
                tooltip: 'Search',
              ),
            ],
          ),
          border: InputBorder.none,
          focusedBorder: InputBorder.none,
          enabledBorder: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        ),
      ),
    );
  }
}

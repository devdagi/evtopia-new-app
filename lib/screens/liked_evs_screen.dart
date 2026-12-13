import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gap/gap.dart';

import '../models/product_model.dart';
import '../providers/auth_provider.dart';
import '../providers/home_provider.dart';
import '../utils/force_refresh.dart';
import '../utils/image_url.dart';
import '../utils/catalog_navigation.dart';
import '../widgets/dealer_badge.dart';
import '../widgets/optimized_network_image.dart';
import '../widgets/verified_by_evtopia_badge.dart';
import '../core/i18n/app_strings.dart';

/// Screen showing the user's liked (favorited) EVs. Uses [favoriteProductsProvider].
class LikedEvsScreen extends ConsumerWidget {
  const LikedEvsScreen({super.key});

  static const _primaryGreen = Color(0xFF2E7D32);

  Future<void> _reload(WidgetRef ref) async {
    await ForceRefresh.clearImageCaches();
    ref.invalidate(favoriteProductsProvider);
    await ref.read(favoriteProductsProvider.future);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(favoriteProductsProvider);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text(
          'My Favorites'.tr,
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        centerTitle: true,
        elevation: 0,
        backgroundColor: isDark ? theme.colorScheme.surface : Colors.white,
      ),
      body: RefreshIndicator(
        color: _primaryGreen,
        onRefresh: () => _reload(ref),
        child: async.when(
          loading: () => const _FavoritesLoadingSkeleton(),
          error: (_, __) => _RefreshScrollable(
            child: _EmptyState(
              icon: Icons.cloud_off_rounded,
              title: 'Could not load favorites'.tr,
              subtitle: 'Check your connection and swipe down to retry'.tr,
            ),
          ),
          data: (products) {
            if (products.isEmpty) {
              return _RefreshScrollable(
                child: _EmptyState(
                  icon: Icons.favorite_border_rounded,
                  title: 'No favorites yet'.tr,
                  subtitle: 'Tap the heart on any EV to save it here for quick access.'.tr,
                ),
              );
            }

            return CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(
                parent: BouncingScrollPhysics(),
              ),
              slivers: [
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(22, 16, 22, 10),
                    child: Row(
                      children: [
                        Container(
                          width: 3,
                          height: 12,
                          decoration: BoxDecoration(
                            color: _primaryGreen,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                        const Gap(6),
                        Text(
                          'SAVED VEHICLES'.tr,
                          style: theme.textTheme.labelSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.9,
                            color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.75),
                          ),
                        ),
                        const Spacer(),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(
                            color: _primaryGreen.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            '${products.length}',
                            style: const TextStyle(
                              color: _primaryGreen,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 6, 20, 32),
                  sliver: SliverList(
                    delegate: SliverChildBuilderDelegate(
                      (context, index) {
                        final product = products[index];
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 14),
                          child: _FavoriteEvCard(
                            product: product,
                            onTap: () => openCatalogProduct(context, product),
                            onRemove: () => _removeFavorite(context, ref, product),
                          ),
                        );
                      },
                      childCount: products.length,
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Future<void> _removeFavorite(BuildContext context, WidgetRef ref, ProductModel product) async {
    if (!ref.read(authProvider).isAuthenticated) return;
    try {
      await ref.read(homeServiceProvider).toggleCatalogFavorite(product);
      if (context.mounted) {
        ref.invalidate(favoriteProductsProvider);
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to remove from favorites'.tr),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }
}

class _FavoriteEvCard extends StatelessWidget {
  const _FavoriteEvCard({
    required this.product,
    required this.onTap,
    required this.onRemove,
  });

  final ProductModel product;
  final VoidCallback onTap;
  final VoidCallback onRemove;

  static const _primaryGreen = Color(0xFF2E7D32);
  static const _deepGreen = Color(0xFF1B5E20);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final url = imageUrl(product.thumbnail);
    final hasDiscount = (product.discountPercentage ?? 0) > 0;
    final price = hasDiscount ? product.discountPrice! : product.price;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Ink(
          decoration: BoxDecoration(
            color: isDark ? theme.colorScheme.surfaceContainerHighest : Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: theme.colorScheme.outlineVariant.withValues(alpha: isDark ? 0.3 : 0.45),
            ),
            boxShadow: isDark
                ? null
                : [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.04),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ClipRRect(
                borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
                child: AspectRatio(
                  aspectRatio: 16 / 10,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (url.isEmpty)
                        ColoredBox(
                          color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
                          child: Icon(
                            Icons.electric_car_rounded,
                            size: 48,
                            color: _primaryGreen.withValues(alpha: 0.35),
                          ),
                        )
                      else
                        OptimizedNetworkImage(
                          url: url,
                          cacheWidth: 640,
                          fit: BoxFit.cover,
                        ),
                      Positioned.fill(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Colors.black.withValues(alpha: 0.05),
                                Colors.transparent,
                                Colors.black.withValues(alpha: 0.35),
                              ],
                              stops: const [0.0, 0.55, 1.0],
                            ),
                          ),
                        ),
                      ),
                      if (hasDiscount)
                        Positioned(
                          top: 10,
                          left: 10,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(
                                colors: [Color(0xFFE53935), Color(0xFFFF5252)],
                              ),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              '-${product.discountPercentage!.toStringAsFixed(0)}%',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ),
                      Positioned(
                        top: 8,
                        right: 8,
                        child: Material(
                          color: Colors.transparent,
                          child: InkWell(
                            onTap: onRemove,
                            borderRadius: BorderRadius.circular(20),
                            child: Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.92),
                                shape: BoxShape.circle,
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.12),
                                    blurRadius: 8,
                                    offset: const Offset(0, 2),
                                  ),
                                ],
                              ),
                              child: const Icon(
                                Icons.favorite_rounded,
                                color: Color(0xFFE53935),
                                size: 18,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      (product.brand ?? 'EV').toUpperCase(),
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: _primaryGreen,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.7,
                        fontSize: 10,
                      ),
                    ),
                    const Gap(4),
                    Text(
                      '${product.brand ?? ''} ${product.model ?? product.name}'.trim(),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.2,
                        height: 1.2,
                      ),
                    ),
                    if (product.isDealerListing) ...[
                      const Gap(6),
                      DealerBadge(
                        name: product.dealerName,
                        logo: product.dealerLogo,
                        compact: true,
                      ),
                    ] else if (product.verifiedByEvtopia) ...[
                      const Gap(6),
                      const VerifiedByEvtopiaBadge(compact: true),
                    ],
                    if (product.drivingRange != null || product.year != null) ...[
                      const Gap(8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          if (product.drivingRange != null && product.drivingRange!.isNotEmpty)
                            _SpecChip(
                              icon: Icons.bolt_rounded,
                              label: product.drivingRange!,
                              color: _primaryGreen,
                              background: _primaryGreen.withValues(alpha: 0.08),
                            ),
                          if (product.year != null)
                            _SpecChip(
                              label: '${product.year}',
                              color: theme.colorScheme.onSurfaceVariant,
                              background: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.6),
                            ),
                        ],
                      ),
                    ],
                    const Gap(10),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.baseline,
                            textBaseline: TextBaseline.alphabetic,
                            children: [
                              Flexible(
                                child: Text(
                                  formatPrice(price),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: -0.4,
                                  ),
                                ),
                              ),
                              Text(
                                ' ETB'.tr,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: _deepGreen,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 10,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color: _primaryGreen.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'View'.tr,
                                style: TextStyle(
                                  color: _primaryGreen,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              Gap(3),
                              Icon(
                                Icons.arrow_forward_rounded,
                                size: 14,
                                color: _primaryGreen,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    if (hasDiscount)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          '${'ETB'.tr} ${formatPrice(product.price)}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.5),
                            decoration: TextDecoration.lineThrough,
                            fontSize: 11,
                          ),
                        ),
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

class _SpecChip extends StatelessWidget {
  const _SpecChip({
    required this.label,
    required this.color,
    required this.background,
    this.icon,
  });

  final String label;
  final Color color;
  final Color background;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 12, color: color),
            const Gap(3),
          ],
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 10,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _FavoritesLoadingSkeleton extends StatelessWidget {
  const _FavoritesLoadingSkeleton();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final placeholderColor = isDark
        ? theme.colorScheme.surfaceContainerHighest
        : Colors.grey.shade200;

    return ListView.separated(
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
      itemCount: 4,
      separatorBuilder: (_, __) => const Gap(14),
      itemBuilder: (_, __) => Container(
        height: 260,
        decoration: BoxDecoration(
          color: placeholderColor,
          borderRadius: BorderRadius.circular(20),
        ),
      ),
    );
  }
}

class _RefreshScrollable extends StatelessWidget {
  const _RefreshScrollable({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        return SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(
            parent: BouncingScrollPhysics(),
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: child,
          ),
        );
      },
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({
    required this.icon,
    required this.title,
    this.subtitle,
  });

  final IconData icon;
  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.6),
                shape: BoxShape.circle,
              ),
              child: Icon(
                icon,
                size: 46,
                color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.6),
              ),
            ),
            const Gap(16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
                letterSpacing: -0.2,
              ),
            ),
            if (subtitle != null) ...[
              const Gap(6),
              Text(
                subtitle!,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.8),
                  height: 1.4,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

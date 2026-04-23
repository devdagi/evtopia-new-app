import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/product_model.dart';
import '../providers/auth_provider.dart';
import '../providers/home_provider.dart';
import '../providers/notification_provider.dart';
import '../utils/image_url.dart';
import '../widgets/optimized_network_image.dart';
import '../widgets/skeleton_loader.dart';
import 'product_detail_screen.dart';

const _green = Color(0xFF2E7D32);

class ProductsScreen extends ConsumerStatefulWidget {
  const ProductsScreen({super.key});
  @override
  ConsumerState<ProductsScreen> createState() => _ProductsScreenState();
}

class _ProductsScreenState extends ConsumerState<ProductsScreen> {
  final _searchController = TextEditingController();
  final _scrollController = ScrollController();
  List<ProductModel> _products = [];
  int _total = 0;
  int _page = 1;
  bool _loading = false;
  bool _loadingMore = false;
  static const int _perPage = 12;

  String _search = '';
  double _minPrice = 0;
  double _maxPrice = 10000000;
  String? _sortBy;
  String? _sortType;
  bool _sorting = false;

  static const _sortOptions = [
    _SortOption('Newest',    'newest',          null),
    _SortOption('Popular',   null,              'popular_products'),
    _SortOption('Most Liked','most_liked',      null),
    _SortOption('Low → High','low_to_high',     null),
    _SortOption('High → Low','heigh_to_low',    null),
  ];

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _load();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final pos = _scrollController.position;
    if (pos.maxScrollExtent > 0 && pos.pixels >= pos.maxScrollExtent - 400) _loadMore();
  }

  Future<void> _load({bool resetPage = true, bool sorting = false}) async {
    if (_loading) return;
    if (resetPage) _page = 1;
    setState(() { _loading = true; if (sorting) _sorting = true; });
    final res = await ref.read(homeServiceProvider).getProducts(
      page: _page, perPage: _perPage,
      search: _search, minPrice: _minPrice, maxPrice: _maxPrice,
      sortBy: _sortBy, sortType: _sortType,`n    );
    if (!mounted) return;
    setState(() {
      _loading = false;
      _sorting = false;
      if (res != null) {
        _total = res.total;
        _products = resetPage ? res.products : [..._products, ...res.products];
      }
    });
  }

  Future<void> _loadMore() async {
    if (_loadingMore || _loading || _products.length >= _total) return;
    setState(() => _loadingMore = true);
    _page++;
    final res = await ref.read(homeServiceProvider).getProducts(
      page: _page, perPage: _perPage,
      search: _search, minPrice: _minPrice, maxPrice: _maxPrice,
      sortBy: _sortBy, sortType: _sortType,`n    );
    if (!mounted) return;
    setState(() {
      _loadingMore = false;
      if (res != null) _products = [..._products, ...res.products];
    });
  }

  Future<void> _toggleFavorite(ProductModel product) async {
    if (!ref.read(authProvider).isAuthenticated) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Login to save EV's")),
      );
      return;
    }
    try {
      await ref.read(homeServiceProvider).toggleFavorite(product.id);
      if (!mounted) return;
      setState(() {
        final i = _products.indexWhere((p) => p.id == product.id);
        if (i >= 0) _products[i] = product.copyWith(isFavorite: !product.isFavorite);
      });
    } catch (_) {}
  }

  void _showFilter() {
    final minC = TextEditingController(text: _minPrice > 0 ? _minPrice.toStringAsFixed(0) : '');
    final maxC = TextEditingController(text: _maxPrice < 10000000 ? _maxPrice.toStringAsFixed(0) : '');
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _FilterSheet(
        minController: minC,
        maxController: maxC,
        onApply: (min, max) {
          setState(() { _minPrice = min; _maxPrice = max; });
          _load();
        },
        onReset: () {
          setState(() { _minPrice = 0; _maxPrice = 10000000; });
          _load();
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final topPad = MediaQuery.of(context).padding.top;

    return Scaffold(
      backgroundColor: cs.surface,
      body: Column(
        children: [
          // ── Header ──────────────────────────────────────────────
          ClipRect(
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
              child: Container(
                color: cs.surface.withValues(alpha: 0.85),
                padding: EdgeInsets.fromLTRB(16, topPad + 8, 16, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text("EV's",
                          style: theme.textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w900, letterSpacing: -0.5,
                          ),
                        ),
                        const Spacer(),
                        Consumer(builder: (ctx, ref, _) {
                          final count = ref.watch(notificationProvider).unreadCount;
                          return Badge(
                            isLabelVisible: count > 0,
                            label: Text('${count > 99 ? 99 : count}'),
                            child: IconButton(
                              icon: const Icon(Icons.notifications_outlined),
                              onPressed: () => Navigator.of(context).pushNamed('/notifications'),
                            ),
                          );
                        }),
                      ],
                    ),
                    const SizedBox(height: 10),
                    // Search + filter
                    Row(
                      children: [
                        Expanded(
                          child: Container(
                            height: 46,
                            decoration: BoxDecoration(
                              color: cs.surfaceContainerHighest.withValues(alpha: 0.6),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: TextField(
                              controller: _searchController,
                              style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
                              decoration: InputDecoration(
                                hintText: 'Search EVs...',
                                hintStyle: TextStyle(color: cs.onSurfaceVariant.withValues(alpha: 0.4), fontWeight: FontWeight.w500),
                                prefixIcon: Icon(Icons.search_rounded, size: 20, color: cs.onSurfaceVariant.withValues(alpha: 0.5)),
                                suffixIcon: _searchController.text.isNotEmpty
                                    ? IconButton(icon: const Icon(Icons.close_rounded, size: 16), onPressed: () { _searchController.clear(); setState(() => _search = ''); _load(); })
                                    : null,
                                border: InputBorder.none,
                                contentPadding: const EdgeInsets.symmetric(vertical: 12),
                              ),
                              onSubmitted: (_) { _search = _searchController.text.trim(); _load(); },
                              onChanged: (_) => setState(() {}),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        GestureDetector(
                          onTap: _showFilter,
                          child: Container(
                            height: 46, width: 46,
                            decoration: BoxDecoration(
                              color: (_minPrice > 0 || _maxPrice < 10000000)
                                  ? _green.withValues(alpha: 0.12)
                                  : cs.surfaceContainerHighest.withValues(alpha: 0.6),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Icon(Icons.tune_rounded,
                              color: (_minPrice > 0 || _maxPrice < 10000000) ? _green : cs.onSurfaceVariant,
                              size: 22,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    // Sort chips
                    SizedBox(
                      height: 32,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: _sortOptions.length,
                        separatorBuilder: (_, __) => const SizedBox(width: 8),
                        itemBuilder: (_, i) {
                          final opt = _sortOptions[i];
                          final active = _sortBy == opt.value;
                          return GestureDetector(
                            onTap: () {
                              final active = _sortBy == opt.sortBy && _sortType == opt.sortType;
                              setState(() {
                                _sortBy = active ? null : opt.sortBy;
                                _sortType = active ? null : opt.sortType;
                              });
                              _load(sorting: true);
                            },
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                              decoration: BoxDecoration(
                                color: (_sortBy == opt.sortBy && _sortType == opt.sortType && (opt.sortBy != null || opt.sortType != null))
                                    ? _green
                                    : cs.surfaceContainerHighest.withValues(alpha: 0.6),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(opt.label,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: (_sortBy == opt.sortBy && _sortType == opt.sortType && (opt.sortBy != null || opt.sortType != null))
                                      ? Colors.white
                                      : cs.onSurfaceVariant,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          // ── Content ─────────────────────────────────────────────
          Expanded(
            child: (_loading && _products.isEmpty) || _sorting
                ? const SkeletonProductGrid(crossAxisCount: 2, itemCount: 6)
                : _products.isEmpty
                    ? _EmptyState(onReset: () { _search = ''; _searchController.clear(); _sortBy = null; _minPrice = 0; _maxPrice = 10000000; _load(); })
                    : RefreshIndicator(
                        onRefresh: () => _load(),
                        color: _green,
                        child: GridView.builder(
                          controller: _scrollController,
                          padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
                          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 2,
                            crossAxisSpacing: 14,
                            mainAxisSpacing: 14,
                            childAspectRatio: 0.72,
                          ),
                          itemCount: _products.length + (_loadingMore || _products.length < _total ? 1 : 0),
                          itemBuilder: (ctx, i) {
                            if (i >= _products.length) {
                              return const Center(child: Padding(
                                padding: EdgeInsets.all(16),
                                child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2, color: _green)),
                              ));
                            }
                            final p = _products[i];
                            return RepaintBoundary(
                              child: _EvCard(
                                product: p,
                                onTap: () => Navigator.of(ctx).push(MaterialPageRoute<void>(
                                  builder: (_) => ProductDetailScreen(productId: p.id),
                                )),
                                onFavorite: () => _toggleFavorite(p),
                              ),
                            );
                          },
                        ),
                      ),
          ),
        ],
      ),
    );
  }
}

// ── Sort option model ────────────────────────────────────────────
class _SortOption {
  const _SortOption(this.label, this.sortBy, this.sortType);
  final String label;
  final String? sortBy;
  final String? sortType;
}

// ── EV Card ──────────────────────────────────────────────────────
class _EvCard extends StatelessWidget {
  const _EvCard({required this.product, required this.onTap, this.onFavorite});
  final ProductModel product;
  final VoidCallback onTap;
  final VoidCallback? onFavorite;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final url = imageUrl(product.thumbnail);
    final hasDiscount = (product.discountPercentage ?? 0) > 0;
    final price = hasDiscount ? product.discountPrice! : product.price;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: cs.surface,
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(color: Colors.black.withValues(alpha: 0.06), blurRadius: 16, offset: const Offset(0, 6)),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Image
            Expanded(
              flex: 14,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  url.isEmpty
                      ? ColoredBox(color: cs.surfaceContainerHighest.withValues(alpha: 0.4),
                          child: Icon(Icons.electric_car_rounded, size: 36, color: cs.onSurfaceVariant.withValues(alpha: 0.2)))
                      : OptimizedNetworkImage(url: url, cacheWidth: 360, fit: BoxFit.cover),

                  // Gradient
                  Positioned.fill(child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter, end: Alignment.bottomCenter,
                        colors: [Colors.transparent, Colors.black.withValues(alpha: 0.12)],
                      ),
                    ),
                  )),

                  // Discount
                  if (hasDiscount)
                    Positioned(top: 8, left: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                        decoration: BoxDecoration(color: const Color(0xFFE53935), borderRadius: BorderRadius.circular(8)),
                        child: Text('${product.discountPercentage!.toStringAsFixed(0)}%',
                          style: const TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.w900)),
                      ),
                    ),

                  // Favorite
                  Positioned(top: 6, right: 6,
                    child: GestureDetector(
                      onTap: onFavorite,
                      child: Container(
                        width: 32, height: 32,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.9),
                          shape: BoxShape.circle,
                          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.08), blurRadius: 6)],
                        ),
                        child: Icon(
                          product.isFavorite ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                          size: 16,
                          color: product.isFavorite ? const Color(0xFFE57373) : cs.onSurfaceVariant.withValues(alpha: 0.5),
                        ),
                      ),
                    ),
                  ),

                  // Stats row — bottom of image
                  Positioned(
                    bottom: 0, left: 0, right: 0,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.bottomCenter,
                          end: Alignment.topCenter,
                          colors: [Colors.black.withValues(alpha: 0.55), Colors.transparent],
                        ),
                      ),
                      child: Row(
                        children: [
                          if (product.visitCount != null && product.visitCount! > 0) ...[
                            const Icon(Icons.visibility_rounded, size: 11, color: Colors.white70),
                            const SizedBox(width: 3),
                            Text(
                              product.visitCount! > 999
                                  ? '${(product.visitCount! / 1000).toStringAsFixed(1)}k'
                                  : '${product.visitCount}',
                              style: const TextStyle(color: Colors.white70, fontSize: 10, fontWeight: FontWeight.w700),
                            ),
                            const SizedBox(width: 8),
                          ],
                          if (product.favoritesCount != null && product.favoritesCount! > 0) ...[
                            const Icon(Icons.favorite_rounded, size: 11, color: Color(0xFFEF9A9A)),
                            const SizedBox(width: 3),
                            Text(
                              product.favoritesCount! > 999
                                  ? '${(product.favoritesCount! / 1000).toStringAsFixed(1)}k'
                                  : '${product.favoritesCount}',
                              style: const TextStyle(color: Colors.white70, fontSize: 10, fontWeight: FontWeight.w700),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // Info
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${product.brand ?? ''} ${product.model ?? product.name}'.trim(),
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800, fontSize: 13, letterSpacing: -0.4, height: 1.2,
                    ),
                    maxLines: 1, overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 4),
                  if (product.year != null || product.drivingRange != null)
                    Text(
                      [if (product.year != null) '${product.year}', if (product.drivingRange != null) product.drivingRange!].join(' · '),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: cs.onSurfaceVariant.withValues(alpha: 0.45), fontSize: 10, fontWeight: FontWeight.w600,
                      ),
                      maxLines: 1, overflow: TextOverflow.ellipsis,
                    ),
                  const SizedBox(height: 8),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Expanded(
                        child: Text(
                          price.toStringAsFixed(0),
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w900, fontSize: 16, letterSpacing: -0.6,
                          ),
                          maxLines: 1, overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Text(' ETB',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: _green, fontWeight: FontWeight.w800, fontSize: 9,
                        ),
                      ),
                    ],
                  ),
                  if (hasDiscount)
                    Text('ETB ${product.price.toStringAsFixed(0)}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: cs.onSurfaceVariant.withValues(alpha: 0.3),
                        decoration: TextDecoration.lineThrough, fontSize: 10,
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

// ── Empty state ──────────────────────────────────────────────────
class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.onReset});
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72, height: 72,
              decoration: BoxDecoration(color: _green.withValues(alpha: 0.08), shape: BoxShape.circle),
              child: const Icon(Icons.electric_car_rounded, size: 36, color: _green),
            ),
            const SizedBox(height: 16),
            Text("No EV's found", style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            Text('Try adjusting your search or filters.',
              style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            TextButton(onPressed: onReset, child: const Text('Clear filters')),
          ],
        ),
      ),
    );
  }
}

// ── Filter bottom sheet ──────────────────────────────────────────
class _FilterSheet extends StatelessWidget {
  const _FilterSheet({required this.minController, required this.maxController, required this.onApply, required this.onReset});
  final TextEditingController minController;
  final TextEditingController maxController;
  final void Function(double min, double max) onApply;
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.fromLTRB(24, 16, 24, MediaQuery.of(context).viewInsets.bottom + 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(child: Container(width: 36, height: 4, decoration: BoxDecoration(color: cs.outlineVariant, borderRadius: BorderRadius.circular(2)))),
          const SizedBox(height: 20),
          Text('Filter', style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 20),
          Text('Price range (ETB)', style: theme.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700, color: cs.onSurfaceVariant)),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(child: TextField(
                controller: minController,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: 'Min', hintText: '0', prefixText: 'ETB ',
                  filled: true, border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                ),
              )),
              const SizedBox(width: 12),
              Expanded(child: TextField(
                controller: maxController,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: 'Max', hintText: 'Any', prefixText: 'ETB ',
                  filled: true, border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                ),
              )),
            ],
          ),
          const SizedBox(height: 24),
          Row(
            children: [
              Expanded(child: OutlinedButton(
                onPressed: () { Navigator.pop(context); onReset(); },
                style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
                child: const Text('Reset'),
              )),
              const SizedBox(width: 12),
              Expanded(child: FilledButton(
                onPressed: () {
                  final min = double.tryParse(minController.text.trim()) ?? 0;
                  final max = double.tryParse(maxController.text.trim()) ?? 10000000;
                  Navigator.pop(context);
                  onApply(min, max);
                },
                style: FilledButton.styleFrom(
                  backgroundColor: _green,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                child: const Text('Apply'),
              )),
            ],
          ),
        ],
      ),
    );
  }
}

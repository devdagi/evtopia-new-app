import 'dart:async';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/product_model.dart';
import '../providers/auth_provider.dart';
import '../providers/connectivity_provider.dart';
import '../providers/home_provider.dart';
import '../providers/notification_provider.dart';
import '../utils/force_refresh.dart';
import '../utils/image_url.dart';
import '../utils/catalog_navigation.dart';
import '../widgets/dealer_badge.dart';
import '../widgets/optimized_network_image.dart';
import '../widgets/skeleton_loader.dart';
import '../widgets/verified_by_evtopia_badge.dart';

const _green = Color(0xFF2E7D32);
const _greenDark = Color(0xFF1B5E20);

class ProductsScreen extends ConsumerStatefulWidget {
  const ProductsScreen({super.key});
  @override
  ConsumerState<ProductsScreen> createState() => _ProductsScreenState();
}

class _ProductsScreenState extends ConsumerState<ProductsScreen> {
  final _searchController = TextEditingController();
  final _scrollController = ScrollController();
  Timer? _debounceTimer;
  List<ProductModel> _products = [];
  int _total = 0;
  int _page = 1;
  bool _loading = false;
  bool _loadingMore = false;
  static const int _perPage = 12;

  String _search = '';
  String? _selectedBrand;
  double _minPrice = 0;
  double _maxPrice = 10000000;
  String? _sortBy;
  String? _sortType;
  bool _sorting = false;

  static const _brands = [
    'All',
    'BYD',
    'Tesla',
    'Volkswagen',
    'Hyundai',
    'NIO',
    'Zeekr',
    'Toyota',
    'BMW',
    'Mercedes',
  ];

  static const _sortOptions = [
    _SortOption('✨ Newest', sortBy: 'newest', sortType: null),
    _SortOption('🔥 Popular', sortBy: null, sortType: 'popular_products'),
    _SortOption('❤️ Most Liked', sortBy: 'most_liked', sortType: null),
    _SortOption('📈 Low → High', sortBy: 'low_to_high', sortType: null),
    _SortOption('📉 High → Low', sortBy: 'heigh_to_low', sortType: null),
  ];

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    productSearchQueryNotifier.addListener(_onExternalSearchQueryChanged);
    productSortByNotifier.addListener(_onExternalSortChanged);
    productSortTypeNotifier.addListener(_onExternalSortChanged);
    _checkExternalSearchQuery();
    _checkExternalSort();
    _load();
  }

  @override
  void dispose() {
    productSearchQueryNotifier.removeListener(_onExternalSearchQueryChanged);
    productSortByNotifier.removeListener(_onExternalSortChanged);
    productSortTypeNotifier.removeListener(_onExternalSortChanged);
    _debounceTimer?.cancel();
    _searchController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _checkExternalSearchQuery() {
    final query = productSearchQueryNotifier.value;
    if (query.isNotEmpty) {
      _search = query;
      _searchController.text = query;
      productSearchQueryNotifier.value = '';
    }
  }

  void _onExternalSearchQueryChanged() {
    final query = productSearchQueryNotifier.value;
    if (query.isNotEmpty && mounted) {
      setState(() {
        _search = query;
        _searchController.text = query;
      });
      productSearchQueryNotifier.value = '';
      _load(force: true);
    }
  }

  void _checkExternalSort() {
    final sortBy = productSortByNotifier.value;
    final sortType = productSortTypeNotifier.value;
    if (sortBy != null || sortType != null) {
      _sortBy = sortBy;
      _sortType = sortType;
      productSortByNotifier.value = null;
      productSortTypeNotifier.value = null;
    }
  }

  void _onExternalSortChanged() {
    final sortBy = productSortByNotifier.value;
    final sortType = productSortTypeNotifier.value;
    if ((sortBy != null || sortType != null) && mounted) {
      setState(() {
        _sortBy = sortBy;
        _sortType = sortType;
      });
      productSortByNotifier.value = null;
      productSortTypeNotifier.value = null;
      _load(force: true, sorting: true);
    }
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final pos = _scrollController.position;
    if (pos.maxScrollExtent > 0 && pos.pixels >= pos.maxScrollExtent - 400) {
      _loadMore();
    }
  }

  String get _effectiveSearch {
    final term = _search.trim();
    if (_selectedBrand != null && _selectedBrand != 'All') {
      return term.isEmpty ? _selectedBrand! : '$_selectedBrand $term';
    }
    return term;
  }

  int _requestId = 0;

  Future<void> _load({bool resetPage = true, bool sorting = false, bool force = false, bool forceRefresh = false}) async {
    if (_loading && !force) return;
    if (resetPage) _page = 1;
    final currentRequestId = ++_requestId;

    setState(() {
      _loading = true;
      _loadingMore = false;
      if (sorting) _sorting = true;
    });
    final res = await ref.read(homeServiceProvider).getProducts(
          page: _page,
          perPage: _perPage,
          search: _effectiveSearch,
          // Omit default 0–10M range so cars above 10M still list (same as web).
          minPrice: _minPrice > 0 ? _minPrice : null,
          maxPrice: _maxPrice < 10000000 ? _maxPrice : null,
          sortBy: _sortBy,
          sortType: _sortType,
          includeDealers: true,
          forceRefresh: forceRefresh,
        );
    if (!mounted) return;
    if (currentRequestId != _requestId) return;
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
    final currentRequestId = _requestId;
    setState(() => _loadingMore = true);
    _page++;
    final res = await ref.read(homeServiceProvider).getProducts(
          page: _page,
          perPage: _perPage,
          search: _effectiveSearch,
          minPrice: _minPrice > 0 ? _minPrice : null,
          maxPrice: _maxPrice < 10000000 ? _maxPrice : null,
          sortBy: _sortBy,
          sortType: _sortType,
          includeDealers: true,
        );
    if (!mounted) return;
    if (currentRequestId != _requestId) {
      setState(() => _loadingMore = false);
      return;
    }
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
      await ref.read(homeServiceProvider).toggleCatalogFavorite(product);
      if (!mounted) return;
      setState(() {
        final i = _products.indexWhere((p) =>
            (product.catalogId != null && p.catalogId == product.catalogId) ||
            (p.id == product.id && p.isDealerListing == product.isDealerListing));
        if (i >= 0) {
          final isFav = !_products[i].isFavorite;
          final favCount = (_products[i].favoritesCount ?? 0) + (isFav ? 1 : -1);
          _products[i] = _products[i].copyWith(
            isFavorite: isFav,
            favoritesCount: favCount < 0 ? 0 : favCount,
          );
        }
      });
      ref.invalidate(favoriteProductsProvider);
      if (!product.isDealerListing) {
        ref.invalidate(productDetailProvider(product.id));
      }
    } catch (_) {}
  }

  void _showFilter() {
    final minC = TextEditingController(
        text: _minPrice > 0 ? _minPrice.toStringAsFixed(0) : '');
    final maxC = TextEditingController(
        text: _maxPrice < 10000000 ? _maxPrice.toStringAsFixed(0) : '');
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _FilterSheet(
        minController: minC,
        maxController: maxC,
        currentMin: _minPrice,
        currentMax: _maxPrice,
        onApply: (min, max) {
          setState(() {
            _minPrice = min;
            _maxPrice = max;
          });
          _load();
        },
        onReset: () {
          setState(() {
            _minPrice = 0;
            _maxPrice = 10000000;
          });
          _load();
        },
      ),
    );
  }

  bool get _hasActiveFilters => _minPrice > 0 || _maxPrice < 10000000;

  @override
  Widget build(BuildContext context) {
    ref.listen<bool>(connectivityProvider, (previous, next) {
      if (previous == false && next == true) {
        _load(force: true, forceRefresh: true);
      }
    });
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final topPad = MediaQuery.of(context).padding.top;

    return Scaffold(
      backgroundColor: cs.surface,
      body: Column(
        children: [
          // ── Premium Sticky Header ─────────────────────────────────────
          ClipRect(
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
              child: Container(
                decoration: BoxDecoration(
                  color: cs.surface.withValues(alpha: 0.88),
                  border: Border(
                    bottom: BorderSide(
                      color: cs.outlineVariant.withValues(alpha: 0.2),
                      width: 0.5,
                    ),
                  ),
                ),
                padding: EdgeInsets.fromLTRB(16, topPad + 8, 16, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Title & Actions Row
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                "EV Showroom",
                                style: theme.textTheme.headlineSmall?.copyWith(
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: -0.5,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                "Discover & compare premium electric cars",
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: cs.onSurfaceVariant.withValues(alpha: 0.6),
                                  fontWeight: FontWeight.w500,
                                  fontSize: 11,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        // Notification Badge Icon
                        Consumer(builder: (ctx, ref, _) {
                          final count = ref.watch(notificationProvider).unreadCount;
                          return Badge(
                            isLabelVisible: count > 0,
                            label: Text('${count > 99 ? 99 : count}'),
                            child: Container(
                              height: 38,
                              width: 38,
                              decoration: BoxDecoration(
                                color: cs.surfaceContainerHighest.withValues(alpha: 0.5),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: IconButton(
                                padding: EdgeInsets.zero,
                                icon: const Icon(Icons.notifications_outlined, size: 20),
                                onPressed: () => Navigator.of(context).pushNamed('/notifications'),
                              ),
                            ),
                          );
                        }),
                      ],
                    ),
                    const SizedBox(height: 12),

                    // Search & Filter Bar
                    Row(
                      children: [
                        Expanded(
                          child: Container(
                            height: 46,
                            decoration: BoxDecoration(
                              color: cs.surfaceContainerHighest.withValues(alpha: 0.6),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: _searchController.text.isNotEmpty
                                    ? _green.withValues(alpha: 0.4)
                                    : Colors.transparent,
                                width: 1,
                              ),
                            ),
                            child: TextField(
                              controller: _searchController,
                              style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
                              decoration: InputDecoration(
                                hintText: 'Search brand, model, range...',
                                hintStyle: TextStyle(
                                  color: cs.onSurfaceVariant.withValues(alpha: 0.45),
                                  fontWeight: FontWeight.w500,
                                  fontSize: 13,
                                ),
                                prefixIcon: Icon(
                                  Icons.search_rounded,
                                  size: 20,
                                  color: cs.onSurfaceVariant.withValues(alpha: 0.5),
                                ),
                                suffixIcon: _searchController.text.isNotEmpty
                                    ? IconButton(
                                        icon: const Icon(Icons.close_rounded, size: 16),
                                        onPressed: () {
                                          _searchController.clear();
                                          _debounceTimer?.cancel();
                                          setState(() => _search = '');
                                          _load();
                                        },
                                      )
                                    : null,
                                border: InputBorder.none,
                                contentPadding: const EdgeInsets.symmetric(vertical: 12),
                              ),
                              textInputAction: TextInputAction.search,
                              onSubmitted: (_) {
                                _debounceTimer?.cancel();
                                _search = _searchController.text.trim();
                                FocusScope.of(context).unfocus();
                                _load(force: true);
                              },
                              onChanged: (val) {
                                _search = val.trim();
                                setState(() {});
                                _debounceTimer?.cancel();
                                if (val.isEmpty) {
                                  _load(force: true);
                                } else {
                                  _debounceTimer = Timer(const Duration(milliseconds: 200), () {
                                    if (!mounted) return;
                                    _load(force: true);
                                  });
                                }
                              },
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        // Filter button with active badge dot
                        GestureDetector(
                          onTap: _showFilter,
                          child: Stack(
                            children: [
                              Container(
                                height: 46,
                                width: 46,
                                decoration: BoxDecoration(
                                  color: _hasActiveFilters
                                      ? _green.withValues(alpha: 0.14)
                                      : cs.surfaceContainerHighest.withValues(alpha: 0.6),
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: _hasActiveFilters ? _green : Colors.transparent,
                                    width: 1.5,
                                  ),
                                ),
                                child: Icon(
                                  Icons.tune_rounded,
                                  color: _hasActiveFilters ? _green : cs.onSurfaceVariant,
                                  size: 22,
                                ),
                              ),
                              if (_hasActiveFilters)
                                Positioned(
                                  top: 8,
                                  right: 8,
                                  child: Container(
                                    width: 8,
                                    height: 8,
                                    decoration: const BoxDecoration(
                                      color: _green,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),

                    // Brand Selection Pills (Horizontal Scroll)
                    SizedBox(
                      height: 32,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: _brands.length,
                        separatorBuilder: (_, __) => const SizedBox(width: 6),
                        itemBuilder: (_, i) {
                          final brand = _brands[i];
                          final isSelected = (brand == 'All' && (_selectedBrand == null || _selectedBrand == 'All')) ||
                              _selectedBrand == brand;
                          return GestureDetector(
                            onTap: () {
                              setState(() {
                                _selectedBrand = brand == 'All' ? null : brand;
                              });
                              _load();
                            },
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                              decoration: BoxDecoration(
                                color: isSelected
                                    ? _green
                                    : cs.surfaceContainerHighest.withValues(alpha: 0.5),
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(
                                  color: isSelected
                                      ? _green
                                      : cs.outlineVariant.withValues(alpha: 0.2),
                                  width: 1,
                                ),
                              ),
                              child: Text(
                                brand,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: isSelected ? Colors.white : cs.onSurfaceVariant,
                                  fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                                  fontSize: 11,
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 8),

                    // Sort Pills Row (Horizontal Scroll)
                    SizedBox(
                      height: 28,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: _sortOptions.length,
                        separatorBuilder: (_, __) => const SizedBox(width: 6),
                        itemBuilder: (_, i) {
                          final opt = _sortOptions[i];
                          final active = _sortBy == opt.sortBy && _sortType == opt.sortType;
                          return GestureDetector(
                            onTap: () {
                              setState(() {
                                if (active) {
                                  _sortBy = null;
                                  _sortType = null;
                                } else {
                                  _sortBy = opt.sortBy;
                                  _sortType = opt.sortType;
                                }
                              });
                              _load(sorting: true);
                            },
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: active
                                    ? cs.onSurface
                                    : cs.surfaceContainerHighest.withValues(alpha: 0.35),
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: Text(
                                opt.label,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: active ? cs.surface : cs.onSurfaceVariant,
                                  fontWeight: active ? FontWeight.w800 : FontWeight.w500,
                                  fontSize: 10,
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

          // ── Main Content Grid / List ──────────────────────────────────
          Expanded(
            child: (_loading && _products.isEmpty) || _sorting
                ? const SkeletonProductGrid(crossAxisCount: 2, itemCount: 6)
                : _products.isEmpty
                    ? _EmptyState(onReset: () {
                        _search = '';
                        _searchController.clear();
                        _selectedBrand = null;
                        _sortBy = null;
                        _sortType = null;
                        _minPrice = 0;
                        _maxPrice = 10000000;
                        _load();
                      })
                    : RefreshIndicator(
                        onRefresh: () async {
                          await ForceRefresh.clearImageCaches();
                          await _load(force: true, forceRefresh: true);
                        },
                        color: _green,
                        child: GridView.builder(
                          controller: _scrollController,
                          padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
                          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 2,
                            crossAxisSpacing: 14,
                            mainAxisSpacing: 14,
                            childAspectRatio: 0.68,
                          ),
                          itemCount: _products.length +
                              (_loadingMore || _products.length < _total ? 1 : 0),
                          itemBuilder: (ctx, i) {
                            if (i >= _products.length) {
                              return const Center(
                                child: Padding(
                                  padding: EdgeInsets.all(16),
                                  child: SizedBox(
                                    width: 22,
                                    height: 22,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: _green,
                                    ),
                                  ),
                                ),
                              );
                            }
                            final p = _products[i];
                            return RepaintBoundary(
                              key: ValueKey('ev_${p.catalogId ?? p.id}'),
                              child: _EvGridCard(
                                product: p,
                                onTap: () => openCatalogProduct(ctx, p),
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
  const _SortOption(this.label, {this.sortBy, this.sortType});
  final String label;
  final String? sortBy;
  final String? sortType;
}

// ── EV Grid Card ──────────────────────────────────────────────────
class _EvGridCard extends StatelessWidget {
  const _EvGridCard({required this.product, required this.onTap, this.onFavorite});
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
          border: Border.all(
            color: cs.outlineVariant.withValues(alpha: 0.15),
            width: 1,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Vehicle Image Section
            Expanded(
              flex: 14,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  url.isEmpty
                      ? ColoredBox(
                          color: cs.surfaceContainerHighest.withValues(alpha: 0.4),
                          child: Icon(
                            Icons.electric_car_rounded,
                            size: 38,
                            color: cs.onSurfaceVariant.withValues(alpha: 0.2),
                          ),
                        )
                      : OptimizedNetworkImage(url: url, cacheWidth: 360, fit: BoxFit.cover),

                  // Subtle scrim for stats pop
                  Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.black.withValues(alpha: 0.08),
                            Colors.transparent,
                            Colors.black.withValues(alpha: 0.3),
                          ],
                          stops: const [0.0, 0.5, 1.0],
                        ),
                      ),
                    ),
                  ),

                  // Top Left: Discount tag
                  if (hasDiscount)
                    Positioned(
                      top: 8,
                      left: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [Color(0xFFE53935), Color(0xFFFF5252)],
                          ),
                          borderRadius: BorderRadius.circular(8),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.red.withValues(alpha: 0.3),
                              blurRadius: 4,
                            ),
                          ],
                        ),
                        child: Text(
                          '-${product.discountPercentage!.toStringAsFixed(0)}%',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 9,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                    ),

                  // Top Right: Verified Badge & Frosted Heart Button
                  Positioned(
                    top: 6,
                    right: 6,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        if (product.isDealerListing) ...[
                          DealerBadge(
                            name: product.dealerName,
                            logo: product.dealerLogo,
                            compact: true,
                          ),
                          const SizedBox(width: 6),
                        ] else if (product.verifiedByEvtopia) ...[
                          const VerifiedByEvtopiaBadge(compact: true),
                          const SizedBox(width: 6),
                        ],
                        GestureDetector(
                          onTap: onFavorite,
                          child: Container(
                            width: 32,
                            height: 32,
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
                            child: Icon(
                              product.isFavorite
                                  ? Icons.favorite_rounded
                                  : Icons.favorite_border_rounded,
                              size: 16,
                              color: product.isFavorite
                                  ? const Color(0xFFE53935)
                                  : cs.onSurfaceVariant.withValues(alpha: 0.5),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Bottom Stats overlay
                  Positioned(
                    bottom: 4,
                    left: 6,
                    right: 6,
                    child: Row(
                      children: [
                        if (product.visitCount != null && product.visitCount! > 0) ...[
                          const Icon(Icons.visibility_rounded, size: 11, color: Colors.white70),
                          const SizedBox(width: 3),
                          Text(
                            product.visitCount! > 999
                                ? '${(product.visitCount! / 1000).toStringAsFixed(1)}k'
                                : '${product.visitCount}',
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                            ),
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
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // Card Body Info
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Brand Badge
                  Text(
                    (product.brand ?? 'EV').toUpperCase(),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: _green,
                      fontWeight: FontWeight.w900,
                      fontSize: 9,
                      letterSpacing: 0.6,
                    ),
                  ),
                  const SizedBox(height: 2),
                  // Model / Title
                  Text(
                    '${product.brand ?? ''} ${product.model ?? product.name}'.trim(),
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      fontSize: 13,
                      letterSpacing: -0.3,
                      height: 1.2,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (product.isDealerListing && product.dealerName != null) ...[
                    const SizedBox(height: 3),
                    Text(
                      'Sold by ${product.dealerName}',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: cs.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                        fontSize: 10,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                  const SizedBox(height: 6),

                  // Specs Row (Driving Range / Year / Battery)
                  Wrap(
                    spacing: 4,
                    runSpacing: 4,
                    children: [
                      if (product.drivingRange != null && product.drivingRange!.isNotEmpty)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: _green.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.bolt_rounded, size: 10, color: _green),
                              const SizedBox(width: 2),
                              Text(
                                product.drivingRange!,
                                style: const TextStyle(
                                  color: _greenDark,
                                  fontSize: 9,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      if (product.year != null)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: cs.surfaceContainerHighest.withValues(alpha: 0.5),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            '${product.year}',
                            style: TextStyle(
                              color: cs.onSurfaceVariant,
                              fontSize: 9,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),

                  // Price Row
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Expanded(
                        child: Text(
                          formatPrice(price),
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w900,
                            fontSize: 15,
                            letterSpacing: -0.6,
                            color: cs.onSurface,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Text(
                        ' ETB',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: _green,
                          fontWeight: FontWeight.w900,
                          fontSize: 9,
                        ),
                      ),
                    ],
                  ),
                  if (hasDiscount)
                    Text(
                      'ETB ${formatPrice(product.price)}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: cs.onSurfaceVariant.withValues(alpha: 0.4),
                        decoration: TextDecoration.lineThrough,
                        fontSize: 9,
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
    final cs = theme.colorScheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                color: _green.withValues(alpha: 0.08),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.electric_car_rounded,
                size: 32,
                color: _green,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              "No EV's found",
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
                fontSize: 17,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'We couldn\'t find any electric vehicles matching your search or filters.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: cs.onSurfaceVariant.withValues(alpha: 0.7),
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: onReset,
              style: ElevatedButton.styleFrom(
                backgroundColor: _green,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text(
                'Reset all filters',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Filter bottom sheet ──────────────────────────────────────────
class _FilterSheet extends StatefulWidget {
  const _FilterSheet({
    required this.minController,
    required this.maxController,
    required this.currentMin,
    required this.currentMax,
    required this.onApply,
    required this.onReset,
  });

  final TextEditingController minController;
  final TextEditingController maxController;
  final double currentMin;
  final double currentMax;
  final void Function(double min, double max) onApply;
  final VoidCallback onReset;

  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<_FilterSheet> {
  void _setPreset(double min, double max) {
    widget.minController.text = min > 0 ? min.toStringAsFixed(0) : '';
    widget.maxController.text = max < 10000000 ? max.toStringAsFixed(0) : '';
    setState(() {});
  }

  @override
  void dispose() {
    widget.minController.dispose();
    widget.maxController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: EdgeInsets.fromLTRB(
          24, 16, 24, MediaQuery.of(context).viewInsets.bottom + 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Handle indicator
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: cs.outlineVariant.withValues(alpha: 0.4),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              Text(
                'Filter EVs',
                style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
              ),
              const Spacer(),
              TextButton(
                onPressed: () {
                  Navigator.pop(context);
                  widget.onReset();
                },
                child: const Text(
                  'Reset',
                  style: TextStyle(color: _green, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Price Header
          Text(
            'Price Range (ETB)',
            style: theme.textTheme.labelLarge?.copyWith(
              fontWeight: FontWeight.w700,
              color: cs.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 10),

          // Quick Presets Chips
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _PresetChip(
                label: '< 2M ETB',
                onTap: () => _setPreset(0, 2000000),
              ),
              _PresetChip(
                label: '2M - 5M ETB',
                onTap: () => _setPreset(2000000, 5000000),
              ),
              _PresetChip(
                label: '5M - 8M ETB',
                onTap: () => _setPreset(5000000, 8000000),
              ),
              _PresetChip(
                label: '> 8M ETB',
                onTap: () => _setPreset(8000000, 10000000),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Inputs Row
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: widget.minController,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: 'Min Price',
                    hintText: '0',
                    prefixText: 'ETB ',
                    filled: true,
                    fillColor: cs.surfaceContainerHighest.withValues(alpha: 0.4),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: widget.maxController,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: 'Max Price',
                    hintText: 'Any',
                    prefixText: 'ETB ',
                    filled: true,
                    fillColor: cs.surfaceContainerHighest.withValues(alpha: 0.4),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),

          // Apply Button
          FilledButton(
            onPressed: () {
              final min = double.tryParse(widget.minController.text.trim()) ?? 0;
              final max = double.tryParse(widget.maxController.text.trim()) ?? 10000000;
              Navigator.pop(context);
              widget.onApply(min, max);
            },
            style: FilledButton.styleFrom(
              backgroundColor: _green,
              padding: const EdgeInsets.symmetric(vertical: 16),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            ),
            child: const Text(
              'Apply Filters',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    );
  }
}

class _PresetChip extends StatelessWidget {
  const _PresetChip({required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: cs.surfaceContainerHighest.withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.2)),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: cs.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

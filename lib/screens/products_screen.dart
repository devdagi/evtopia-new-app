import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/product_model.dart';
import '../providers/auth_provider.dart';
import '../providers/connectivity_provider.dart';
import '../providers/home_provider.dart';
import '../providers/my_car_provider.dart';
import '../providers/notification_provider.dart';
import '../utils/force_refresh.dart';
import '../utils/image_url.dart';
import '../utils/catalog_navigation.dart';
import '../widgets/brand_logo_image.dart';
import '../widgets/dealer_badge.dart';
import '../widgets/optimized_network_image.dart';
import '../widgets/skeleton_loader.dart';
import '../widgets/verified_by_evtopia_badge.dart';
import '../core/i18n/app_strings.dart';

// ─────────────────────────── Design tokens ───────────────────────────
// Modern marketplace look: soft grey page, white cards, one green accent.
// Dark values match the app's dark theme.
const _green = Color(0xFF16A05A);
const _greenLight = Color(0xFF4ADE80);
const _red = Color(0xFFE5484D);

class _Tone {
  _Tone(BuildContext context) : isDark = Theme.of(context).brightness == Brightness.dark;

  final bool isDark;

  // Dark values match the app's dark theme (scaffold #0F1216, surface #1A1F24).
  Color get bg => isDark ? const Color(0xFF0F1216) : const Color(0xFFF5F6F8);

  /// Card surface.
  Color get card => isDark ? const Color(0xFF1A1F24) : Colors.white;

  /// Photo backdrop / input fill / unselected chip.
  Color get stage => isDark ? const Color(0xFF232A31) : const Color(0xFFEDEFF2);
  Color get line => isDark ? Colors.white.withValues(alpha: 0.10) : const Color(0xFFE8EAED);

  /// Text colour.
  Color get ink => isDark ? const Color(0xFFE8EAED) : const Color(0xFF0D0F12);

  /// Fill for primary controls (search bar, selected chips, buttons):
  /// black in light mode, a raised slate grey in dark mode (never white).
  Color get control => isDark ? const Color(0xFF2A323B) : const Color(0xFF0D0F12);
  Color get onControl => isDark ? const Color(0xFFF1F3F5) : Colors.white;
  Color get muted => isDark ? Colors.white.withValues(alpha: 0.6) : const Color(0xFF636B74);
  Color get faint => isDark ? Colors.white.withValues(alpha: 0.35) : const Color(0xFFA3AAB2);
  Color get accent => isDark ? _greenLight : _green;
  Color get onAccent => isDark ? const Color(0xFF04140A) : Colors.white;
}

/// Brand logos (name → logo url) from the admin brand-logo list.
/// The endpoint needs a signed-in user, so guests get an empty map and see
/// letter avatars instead. Errors also fall back to an empty map.
final _evBrandLogosProvider = FutureProvider<Map<String, String>>((ref) async {
  final signedIn = ref.watch(authProvider.select((s) => s.isAuthenticated));
  if (!signedIn) return const {};
  try {
    final logos = await ref.read(myCarServiceProvider).fetchBrandLogos();
    return {
      for (final l in logos)
        if ((l.logoUrl ?? '').isNotEmpty) l.name.trim().toLowerCase(): l.logoUrl!,
    };
  } catch (_) {
    return const {};
  }
});

String? _logoFor(Map<String, String> logos, String brand) {
  final key = brand.trim().toLowerCase();
  if (key.isEmpty || key == 'all') return null;
  final direct = logos[key];
  if (direct != null) return direct;
  for (final e in logos.entries) {
    if (e.key.startsWith(key) || key.startsWith(e.key)) return e.value;
  }
  return null;
}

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

  /// Layout: false = 2-column grid, true = wide one-column cards (UI only).
  bool _wide = false;

  /// "Popular right now" carousel (shown only when nothing is filtered).
  List<ProductModel> _popular = [];

  /// Shows the back-to-top button after scrolling down.
  bool _showTop = false;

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

  static List<_SortOption> get _sortOptions => [
    _SortOption('Newest'.tr, Icons.auto_awesome_rounded, sortBy: 'newest', sortType: null),
    _SortOption('Popular'.tr, Icons.local_fire_department_rounded, sortBy: null, sortType: 'popular_products'),
    _SortOption('Most liked'.tr, Icons.favorite_rounded, sortBy: 'most_liked', sortType: null),
    _SortOption('Price: low to high'.tr, Icons.trending_up_rounded, sortBy: 'low_to_high', sortType: null),
    _SortOption('Price: high to low'.tr, Icons.trending_down_rounded, sortBy: 'heigh_to_low', sortType: null),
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
    _loadPopular();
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
    final showTop = pos.pixels > 900;
    if (showTop != _showTop) setState(() => _showTop = showTop);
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
        SnackBar(content: Text("Login to save EV's".tr)),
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

  _SortOption? get _activeSort {
    for (final o in _sortOptions) {
      if (o.sortBy == _sortBy && o.sortType == _sortType && (_sortBy != null || _sortType != null)) return o;
    }
    return null;
  }

  void _showSort() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => _SortSheet(
        options: _sortOptions,
        active: _activeSort,
        onSelect: (opt) {
          setState(() {
            if (opt == null || identical(opt, _activeSort)) {
              _sortBy = null;
              _sortType = null;
            } else {
              _sortBy = opt.sortBy;
              _sortType = opt.sortType;
            }
          });
          _load(sorting: true);
        },
      ),
    );
  }

  void _resetAll() {
    _search = '';
    _searchController.clear();
    _selectedBrand = null;
    _sortBy = null;
    _sortType = null;
    _minPrice = 0;
    _maxPrice = 10000000;
    _load();
  }


  bool get _isDefaultView =>
      _search.trim().isEmpty &&
      _selectedBrand == null &&
      !_hasActiveFilters &&
      _sortBy == null &&
      _sortType == null;

  /// Read-only fetch of the most popular EVs for the carousel.
  Future<void> _loadPopular({bool forceRefresh = false}) async {
    try {
      final res = await ref.read(homeServiceProvider).getProducts(
            page: 1,
            perPage: 8,
            search: '',
            sortType: 'popular_products',
            includeDealers: true,
            forceRefresh: forceRefresh,
          );
      if (!mounted || res == null) return;
      setState(() => _popular = res.products);
    } catch (_) {}
  }

  void _selectBrand(String? brand) {
    setState(() => _selectedBrand = (brand == null || brand == 'All') ? null : brand);
    _load();
  }

  void _showBrandSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _BrandSheet(
        brands: _brands,
        selected: _selectedBrand,
        onSelect: (b) {
          Navigator.pop(context);
          _selectBrand(b);
        },
      ),
    );
  }

  void _scrollToTop() {
    if (!_scrollController.hasClients) return;
    _scrollController.animateTo(0, duration: const Duration(milliseconds: 500), curve: Curves.easeOutCubic);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<bool>(connectivityProvider, (previous, next) {
      if (previous == false && next == true) {
        _load(force: true, forceRefresh: true);
        _loadPopular(forceRefresh: true);
      }
    });
    final t = _Tone(context);
    final logos = ref.watch(_evBrandLogosProvider).valueOrNull ?? const <String, String>{};
    final showSkeleton = (_loading && _products.isEmpty) || _sorting;
    final hasMore = _loadingMore || _products.length < _total;
    final defaultView = _isDefaultView;
    final anyActive = !defaultView;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: t.isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: t.bg,
        floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
        floatingActionButton: AnimatedScale(
          scale: _showTop ? 1 : 0,
          duration: const Duration(milliseconds: 200),
          child: Padding(
            padding: const EdgeInsets.only(bottom: 84),
            child: FloatingActionButton.small(
              heroTag: 'evs-top',
              tooltip: 'Back to top'.tr,
              onPressed: _scrollToTop,
              backgroundColor: t.card,
              foregroundColor: t.ink,
              elevation: 3,
              child: const Icon(Icons.keyboard_arrow_up_rounded),
            ),
          ),
        ),
        body: SafeArea(
          bottom: false,
          child: RefreshIndicator(
          onRefresh: () async {
            await ForceRefresh.clearImageCaches();
            await Future.wait([
              _load(force: true, forceRefresh: true),
              _loadPopular(forceRefresh: true),
            ]);
          },
          color: t.accent,
          child: CustomScrollView(
            controller: _scrollController,
            physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
            slivers: [
              // ── Title (scrolls away) ──
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 20, 12),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Explore EVs'.tr,
                              style: TextStyle(
                                color: t.ink,
                                fontSize: 28,
                                height: 1.1,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.8,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              _total > 0 ? '{n} electric cars to explore'.trf({'n': _total}) : 'Discover and compare electric cars'.tr,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: t.muted, fontSize: 13.5),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Consumer(builder: (ctx, ref, _) {
                        final count = ref.watch(notificationProvider).unreadCount;
                        return _OutlineCircleButton(
                          icon: Icons.notifications_none_rounded,
                          tooltip: 'Notifications'.tr,
                          badge: count,
                          onTap: () => Navigator.of(context).pushNamed('/notifications'),
                        );
                      }),
                    ],
                  ),
                ),
              ),

              // ── Sticky search + quick filters ──
              SliverPersistentHeader(
                pinned: true,
                delegate: _PinnedToolbar(
                  background: t.bg,
                  child: Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: _SearchField(
                          controller: _searchController,
                          onClear: () {
                            _searchController.clear();
                            _debounceTimer?.cancel();
                            setState(() => _search = '');
                            _load();
                          },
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
                      const SizedBox(height: 10),
                      SizedBox(
                        height: 40,
                        child: ListView(
                          scrollDirection: Axis.horizontal,
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          children: [
                            if (anyActive) ...[
                              _QuickChip(
                                icon: Icons.close_rounded,
                                label: 'Clear'.tr,
                                onTap: _resetAll,
                              ),
                              const SizedBox(width: 8),
                            ],
                            _QuickChip(
                              icon: Icons.directions_car_filled_outlined,
                              label: _selectedBrand ?? 'Brand'.tr,
                              active: _selectedBrand != null,
                              dropdown: true,
                              onTap: _showBrandSheet,
                            ),
                            const SizedBox(width: 8),
                            _QuickChip(
                              icon: Icons.payments_outlined,
                              label: _hasActiveFilters ? _priceLabel() : 'Price'.tr,
                              active: _hasActiveFilters,
                              dropdown: true,
                              onTap: _showFilter,
                            ),
                            const SizedBox(width: 8),
                            _QuickChip(
                              icon: Icons.swap_vert_rounded,
                              label: _activeSort?.label ?? 'Sort'.tr,
                              active: _activeSort != null,
                              dropdown: true,
                              onTap: _showSort,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // ── Default view: brands + popular carousel ──
              if (defaultView) ...[
                SliverToBoxAdapter(
                  child: _SectionTitle(title: 'Top brands'.tr, action: 'See all'.tr, onAction: _showBrandSheet),
                ),
                SliverToBoxAdapter(
                  child: SizedBox(
                    height: 96,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      itemCount: _brands.length - 1,
                      separatorBuilder: (_, __) => const SizedBox(width: 4),
                      itemBuilder: (_, i) {
                        final brand = _brands[i + 1]; // skip "All"
                        return _BrandTile(
                          label: brand,
                          logoUrl: _logoFor(logos, brand),
                          selected: false,
                          onTap: () => _selectBrand(brand),
                        );
                      },
                    ),
                  ),
                ),
                if (_popular.isNotEmpty) ...[
                  SliverToBoxAdapter(child: _SectionTitle(title: 'Popular right now'.tr)),
                  SliverToBoxAdapter(
                    child: SizedBox(
                      height: 238,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        itemCount: _popular.length,
                        separatorBuilder: (_, __) => const SizedBox(width: 12),
                        itemBuilder: (ctx, i) {
                          final p = _popular[i];
                          return _PopularCard(
                            key: ValueKey('ev_pop_${p.catalogId ?? p.id}'),
                            product: p,
                            rank: i + 1,
                            onTap: () => openCatalogProduct(ctx, p),
                          );
                        },
                      ),
                    ),
                  ),
                ],
              ],

              // ── Results header ──
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 22, 16, 10),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              defaultView ? 'All EVs'.tr : 'Results'.tr,
                              style: TextStyle(color: t.ink, fontSize: 18, fontWeight: FontWeight.w800, letterSpacing: -0.3),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              showSkeleton
                                  ? 'Loading…'
                                  : (_search.trim().isNotEmpty
                                      ? '{n} found for "{q}"'.trf({'n': _total, 'q': _search.trim()})
                                      : (_total == 1 ? '{n} car' : '{n} cars').trf({'n': _total})),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: t.muted, fontSize: 12.5),
                            ),
                          ],
                        ),
                      ),
                      _LayoutToggle(wide: _wide, onChanged: (v) => setState(() => _wide = v)),
                    ],
                  ),
                ),
              ),

              if (showSkeleton)
                const SliverFillRemaining(
                  child: SkeletonProductGrid(crossAxisCount: 2, itemCount: 6),
                )
              else if (_products.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: _EmptyState(onReset: _resetAll),
                )
              else if (_wide)
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  sliver: SliverList.separated(
                    itemCount: _products.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 14),
                    itemBuilder: (ctx, i) {
                      final p = _products[i];
                      return RepaintBoundary(
                        key: ValueKey('ev_wide_${p.catalogId ?? p.id}'),
                        child: Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(color: t.card, borderRadius: BorderRadius.circular(30)),
                          child: _EvWideCard(
                            product: p,
                            onTap: () => openCatalogProduct(ctx, p),
                            onFavorite: () => _toggleFavorite(p),
                          ),
                        ),
                      );
                    },
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  sliver: SliverGrid.builder(
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      crossAxisSpacing: 12,
                      mainAxisSpacing: 12,
                      mainAxisExtent: 286,
                    ),
                    itemCount: _products.length,
                    itemBuilder: (ctx, i) {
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

              if (!showSkeleton && _products.isNotEmpty && hasMore)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Center(
                      child: SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(strokeWidth: 2, color: t.accent),
                      ),
                    ),
                  ),
                ),

              if (!showSkeleton && _products.isNotEmpty && !hasMore)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 22),
                    child: Center(
                      child: Text(
                        "You've seen all $_total EVs",
                        style: TextStyle(color: t.faint, fontSize: 12.5, fontWeight: FontWeight.w500),
                      ),
                    ),
                  ),
                ),

              const SliverToBoxAdapter(child: SizedBox(height: 130)),
            ],
          ),
        ),
        ),
      ),
    );
  }

  String _priceLabel() {
    String short(double v) {
      if (v >= 1000000) {
        final m = v / 1000000;
        return '${m == m.roundToDouble() ? m.toStringAsFixed(0) : m.toStringAsFixed(1)}M';
      }
      if (v >= 1000) return '${(v / 1000).toStringAsFixed(0)}K';
      return v.toStringAsFixed(0);
    }

    final hasMin = _minPrice > 0;
    final hasMax = _maxPrice < 10000000;
    if (hasMin && hasMax) return '${short(_minPrice)} – ${short(_maxPrice)}';
    if (hasMin) return 'From {p}'.trf({'p': short(_minPrice)});
    return 'Under {p}'.trf({'p': short(_maxPrice)});
  }
}

// ─────────────────────────── Sticky toolbar ───────────────────────────

class _PinnedToolbar extends SliverPersistentHeaderDelegate {
  _PinnedToolbar({required this.child, required this.background});

  final Widget child;
  final Color background;

  static const double _body = 118;

  @override
  double get minExtent => _body;

  @override
  double get maxExtent => _body;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) {
    final pinned = overlapsContent || shrinkOffset > 0;
    return Container(
      decoration: BoxDecoration(
        color: background,
        boxShadow: pinned
            ? [BoxShadow(color: Colors.black.withValues(alpha: 0.06), blurRadius: 12, offset: const Offset(0, 4))]
            : null,
      ),
      padding: const EdgeInsets.only(top: 6, bottom: 10),
      child: child,
    );
  }

  @override
  bool shouldRebuild(covariant _PinnedToolbar old) => true;
}

class _SearchField extends StatelessWidget {
  const _SearchField({
    required this.controller,
    required this.onClear,
    required this.onSubmitted,
    required this.onChanged,
  });

  final TextEditingController controller;
  final VoidCallback onClear;
  final ValueChanged<String> onSubmitted;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final t = _Tone(context);
    return Container(
      height: 52,
      padding: const EdgeInsets.only(left: 16, right: 4),
      decoration: BoxDecoration(
        color: t.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: t.line),
      ),
      child: Row(
        children: [
          Icon(Icons.search_rounded, size: 22, color: t.muted),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              controller: controller,
              cursorColor: t.accent,
              style: TextStyle(color: t.ink, fontSize: 15, fontWeight: FontWeight.w500),
              decoration: InputDecoration(
                hintText: 'Search brand or model'.tr,
                hintStyle: TextStyle(color: t.faint, fontSize: 15),
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                filled: false,
                isDense: true,
                contentPadding: EdgeInsets.zero,
              ),
              textInputAction: TextInputAction.search,
              onSubmitted: onSubmitted,
              onChanged: onChanged,
            ),
          ),
          if (controller.text.isNotEmpty)
            IconButton(
              tooltip: 'Clear search'.tr,
              onPressed: onClear,
              icon: Icon(Icons.cancel_rounded, size: 20, color: t.faint),
            ),
        ],
      ),
    );
  }
}

/// Dropdown-style filter chip (Brand ▾, Price ▾, Sort ▾).
class _QuickChip extends StatelessWidget {
  const _QuickChip({
    required this.icon,
    required this.label,
    required this.onTap,
    this.active = false,
    this.dropdown = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool active;
  final bool dropdown;

  @override
  Widget build(BuildContext context) {
    final t = _Tone(context);
    final fg = active ? t.onControl : t.ink;
    return Material(
      color: active ? t.control : t.card,
      shape: StadiumBorder(side: BorderSide(color: active ? t.control : t.line)),
      child: InkWell(
        onTap: onTap,
        customBorder: const StadiumBorder(),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 17, color: active ? fg : t.muted),
              const SizedBox(width: 6),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 150),
                child: Text(
                  label.tr,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: fg, fontSize: 13.5, fontWeight: FontWeight.w600),
                ),
              ),
              if (dropdown) ...[
                const SizedBox(width: 2),
                Icon(Icons.keyboard_arrow_down_rounded, size: 18, color: active ? fg : t.muted),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.title, this.action, this.onAction});

  final String title;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final t = _Tone(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 12, 10),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: TextStyle(color: t.ink, fontSize: 18, fontWeight: FontWeight.w800, letterSpacing: -0.3),
            ),
          ),
          if (action != null && onAction != null)
            TextButton(
              onPressed: onAction,
              style: TextButton.styleFrom(foregroundColor: t.accent, visualDensity: VisualDensity.compact),
              child: Text(action!, style: const TextStyle(fontWeight: FontWeight.w700)),
            ),
        ],
      ),
    );
  }
}

// ─────────────────────────── Brands ───────────────────────────

class _BrandAvatar extends StatelessWidget {
  const _BrandAvatar({required this.label, required this.logoUrl, required this.selected, this.size = 60});

  final String label;
  final String? logoUrl;
  final bool selected;
  final double size;

  @override
  Widget build(BuildContext context) {
    final t = _Tone(context);
    final isAll = label == 'All';
    final hasLogo = logoUrl != null && logoUrl!.isNotEmpty;
    final mono = label.length <= 3 ? label : label.substring(0, 1);

    Widget inner;
    if (isAll) {
      inner = Icon(Icons.apps_rounded, size: size * 0.4, color: t.ink);
    } else if (hasLogo) {
      inner = Padding(
        padding: EdgeInsets.all(size * 0.2),
        child: BrandLogoImage(url: imageUrl(logoUrl), width: size * 0.6, height: size * 0.6, fit: BoxFit.contain),
      );
    } else {
      inner = Text(
        mono,
        style: TextStyle(color: t.ink, fontSize: mono.length > 1 ? size * 0.24 : size * 0.36, fontWeight: FontWeight.w800),
      );
    }

    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        // Logos are usually dark, so keep their disc white in both modes.
        color: hasLogo ? Colors.white : t.card,
        shape: BoxShape.circle,
        border: Border.all(color: selected ? t.accent : t.line, width: selected ? 2.5 : 1),
      ),
      child: inner,
    );
  }
}

class _BrandTile extends StatelessWidget {
  const _BrandTile({required this.label, required this.logoUrl, required this.selected, required this.onTap});

  final String label;
  final String? logoUrl;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = _Tone(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: SizedBox(
        width: 72,
        child: Column(
          children: [
            const SizedBox(height: 4),
            _BrandAvatar(label: label, logoUrl: logoUrl, selected: selected),
            const SizedBox(height: 7),
            Text(
              label.tr,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: selected ? t.accent : t.ink,
                fontSize: 12,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BrandSheet extends ConsumerWidget {
  const _BrandSheet({required this.brands, required this.selected, required this.onSelect});

  final List<String> brands;
  final String? selected;
  final ValueChanged<String?> onSelect;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = _Tone(context);
    final logos = ref.watch(_evBrandLogosProvider).valueOrNull ?? const <String, String>{};
    return Container(
      decoration: BoxDecoration(
        color: t.card,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: EdgeInsets.fromLTRB(20, 12, 20, 20 + MediaQuery.paddingOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(color: t.line, borderRadius: BorderRadius.circular(2)),
            ),
          ),
          const SizedBox(height: 18),
          Text('Choose a brand'.tr, style: TextStyle(color: t.ink, fontSize: 20, fontWeight: FontWeight.w800)),
          const SizedBox(height: 16),
          GridView.count(
            crossAxisCount: 4,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 8,
            crossAxisSpacing: 4,
            childAspectRatio: 0.82,
            children: [
              for (final b in brands)
                _BrandTile(
                  label: b,
                  logoUrl: _logoFor(logos, b),
                  selected: (b == 'All' && selected == null) || b == selected,
                  onTap: () => onSelect(b == 'All' ? null : b),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────── Cards ───────────────────────────

/// Two-column card: white card, inset photo, name, quick specs and price.
class _EvGridCard extends StatelessWidget {
  const _EvGridCard({required this.product, required this.onTap, this.onFavorite});
  final ProductModel product;
  final VoidCallback onTap;
  final VoidCallback? onFavorite;

  @override
  Widget build(BuildContext context) {
    final t = _Tone(context);
    final url = imageUrl(product.thumbnail);
    final hasDiscount = (product.discountPercentage ?? 0) > 0;
    final price = hasDiscount ? product.discountPrice! : product.price;
    final range = product.drivingRange?.trim() ?? '';

    return Material(
      color: t.card,
      borderRadius: BorderRadius.circular(24),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      _CarPhoto(url: url, cacheWidth: 240),
                      if (hasDiscount)
                        Positioned(top: 8, left: 8, child: _DiscountTag(percent: product.discountPercentage!)),
                      Positioned(
                        top: 6,
                        right: 6,
                        child: _HeartButton(active: product.isFavorite, onTap: onFavorite, size: 32),
                      ),
                      Positioned(
                        left: 6,
                        bottom: 6,
                        right: 6,
                        child: Align(alignment: Alignment.centerLeft, child: _sellerBadge(product)),
                      ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 10, 4, 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _title(product),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: t.ink, fontSize: 15, fontWeight: FontWeight.w700, letterSpacing: -0.3),
                    ),
                    const SizedBox(height: 5),
                    Row(
                      children: [
                        if (range.isNotEmpty) ...[
                          Icon(Icons.bolt_rounded, size: 14, color: t.accent),
                          const SizedBox(width: 2),
                          Flexible(
                            child: Text(
                              range,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: t.muted, fontSize: 12, fontWeight: FontWeight.w500),
                            ),
                          ),
                        ],
                        if (range.isNotEmpty && product.year != null) const SizedBox(width: 8),
                        if (product.year != null) ...[
                          Icon(Icons.calendar_today_rounded, size: 11.5, color: t.faint),
                          const SizedBox(width: 3),
                          Text('${product.year}', style: TextStyle(color: t.muted, fontSize: 12, fontWeight: FontWeight.w500)),
                        ],
                        if (range.isEmpty && product.year == null)
                          Flexible(
                            child: Text(
                              product.isDealerListing && product.dealerName != null
                                  ? product.dealerName!
                                  : (product.brand ?? 'Electric vehicle'.tr),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: t.muted, fontSize: 12),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '${'ETB'.tr} ${formatPrice(price)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: t.ink, fontSize: 16.5, fontWeight: FontWeight.w800, letterSpacing: -0.5),
                    ),
                    if (hasDiscount)
                      Text(
                        '${'ETB'.tr} ${formatPrice(product.price)}',
                        maxLines: 1,
                        style: TextStyle(color: t.faint, fontSize: 11, decoration: TextDecoration.lineThrough),
                      )
                    else
                      const SizedBox(height: 13),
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

/// Wide card in the "Popular right now" carousel.
class _PopularCard extends StatelessWidget {
  const _PopularCard({super.key, required this.product, required this.rank, required this.onTap});

  final ProductModel product;
  final int rank;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = _Tone(context);
    final width = MediaQuery.sizeOf(context).width * 0.74;
    final hasDiscount = (product.discountPercentage ?? 0) > 0;
    final price = hasDiscount ? product.discountPrice! : product.price;

    return SizedBox(
      width: width,
      child: Material(
        color: t.card,
        borderRadius: BorderRadius.circular(26),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(20),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        _CarPhoto(url: imageUrl(product.thumbnail), cacheWidth: width),
                        Positioned(
                          top: 10,
                          left: 10,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.55),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.local_fire_department_rounded, size: 13, color: Color(0xFFFFB347)),
                                const SizedBox(width: 4),
                                Text(
                                  '#{n} Popular'.trf({'n': rank}),
                                  style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700),
                                ),
                              ],
                            ),
                          ),
                        ),
                        if (hasDiscount)
                          Positioned(top: 10, right: 10, child: _DiscountTag(percent: product.discountPercentage!)),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 10, 8, 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _title(product),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: t.ink, fontSize: 15.5, fontWeight: FontWeight.w700, letterSpacing: -0.3),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${'ETB'.tr} ${formatPrice(price)}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: t.accent, fontSize: 14.5, fontWeight: FontWeight.w800),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(color: t.control, shape: BoxShape.circle),
                        child: Icon(Icons.arrow_forward_rounded, size: 18, color: t.onControl),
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

// ── Sort option model ────────────────────────────────────────────
class _SortOption {
  const _SortOption(this.label, this.icon, {this.sortBy, this.sortType});
  final String label;
  final IconData icon;
  final String? sortBy;
  final String? sortType;
}

// ─────────────────────────── Header pieces ───────────────────────────

class _OutlineCircleButton extends StatelessWidget {
  const _OutlineCircleButton({required this.icon, required this.tooltip, required this.onTap, this.badge = 0});

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final int badge;

  @override
  Widget build(BuildContext context) {
    final t = _Tone(context);
    return Tooltip(
      message: tooltip,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Material(
            color: Colors.transparent,
            shape: CircleBorder(side: BorderSide(color: t.line, width: 1.5)),
            child: InkWell(
              onTap: onTap,
              customBorder: const CircleBorder(),
              child: SizedBox(width: 46, height: 46, child: Icon(icon, size: 22, color: t.ink)),
            ),
          ),
          if (badge > 0)
            Positioned(
              top: -2,
              right: -2,
              child: IgnorePointer(
                child: Container(
                  constraints: const BoxConstraints(minWidth: 18, minHeight: 18),
                  padding: const EdgeInsets.symmetric(horizontal: 5),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: _red,
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(color: t.bg, width: 2),
                  ),
                  child: Text(
                    badge > 99 ? '99+' : '$badge',
                    style: const TextStyle(color: Colors.white, fontSize: 9.5, fontWeight: FontWeight.w800, height: 1.2),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Ink-coloured search bar with the filter button built in.
class _LayoutToggle extends StatelessWidget {
  const _LayoutToggle({required this.wide, required this.onChanged});

  final bool wide;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final t = _Tone(context);

    Widget seg(IconData icon, bool on, bool value, String tip) => Tooltip(
          message: tip,
          child: GestureDetector(
            onTap: () => onChanged(value),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: 34,
              height: 30,
              decoration: BoxDecoration(
                color: on ? t.control : Colors.transparent,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, size: 17, color: on ? t.onControl : t.muted),
            ),
          ),
        );

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(color: t.stage, borderRadius: BorderRadius.circular(13)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          seg(Icons.grid_view_rounded, !wide, false, 'Grid view'.tr),
          seg(Icons.view_agenda_rounded, wide, true, 'Large view'.tr),
        ],
      ),
    );
  }
}

// ─────────────────────────── Cards ───────────────────────────

String _compact(int n) => n > 999 ? '${(n / 1000).toStringAsFixed(1)}k' : '$n';

String _title(ProductModel p) => '${p.brand ?? ''} ${p.model ?? p.name}'.trim();

class _HeartButton extends StatelessWidget {
  const _HeartButton({required this.active, this.onTap, this.size = 34});

  final bool active;
  final VoidCallback? onTap;
  final double size;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.94),
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(color: Colors.black.withValues(alpha: 0.12), blurRadius: 10, offset: const Offset(0, 3)),
          ],
        ),
        child: Icon(
          active ? Icons.favorite_rounded : Icons.favorite_border_rounded,
          size: size * 0.5,
          color: active ? _red : const Color(0xFF3A4048),
        ),
      ),
    );
  }
}

class _DiscountTag extends StatelessWidget {
  const _DiscountTag({required this.percent});

  final double percent;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(color: _red, borderRadius: BorderRadius.circular(9)),
      child: Text(
        '-${percent.toStringAsFixed(0)}%',
        style: const TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w800),
      ),
    );
  }
}

class _CarPhoto extends StatelessWidget {
  const _CarPhoto({required this.url, required this.cacheWidth});

  final String url;
  final double cacheWidth;

  @override
  Widget build(BuildContext context) {
    final t = _Tone(context);
    if (url.isEmpty) {
      return ColoredBox(
        color: t.stage,
        child: Center(child: Icon(Icons.electric_car_rounded, size: 44, color: t.faint)),
      );
    }
    return ColoredBox(
      color: t.stage,
      child: OptimizedNetworkImage(url: url, cacheWidth: cacheWidth, fit: BoxFit.cover),
    );
  }
}

Widget _sellerBadge(ProductModel product) {
  if (product.isDealerListing) {
    return DealerBadge(name: product.dealerName, logo: product.dealerLogo, compact: true);
  }
  if (product.verifiedByEvtopia) return const VerifiedByEvtopiaBadge(compact: true);
  return const SizedBox.shrink();
}

/// One-column "large view" card with a spec strip.
class _EvWideCard extends StatelessWidget {
  const _EvWideCard({required this.product, required this.onTap, this.onFavorite});
  final ProductModel product;
  final VoidCallback onTap;
  final VoidCallback? onFavorite;

  @override
  Widget build(BuildContext context) {
    final t = _Tone(context);
    final url = imageUrl(product.thumbnail);
    final hasDiscount = (product.discountPercentage ?? 0) > 0;
    final price = hasDiscount ? product.discountPrice! : product.price;
    final width = MediaQuery.sizeOf(context).width;

    String clean(String? v) => v?.trim() ?? '';
    final specs = <_Spec>[
      if (clean(product.drivingRange).isNotEmpty) _Spec(Icons.route_rounded, 'Range'.tr, clean(product.drivingRange)),
      if (clean(product.batteryCapacity).isNotEmpty) _Spec(Icons.battery_charging_full_rounded, 'Battery'.tr, clean(product.batteryCapacity)),
      if (clean(product.accelerationTime).isNotEmpty) _Spec(Icons.speed_rounded, '0–100', clean(product.accelerationTime)),
      if (clean(product.peakPower).isNotEmpty) _Spec(Icons.bolt_rounded, 'Power'.tr, clean(product.peakPower)),
      if (product.year != null) _Spec(Icons.calendar_today_rounded, 'Year'.tr, '${product.year}'),
    ].take(3).toList();

    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AspectRatio(
            aspectRatio: 16 / 10,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(26),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  _CarPhoto(url: url, cacheWidth: width.clamp(300.0, 700.0)),
                  Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Colors.transparent, Colors.black.withValues(alpha: 0.62)],
                          stops: const [0.45, 1],
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    top: 12,
                    left: 12,
                    right: 12,
                    child: Row(
                      children: [
                        if (hasDiscount) ...[
                          _DiscountTag(percent: product.discountPercentage!),
                          const SizedBox(width: 6),
                        ],
                        Flexible(child: _sellerBadge(product)),
                        const Spacer(),
                        _HeartButton(active: product.isFavorite, onTap: onFavorite, size: 38),
                      ],
                    ),
                  ),
                  Positioned(
                    left: 16,
                    right: 16,
                    bottom: 14,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if ((product.brand ?? '').isNotEmpty)
                                Text(
                                  product.brand!.toUpperCase(),
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.75),
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 1.6,
                                  ),
                                ),
                              Text(
                                product.model ?? product.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 22,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if ((product.visitCount ?? 0) > 0 || (product.favoritesCount ?? 0) > 0)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.35),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if ((product.visitCount ?? 0) > 0) ...[
                                  const Icon(Icons.visibility_rounded, size: 12, color: Colors.white70),
                                  const SizedBox(width: 3),
                                  Text(
                                    _compact(product.visitCount!),
                                    style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700),
                                  ),
                                ],
                                if ((product.visitCount ?? 0) > 0 && (product.favoritesCount ?? 0) > 0)
                                  const SizedBox(width: 8),
                                if ((product.favoritesCount ?? 0) > 0) ...[
                                  const Icon(Icons.favorite_rounded, size: 12, color: Color(0xFFFF8A8A)),
                                  const SizedBox(width: 3),
                                  Text(
                                    _compact(product.favoritesCount!),
                                    style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700),
                                  ),
                                ],
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (specs.isNotEmpty) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                for (int i = 0; i < specs.length; i++) ...[
                  Expanded(child: _SpecTile(spec: specs[i])),
                  if (i < specs.length - 1) const SizedBox(width: 8),
                ],
              ],
            ),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      product.isDealerListing && product.dealerName != null ? 'Sold by {name}'.trf({'name': product.dealerName}) : 'Price'.tr,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: t.muted, fontSize: 12),
                    ),
                    const SizedBox(height: 2),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        Flexible(
                          child: Text(
                            '${'ETB'.tr} ${formatPrice(price)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: t.ink, fontSize: 20, fontWeight: FontWeight.w800, letterSpacing: -0.6),
                          ),
                        ),
                        if (hasDiscount) ...[
                          const SizedBox(width: 8),
                          Text(
                            formatPrice(product.price),
                            style: TextStyle(color: t.faint, fontSize: 12, decoration: TextDecoration.lineThrough),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(color: t.accent, borderRadius: BorderRadius.circular(16)),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('View'.tr, style: TextStyle(color: t.onAccent, fontSize: 14, fontWeight: FontWeight.w700)),
                    const SizedBox(width: 4),
                    Icon(Icons.arrow_forward_rounded, size: 17, color: t.onAccent),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Spec {
  const _Spec(this.icon, this.label, this.value);
  final IconData icon;
  final String label;
  final String value;
}

class _SpecTile extends StatelessWidget {
  const _SpecTile({required this.spec});

  final _Spec spec;

  @override
  Widget build(BuildContext context) {
    final t = _Tone(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 9, 8, 9),
      decoration: BoxDecoration(color: t.stage, borderRadius: BorderRadius.circular(14)),
      child: Row(
        children: [
          Icon(spec.icon, size: 17, color: t.accent),
          const SizedBox(width: 7),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(spec.label, maxLines: 1, style: TextStyle(color: t.muted, fontSize: 10.5)),
                Text(
                  spec.value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: t.ink, fontSize: 12.5, fontWeight: FontWeight.w700),
                ),
              ],
            ),
          ),
        ],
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
    final t = _Tone(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(32, 40, 32, 40),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 88,
            height: 88,
            decoration: BoxDecoration(color: t.stage, shape: BoxShape.circle),
            child: Icon(Icons.search_off_rounded, size: 38, color: t.faint),
          ),
          const SizedBox(height: 18),
          Text(
            "No EV's found",
            style: TextStyle(color: t.ink, fontSize: 19, fontWeight: FontWeight.w800, letterSpacing: -0.3),
          ),
          const SizedBox(height: 6),
          Text(
            "We couldn't find any electric vehicles matching your search or filters.".tr,
            textAlign: TextAlign.center,
            style: TextStyle(color: t.muted, fontSize: 13.5, height: 1.4),
          ),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: onReset,
            style: FilledButton.styleFrom(
              backgroundColor: t.control,
              foregroundColor: t.onControl,
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            ),
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: Text('Reset all filters'.tr, style: TextStyle(fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }
}

// ── Sort bottom sheet ────────────────────────────────────────────
class _SortSheet extends StatelessWidget {
  const _SortSheet({required this.options, required this.active, required this.onSelect});

  final List<_SortOption> options;
  final _SortOption? active;
  final ValueChanged<_SortOption?> onSelect;

  @override
  Widget build(BuildContext context) {
    final t = _Tone(context);
    return Container(
      decoration: BoxDecoration(
        color: t.card,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: EdgeInsets.fromLTRB(20, 12, 20, 20 + MediaQuery.paddingOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(color: t.line, borderRadius: BorderRadius.circular(2)),
            ),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Text('Sort by'.tr, style: TextStyle(color: t.ink, fontSize: 20, fontWeight: FontWeight.w800)),
              const Spacer(),
              if (active != null)
                TextButton(
                  onPressed: () {
                    Navigator.pop(context);
                    onSelect(null);
                  },
                  style: TextButton.styleFrom(foregroundColor: t.accent),
                  child: Text('Clear'.tr, style: TextStyle(fontWeight: FontWeight.w700)),
                ),
            ],
          ),
          const SizedBox(height: 8),
          for (final o in options)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Material(
                color: identical(o, active) ? t.control : t.stage,
                borderRadius: BorderRadius.circular(16),
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () {
                    Navigator.pop(context);
                    onSelect(o);
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                    child: Row(
                      children: [
                        Icon(o.icon, size: 19, color: identical(o, active) ? t.onControl : t.accent),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            o.label,
                            style: TextStyle(
                              color: identical(o, active) ? t.onControl : t.ink,
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        if (identical(o, active)) Icon(Icons.check_rounded, size: 19, color: t.onControl),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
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

  bool _isPreset(double min, double max) {
    final curMin = double.tryParse(widget.minController.text.trim()) ?? 0;
    final curMax = double.tryParse(widget.maxController.text.trim()) ?? 10000000;
    return curMin == min && curMax == max;
  }

  @override
  void dispose() {
    widget.minController.dispose();
    widget.maxController.dispose();
    super.dispose();
  }

  InputDecoration _field(_Tone t, String label, String hint) => InputDecoration(
        labelText: label,
        hintText: hint,
        prefixText: 'ETB '.tr,
        filled: true,
        fillColor: t.stage,
        labelStyle: TextStyle(color: t.muted),
        floatingLabelStyle: TextStyle(color: t.accent, fontWeight: FontWeight.w700),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: t.accent, width: 1.5),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final t = _Tone(context);
    final presets = <(String, double, double)>[
      ('Under 2M'.tr, 0.0, 2000000.0),
      ('2M – 5M', 2000000.0, 5000000.0),
      ('5M – 8M', 5000000.0, 8000000.0),
      ('Over 8M'.tr, 8000000.0, 10000000.0),
    ];

    return Container(
      decoration: BoxDecoration(
        color: t.card,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: EdgeInsets.fromLTRB(20, 12, 20, MediaQuery.of(context).viewInsets.bottom + 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(color: t.line, borderRadius: BorderRadius.circular(2)),
            ),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Text('Filters'.tr, style: TextStyle(color: t.ink, fontSize: 20, fontWeight: FontWeight.w800)),
              const Spacer(),
              TextButton(
                onPressed: () {
                  Navigator.pop(context);
                  widget.onReset();
                },
                style: TextButton.styleFrom(foregroundColor: t.accent),
                child: Text('Reset'.tr, style: TextStyle(fontWeight: FontWeight.w700)),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text('Price range (ETB)'.tr, style: TextStyle(color: t.muted, fontSize: 13, fontWeight: FontWeight.w600)),
          const SizedBox(height: 10),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            childAspectRatio: 3.6,
            children: [
              for (final pr in presets)
                _PresetChip(
                  label: pr.$1,
                  selected: _isPreset(pr.$2, pr.$3),
                  onTap: () => _setPreset(pr.$2, pr.$3),
                ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: widget.minController,
                  keyboardType: TextInputType.number,
                  onChanged: (_) => setState(() {}),
                  style: TextStyle(color: t.ink, fontWeight: FontWeight.w600),
                  decoration: _field(t, 'Min price'.tr, '0'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: widget.maxController,
                  keyboardType: TextInputType.number,
                  onChanged: (_) => setState(() {}),
                  style: TextStyle(color: t.ink, fontWeight: FontWeight.w600),
                  decoration: _field(t, 'Max price'.tr, 'Any'.tr),
                ),
              ),
            ],
          ),
          const SizedBox(height: 22),
          SizedBox(
            height: 56,
            child: FilledButton(
              onPressed: () {
                final min = double.tryParse(widget.minController.text.trim()) ?? 0;
                final max = double.tryParse(widget.maxController.text.trim()) ?? 10000000;
                Navigator.pop(context);
                widget.onApply(min, max);
              },
              style: FilledButton.styleFrom(
                backgroundColor: t.control,
                foregroundColor: t.onControl,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
              ),
              child: Text('Show results'.tr, style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800)),
            ),
          ),
        ],
      ),
    );
  }
}

class _PresetChip extends StatelessWidget {
  const _PresetChip({required this.label, required this.onTap, this.selected = false});
  final String label;
  final VoidCallback onTap;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final t = _Tone(context);
    return Material(
      color: selected ? t.accent.withValues(alpha: 0.14) : t.stage,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: selected ? t.accent : Colors.transparent, width: 1.5),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Center(
          child: Text(
            label,
            style: TextStyle(
              color: selected ? t.accent : t.ink,
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }
}

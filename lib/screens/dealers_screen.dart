import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gap/gap.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/dealer_model.dart';
import '../providers/home_provider.dart';
import '../utils/force_refresh.dart';
import '../utils/image_url.dart';
import '../widgets/optimized_network_image.dart';
import '../widgets/skeleton_loader.dart';
import '../widgets/verified_by_evtopia_badge.dart';
import 'dealer_profile_screen.dart';
import '../core/i18n/app_strings.dart';

const _green = Color(0xFF2E7D32);
const _emerald = Color(0xFF10B981);
const _gold = Color(0xFFF59E0B);

enum _ShowroomFilter { all, verified, partner }

enum _ShowroomSort { latest, inventory, name }

/// Discovery: browse approved dealer showrooms with modern UI/UX.
class DealersScreen extends ConsumerStatefulWidget {
  const DealersScreen({super.key});

  @override
  ConsumerState<DealersScreen> createState() => _DealersScreenState();
}

class _DealersScreenState extends ConsumerState<DealersScreen> {
  final _searchCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();
  final List<DealerModel> _dealers = [];
  bool _loading = true;
  bool _loadingMore = false;
  final bool _isGridView = true;
  int _page = 1;
  int _lastPage = 1;
  int _total = 0;
  String _search = '';
  _ShowroomFilter _filter = _ShowroomFilter.all;
  _ShowroomSort _sort = _ShowroomSort.latest;
  Timer? _searchDebounce;

  @override
  void initState() {
    super.initState();
    _scrollCtrl.addListener(_onScroll);
    _load(reset: true);
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_loadingMore || _page >= _lastPage) return;
    if (_scrollCtrl.position.pixels > _scrollCtrl.position.maxScrollExtent - 280) {
      _load();
    }
  }

  String? get _sortParam {
    switch (_sort) {
      case _ShowroomSort.inventory:
        return 'inventory';
      case _ShowroomSort.name:
        return 'name';
      case _ShowroomSort.latest:
        return null;
    }
  }

  bool get _hasActiveFilters =>
      _search.isNotEmpty || _filter != _ShowroomFilter.all || _sort != _ShowroomSort.latest;

  List<DealerModel> get _featuredDealers {
    if (_dealers.length <= 2) return const [];
    final featured = _dealers.where((d) => d.isOfficialPartner || d.isVerified).toList();
    if (featured.length >= 2) return featured.take(6).toList();
    return const [];
  }

  Future<void> _load({bool reset = false}) async {
    if (reset) {
      setState(() {
        _loading = true;
        _page = 1;
        _dealers.clear();
      });
    } else {
      setState(() => _loadingMore = true);
    }

    final page = reset ? 1 : _page + 1;
    final res = await ref.read(dealerServiceProvider).getDealers(
          page: page,
          search: _search,
          sort: _sortParam,
          verified: _filter == _ShowroomFilter.verified,
          partner: _filter == _ShowroomFilter.partner,
          forceRefresh: true,
        );

    if (!mounted) return;
    setState(() {
      _page = res.currentPage;
      _lastPage = res.lastPage;
      _total = res.total;
      if (reset) {
        _dealers
          ..clear()
          ..addAll(res.dealers);
      } else {
        _dealers.addAll(res.dealers);
      }
      _loading = false;
      _loadingMore = false;
    });
  }

  Future<void> _refresh() async {
    await ForceRefresh.clearImageCaches();
    await _load(reset: true);
  }

  void _onSearchChanged(String value) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 400), () {
      final trimmed = value.trim();
      if (trimmed == _search) return;
      _search = trimmed;
      _load(reset: true);
    });
  }

  void _setFilter(_ShowroomFilter filter) {
    if (_filter == filter) return;
    setState(() => _filter = filter);
    _load(reset: true);
  }

  void _setSort(_ShowroomSort sort) {
    if (_sort == sort) return;
    setState(() => _sort = sort);
    _load(reset: true);
  }

  void _clearFilters() {
    _searchDebounce?.cancel();
    _searchCtrl.clear();
    setState(() {
      _search = '';
      _filter = _ShowroomFilter.all;
      _sort = _ShowroomSort.latest;
    });
    _load(reset: true);
  }

  Future<void> _openFilters() async {
    final result = await showModalBottomSheet<_SheetResult>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (context) => _FilterSortSheet(
        filter: _filter,
        sort: _sort,
        hasActiveFilters: _hasActiveFilters,
      ),
    );
    if (result == null || !mounted) return;
    if (result.clear) {
      _clearFilters();
      return;
    }
    if (result.filter != null) _setFilter(result.filter!);
    if (result.sort != null) _setSort(result.sort!);
  }

  String _sortLabel(_ShowroomSort sort) {
    switch (sort) {
      case _ShowroomSort.latest:
        return 'Latest'.tr;
      case _ShowroomSort.inventory:
        return 'Most vehicles'.tr;
      case _ShowroomSort.name:
        return 'Name A–Z'.tr;
    }
  }

  void _openDealer(DealerModel dealer) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => DealerProfileScreen(slug: dealer.slug)),
    );
  }

  Future<void> _callPhone(String? phone) async {
    if (phone == null || phone.isEmpty) return;
    final uri = Uri(scheme: 'tel', path: phone);
    if (await canLaunchUrl(uri)) await launchUrl(uri);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final topPad = MediaQuery.paddingOf(context).top;

    return Scaffold(
      backgroundColor: cs.surface,
      body: Column(
        children: [
          // Glassmorphic App Bar
          ClipRect(
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
              child: Container(
                decoration: BoxDecoration(
                  color: cs.surface.withValues(alpha: 0.90),
                  border: Border(
                    bottom: BorderSide(color: cs.outlineVariant.withValues(alpha: 0.25)),
                  ),
                ),
                padding: EdgeInsets.fromLTRB(12, topPad + 4, 12, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        if (Navigator.canPop(context))
                          IconButton(
                            icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
                            onPressed: () => Navigator.of(context).maybePop(),
                          )
                        else
                          const SizedBox(width: 4),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Digital Showroom'.tr,
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w900,
                                  fontSize: 18,
                                  letterSpacing: -0.3,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
                          tooltip: 'Refresh'.tr,
                          onPressed: _loading ? null : _refresh,
                          icon: const Icon(Icons.refresh_rounded),
                        ),
                      ],
                    ),
                    const Gap(10),
                    // Search Field
                    TextField(
                      controller: _searchCtrl,
                      textInputAction: TextInputAction.search,
                      onChanged: (v) {
                        setState(() {});
                        _onSearchChanged(v);
                      },
                      decoration: InputDecoration(
                        hintText: 'Search showroom name or city…'.tr,
                        prefixIcon: const Icon(Icons.search_rounded, size: 20),
                        suffixIcon: _searchCtrl.text.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.close_rounded, size: 18),
                                onPressed: () {
                                  _searchCtrl.clear();
                                  _onSearchChanged('');
                                },
                              )
                            : null,
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(vertical: 11),
                        filled: true,
                        fillColor: cs.surfaceContainerHighest.withValues(alpha: 0.60),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                    const Gap(10),
                    // Quick Filter Chips
                    SizedBox(
                      height: 36,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        children: [
                          _QuickChip(
                            label: 'All'.tr,
                            selected: _filter == _ShowroomFilter.all,
                            onTap: () => _setFilter(_ShowroomFilter.all),
                          ),
                          const Gap(8),
                          _QuickChip(
                            label: 'Verified Only'.tr,
                            icon: Icons.verified_rounded,
                            iconColor: _emerald,
                            selected: _filter == _ShowroomFilter.verified,
                            onTap: () => _setFilter(_ShowroomFilter.verified),
                          ),
                          const Gap(8),
                          _QuickChip(
                            label: 'Official Partners'.tr,
                            icon: Icons.workspace_premium_rounded,
                            iconColor: _gold,
                            selected: _filter == _ShowroomFilter.partner,
                            onTap: () => _setFilter(_ShowroomFilter.partner),
                          ),
                          const Gap(8),
                          _QuickChip(
                            label: _sortLabel(_sort),
                            selected: false,
                            icon: Icons.sort_rounded,
                            onTap: _openFilters,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          // Main Body Content
          Expanded(
            child: _loading
                ? (_isGridView ? const _DealerGridSkeleton() : const _DealerListSkeleton())
                : _dealers.isEmpty
                    ? _EmptyState(
                        hasActiveFilters: _hasActiveFilters,
                        onClear: _clearFilters,
                      )
                    : RefreshIndicator(
                        color: _green,
                        onRefresh: _refresh,
                        child: CustomScrollView(
                          controller: _scrollCtrl,
                          physics: const AlwaysScrollableScrollPhysics(),
                          slivers: [
                            // Featured Partners Spotlight Carousel (when no search query)
                            if (_search.isEmpty &&
                                _filter == _ShowroomFilter.all &&
                                _featuredDealers.isNotEmpty)
                              SliverToBoxAdapter(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Padding(
                                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                                      child: Row(
                                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                        children: [
                                          Row(
                                            children: [
                                              const Icon(Icons.star_rounded, size: 18, color: _gold),
                                              const Gap(6),
                                              Text(
                                                'Featured Showrooms'.tr,
                                                style: theme.textTheme.titleMedium?.copyWith(
                                                  fontWeight: FontWeight.w800,
                                                  letterSpacing: -0.3,
                                                ),
                                              ),
                                            ],
                                          ),
                                          Text(
                                            'Top rated'.tr,
                                            style: theme.textTheme.labelSmall?.copyWith(
                                              color: cs.onSurfaceVariant,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    SizedBox(
                                      height: 185,
                                      child: ListView.separated(
                                        scrollDirection: Axis.horizontal,
                                        padding: const EdgeInsets.symmetric(horizontal: 16),
                                        itemCount: _featuredDealers.length,
                                        separatorBuilder: (_, __) => const Gap(12),
                                        itemBuilder: (context, idx) {
                                          final dealer = _featuredDealers[idx];
                                          return _FeaturedDealerCard(
                                            dealer: dealer,
                                            onTap: () => _openDealer(dealer),
                                          );
                                        },
                                      ),
                                    ),
                                    const Gap(12),
                                  ],
                                ),
                              ),

                            // Results Header & Count
                            SliverToBoxAdapter(
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
                                child: Text(
                                  _search.isEmpty
                                      ? 'All Showrooms ({n} of {total})'.trf({'n': _dealers.length, 'total': _total})
                                      : (_total == 1 ? '{n} showroom found for "{q}"' : '{n} showrooms found for "{q}"').trf({'n': _total, 'q': _search.trim()}),
                                  style: theme.textTheme.labelMedium?.copyWith(
                                    color: cs.onSurfaceVariant,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),

                            // Main Showrooms List/Grid
                            if (_isGridView)
                              SliverPadding(
                                padding: const EdgeInsets.symmetric(horizontal: 16),
                                sliver: SliverGrid(
                                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                                    crossAxisCount: 2,
                                    mainAxisSpacing: 12,
                                    crossAxisSpacing: 12,
                                    // Fixed height, not a width ratio: on narrow phones (and with the
                                    // taller Amharic font) a ratio left too little room for the text.
                                    mainAxisExtent: 212,
                                  ),
                                  delegate: SliverChildBuilderDelegate(
                                    (context, index) {
                                      final dealer = _dealers[index];
                                      return _DealerGridCard(
                                        dealer: dealer,
                                        onTap: () => _openDealer(dealer),
                                        onCall: dealer.contactPhone != null && dealer.contactPhone!.isNotEmpty
                                            ? () => _callPhone(dealer.contactPhone)
                                            : null,
                                      );
                                    },
                                    childCount: _dealers.length,
                                  ),
                                ),
                              )
                            else
                              SliverPadding(
                                padding: const EdgeInsets.symmetric(horizontal: 16),
                                sliver: SliverList(
                                  delegate: SliverChildBuilderDelegate(
                                    (context, index) {
                                      final dealer = _dealers[index];
                                      return Padding(
                                        padding: const EdgeInsets.only(bottom: 10),
                                        child: _DealerListCard(
                                          dealer: dealer,
                                          onTap: () => _openDealer(dealer),
                                          onCall: dealer.contactPhone != null && dealer.contactPhone!.isNotEmpty
                                              ? () => _callPhone(dealer.contactPhone)
                                              : null,
                                        ),
                                      );
                                    },
                                    childCount: _dealers.length,
                                  ),
                                ),
                              ),

                            // Loading More Indicator
                            if (_loadingMore)
                              const SliverToBoxAdapter(
                                child: Padding(
                                  padding: EdgeInsets.symmetric(vertical: 20),
                                  child: Center(
                                    child: CircularProgressIndicator(strokeWidth: 2.5),
                                  ),
                                ),
                              )
                            else
                              const SliverToBoxAdapter(child: SizedBox(height: 32)),
                          ],
                        ),
                      ),
          ),
        ],
      ),
    );
  }

  static String showroomPlural(int count) => count == 1 ? 'showroom' : 'showrooms';
}

/// Horizontal spotlight card for Featured / Official partner showrooms.
class _FeaturedDealerCard extends StatelessWidget {
  const _FeaturedDealerCard({required this.dealer, required this.onTap});

  final DealerModel dealer;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final cover = imageUrl(dealer.cover);
    final logo = imageUrl(dealer.logo);

    return Material(
      color: cs.surfaceContainerLow,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      elevation: 2,
      shadowColor: Colors.black.withValues(alpha: 0.08),
      child: InkWell(
        onTap: onTap,
        child: Container(
          width: 220,
          decoration: BoxDecoration(
            border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.3)),
            borderRadius: BorderRadius.circular(18),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Cover photo header
              SizedBox(
                height: 90,
                width: double.infinity,
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: cover.isNotEmpty
                          ? OptimizedNetworkImage(
                              url: cover,
                              fit: BoxFit.cover,
                              cacheWidth: 320,
                            )
                          : Container(
                              decoration: const BoxDecoration(
                                gradient: LinearGradient(
                                  colors: [Color(0xFF1E3A8A), Color(0xFF3B82F6)],
                                ),
                              ),
                            ),
                    ),
                    Positioned.fill(
                      child: Container(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Colors.black.withValues(alpha: 0.2),
                              Colors.black.withValues(alpha: 0.6),
                            ],
                          ),
                        ),
                      ),
                    ),
                    // Badges overlay
                    Positioned(
                      top: 8,
                      right: 8,
                      child: dealer.isOfficialPartner
                          ? Container(
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                              decoration: BoxDecoration(
                                color: _gold,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                'PARTNER'.tr,
                                style: TextStyle(
                                  color: Colors.black,
                                  fontWeight: FontWeight.w900,
                                  fontSize: 8.5,
                                  letterSpacing: 0.5,
                                ),
                              ),
                            )
                          : (dealer.isVerified
                              ? const VerifiedByEvtopiaBadge(compact: true)
                              : const SizedBox.shrink()),
                    ),
                    // Overlapping Avatar
                    Positioned(
                      bottom: 8,
                      left: 10,
                      child: Container(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 2),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.3),
                              blurRadius: 4,
                            ),
                          ],
                        ),
                        child: CircleAvatar(
                          radius: 20,
                          backgroundColor: cs.surfaceContainerHighest,
                          child: logo.isNotEmpty
                              ? ClipOval(
                                  child: OptimizedNetworkImage(
                                    url: logo,
                                    width: 40,
                                    height: 40,
                                    fit: BoxFit.cover,
                                    cacheWidth: 80,
                                  ),
                                )
                              : Text(
                                  dealer.name.isNotEmpty ? dealer.name[0].toUpperCase() : '?',
                                  style: const TextStyle(fontWeight: FontWeight.w900, color: _green),
                                ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // Content info
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              dealer.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w800,
                                fontSize: 13,
                              ),
                            ),
                          ),
                          if (dealer.isVerified)
                            const Icon(Icons.verified_rounded, size: 14, color: _emerald),
                        ],
                      ),
                      const Gap(2),
                      Text(
                        dealer.location ?? 'Electric Vehicles Dealer'.tr,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: cs.onSurfaceVariant,
                          fontSize: 11,
                        ),
                      ),
                      const Spacer(),
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                            decoration: BoxDecoration(
                              color: _green.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              '{n} Vehicles'.trf({'n': dealer.carsAvailable}),
                              style: const TextStyle(
                                color: _green,
                                fontWeight: FontWeight.w700,
                                fontSize: 10,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Modern 2-column Grid Card UI component for Showrooms.
class _DealerGridCard extends StatelessWidget {
  const _DealerGridCard({
    required this.dealer,
    required this.onTap,
    this.onCall,
  });

  final DealerModel dealer;
  final VoidCallback onTap;
  final VoidCallback? onCall;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final cover = imageUrl(dealer.cover);
    final logo = imageUrl(dealer.logo);

    return Material(
      color: cs.surfaceContainerLow,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      elevation: isDark ? 0 : 1,
      shadowColor: Colors.black.withValues(alpha: 0.06),
      child: InkWell(
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            border: Border.all(color: cs.outlineVariant.withValues(alpha: isDark ? 0.3 : 0.18)),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Top Cover / Header Image Section
              SizedBox(
                height: 105,
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: cover.isNotEmpty
                          ? OptimizedNetworkImage(
                              url: cover,
                              fit: BoxFit.cover,
                              cacheWidth: 320,
                              errorBuilder: (_, __, ___) => Container(
                                color: _green.withValues(alpha: 0.12),
                                child: const Icon(Icons.storefront_rounded, color: _green, size: 36),
                              ),
                            )
                          : Container(
                              decoration: const BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                  colors: [
                                    Color(0xFF1E293B),
                                    Color(0xFF0F172A),
                                  ],
                                ),
                              ),
                              child: Center(
                                child: Icon(
                                  Icons.storefront_rounded,
                                  color: Colors.white.withValues(alpha: 0.25),
                                  size: 42,
                                ),
                              ),
                            ),
                    ),
                    // Gradient shadow overlay
                    Positioned.fill(
                      child: Container(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Colors.black.withValues(alpha: 0.15),
                              Colors.black.withValues(alpha: 0.65),
                            ],
                          ),
                        ),
                      ),
                    ),
                    // Top badges
                    Positioned(
                      top: 8,
                      right: 8,
                      child: dealer.isOfficialPartner
                          ? Container(
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                              decoration: BoxDecoration(
                                color: _gold,
                                borderRadius: BorderRadius.circular(12),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.2),
                                    blurRadius: 4,
                                  ),
                                ],
                              ),
                              child: Text(
                                'PARTNER'.tr,
                                style: TextStyle(
                                  color: Colors.black,
                                  fontWeight: FontWeight.w900,
                                  fontSize: 8.5,
                                  letterSpacing: 0.4,
                                ),
                              ),
                            )
                          : (dealer.isVerified
                              ? const VerifiedByEvtopiaBadge(compact: true)
                              : const SizedBox.shrink()),
                    ),
                    // Overlapping circular logo avatar
                    Positioned(
                      bottom: 8,
                      left: 10,
                      child: Container(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(color: cs.surface, width: 2.5),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.25),
                              blurRadius: 6,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: CircleAvatar(
                          radius: 21,
                          backgroundColor: cs.surfaceContainerHighest,
                          child: logo.isNotEmpty
                              ? ClipOval(
                                  child: OptimizedNetworkImage(
                                    url: logo,
                                    width: 42,
                                    height: 42,
                                    fit: BoxFit.cover,
                                    cacheWidth: 96,
                                  ),
                                )
                              : Text(
                                  dealer.name.isNotEmpty ? dealer.name[0].toUpperCase() : '?',
                                  style: const TextStyle(
                                    color: _green,
                                    fontWeight: FontWeight.w900,
                                    fontSize: 16,
                                  ),
                                ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // Card Body Info
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              dealer.name,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.2,
                                fontSize: 13.5,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (dealer.isVerified)
                            const Padding(
                              padding: EdgeInsets.only(left: 4),
                              child: Icon(Icons.verified_rounded, size: 15, color: _emerald),
                            ),
                        ],
                      ),
                      const Gap(3),
                      Row(
                        children: [
                          Icon(
                            Icons.location_on_outlined,
                            size: 13,
                            color: cs.onSurfaceVariant.withValues(alpha: 0.8),
                          ),
                          const Gap(3),
                          Expanded(
                            child: Text(
                              dealer.location != null && dealer.location!.isNotEmpty
                                  ? dealer.location!
                                  : 'EV Showroom'.tr,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: cs.onSurfaceVariant,
                                fontSize: 11,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                      const Gap(6),
                      const Spacer(),
                      // Inventory badge chip & Call button
                      Row(
                        children: [
                          Expanded(
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: _green.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(Icons.electric_car_rounded, size: 13, color: _green),
                                  const Gap(4),
                                  Expanded(
                                    child: Text(
                                      '{n} EVs in stock'.trf({'n': dealer.carsAvailable}),
                                      style: theme.textTheme.labelSmall?.copyWith(
                                        color: _green,
                                        fontWeight: FontWeight.w800,
                                        fontSize: 10,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          if (onCall != null) ...[
                            const Gap(6),
                            InkWell(
                              onTap: onCall,
                              borderRadius: BorderRadius.circular(8),
                              child: Container(
                                padding: const EdgeInsets.all(5),
                                decoration: BoxDecoration(
                                  color: cs.surfaceContainerHighest,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: const Icon(Icons.phone_rounded, size: 14, color: _green),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Upgraded Horizontal List Card UI component.
class _DealerListCard extends StatelessWidget {
  const _DealerListCard({
    required this.dealer,
    required this.onTap,
    this.onCall,
  });

  final DealerModel dealer;
  final VoidCallback onTap;
  final VoidCallback? onCall;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final cover = imageUrl(dealer.cover);
    final logo = imageUrl(dealer.logo);
    final thumb = logo.isNotEmpty ? logo : cover;

    return Material(
      color: cs.surfaceContainerLow,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      elevation: isDark ? 0 : 1,
      shadowColor: Colors.black.withValues(alpha: 0.05),
      child: InkWell(
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            border: Border.all(color: cs.outlineVariant.withValues(alpha: isDark ? 0.3 : 0.18)),
            borderRadius: BorderRadius.circular(18),
          ),
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              // Showroom Thumbnail image / Avatar container
              Stack(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: SizedBox(
                      width: 72,
                      height: 72,
                      child: thumb.isEmpty
                          ? ColoredBox(
                              color: _green.withValues(alpha: 0.12),
                              child: Center(
                                child: Text(
                                  dealer.name.isNotEmpty ? dealer.name[0].toUpperCase() : '?',
                                  style: const TextStyle(
                                    color: _green,
                                    fontWeight: FontWeight.w900,
                                    fontSize: 26,
                                  ),
                                ),
                              ),
                            )
                          : OptimizedNetworkImage(
                              url: thumb,
                              cacheWidth: 160,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => ColoredBox(
                                color: _green.withValues(alpha: 0.12),
                                child: const Icon(Icons.storefront_rounded, color: _green, size: 28),
                              ),
                            ),
                    ),
                  ),
                  if (dealer.isVerified)
                    const Positioned(
                      bottom: 4,
                      right: 4,
                      child: Icon(
                        Icons.verified_rounded,
                        size: 16,
                        color: _emerald,
                      ),
                    ),
                ],
              ),
              const Gap(14),

              // Title and Meta Info
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            dealer.name,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.2,
                              fontSize: 14,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (dealer.isOfficialPartner)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: _gold.withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              'PARTNER'.tr,
                              style: TextStyle(
                                color: _gold,
                                fontWeight: FontWeight.w900,
                                fontSize: 9,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const Gap(4),
                    Row(
                      children: [
                        Icon(
                          Icons.location_on_outlined,
                          size: 13,
                          color: cs.onSurfaceVariant.withValues(alpha: 0.8),
                        ),
                        const Gap(3),
                        Expanded(
                          child: Text(
                            dealer.location != null && dealer.location!.isNotEmpty
                                ? dealer.location!
                                : 'Electric Vehicle Showroom'.tr,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: cs.onSurfaceVariant,
                              fontSize: 12,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                    const Gap(6),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: _green.withValues(alpha: 0.10),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            '{n} vehicles in stock'.trf({'n': dealer.carsAvailable}),
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: _green,
                              fontWeight: FontWeight.w700,
                              fontSize: 10.5,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              const Gap(8),
              // Call action button or Chevron
              if (onCall != null)
                IconButton(
                  onPressed: onCall,
                  icon: const Icon(Icons.phone_rounded, color: _green, size: 20),
                  tooltip: 'Call showroom'.tr,
                )
              else
                Icon(
                  Icons.chevron_right_rounded,
                  color: cs.onSurfaceVariant.withValues(alpha: 0.6),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Quick filter pill button component.
class _QuickChip extends StatelessWidget {
  const _QuickChip({
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
    this.iconColor,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Material(
      color: selected ? _green : cs.surfaceContainerHighest.withValues(alpha: 0.75),
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(
                  icon,
                  size: 14,
                  color: selected ? Colors.white : (iconColor ?? cs.onSurfaceVariant),
                ),
                const Gap(5),
              ],
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: selected ? Colors.white : cs.onSurface,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Grid Skeleton loader widget.
class _DealerGridSkeleton extends StatelessWidget {
  const _DealerGridSkeleton();

  @override
  Widget build(BuildContext context) {
    return Shimmer(
      child: GridView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: 6,
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          mainAxisExtent: 212,
        ),
        itemBuilder: (_, __) => Container(
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SkeletonBox(width: double.infinity, height: 105, borderRadius: BorderRadius.circular(20)),
              const Gap(12),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 10),
                child: SkeletonBox(width: 110, height: 14),
              ),
              const Gap(8),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 10),
                child: SkeletonBox(width: 80, height: 12),
              ),
              const Gap(10),
              const Padding(
                padding: EdgeInsets.fromLTRB(10, 0, 10, 10),
                child: SkeletonBox(width: double.infinity, height: 22, borderRadius: BorderRadius.all(Radius.circular(6))),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// List Skeleton loader widget.
class _DealerListSkeleton extends StatelessWidget {
  const _DealerListSkeleton();

  @override
  Widget build(BuildContext context) {
    return Shimmer(
      child: ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: 8,
        separatorBuilder: (_, __) => const Gap(10),
        itemBuilder: (_, __) => Container(
          height: 96,
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(18),
          ),
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              SkeletonBox(width: 72, height: 72, borderRadius: BorderRadius.circular(14)),
              const Gap(14),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    SkeletonBox(width: 140, height: 15),
                    Gap(8),
                    SkeletonBox(width: 180, height: 12),
                    Gap(8),
                    SkeletonBox(width: 100, height: 12),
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

/// Friendly empty state component when no showrooms match query/filter.
class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.hasActiveFilters, required this.onClear});

  final bool hasActiveFilters;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: cs.surfaceContainerHighest.withValues(alpha: 0.5),
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.storefront_outlined, size: 48, color: cs.onSurfaceVariant.withValues(alpha: 0.6)),
            ),
            const Gap(16),
            Text(
              'No showrooms found'.tr,
              style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
            ),
            const Gap(8),
            Text(
              hasActiveFilters
                  ? 'We couldn\'t find any EV showrooms matching your active search or filters.'.tr
                  : 'New electric vehicle showrooms will appear here soon.'.tr,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant),
            ),
            if (hasActiveFilters) ...[
              const Gap(20),
              FilledButton.icon(
                onPressed: onClear,
                style: FilledButton.styleFrom(
                  backgroundColor: _green,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                ),
                icon: const Icon(Icons.filter_alt_off_rounded, size: 18),
                label: Text('Clear all filters'.tr),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _SheetResult {
  const _SheetResult({this.filter, this.sort, this.clear = false});

  final _ShowroomFilter? filter;
  final _ShowroomSort? sort;
  final bool clear;
}

/// Redesigned Bottom sheet modal for Filter & Sort options.
class _FilterSortSheet extends StatefulWidget {
  const _FilterSortSheet({
    required this.filter,
    required this.sort,
    required this.hasActiveFilters,
  });

  final _ShowroomFilter filter;
  final _ShowroomSort sort;
  final bool hasActiveFilters;

  @override
  State<_FilterSortSheet> createState() => _FilterSortSheetState();
}

class _FilterSortSheetState extends State<_FilterSortSheet> {
  late _ShowroomFilter _filter;
  late _ShowroomSort _sort;

  @override
  void initState() {
    super.initState();
    _filter = widget.filter;
    _sort = widget.sort;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Text(
                    'Filter & Sort Showrooms'.tr,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w900,
                      letterSpacing: -0.3,
                    ),
                  ),
                  const Spacer(),
                  if (widget.hasActiveFilters)
                    TextButton(
                      onPressed: () => Navigator.pop(context, const _SheetResult(clear: true)),
                      child: Text('Reset'.tr, style: TextStyle(color: Colors.redAccent)),
                    ),
                ],
              ),
              const Gap(16),
              Text('Showroom Type'.tr, style: theme.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w800)),
              const Gap(10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final f in _ShowroomFilter.values)
                    ChoiceChip(
                      label: Text(_filterName(f)),
                      selected: _filter == f,
                      selectedColor: _green.withValues(alpha: 0.2),
                      labelStyle: TextStyle(
                        color: _filter == f ? _green : cs.onSurface,
                        fontWeight: _filter == f ? FontWeight.w800 : FontWeight.w500,
                      ),
                      onSelected: (_) => setState(() => _filter = f),
                    ),
                ],
              ),
              const Gap(20),
              Text('Sort By'.tr, style: theme.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w800)),
              const Gap(8),
              for (final s in _ShowroomSort.values)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    _sort == s ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                    color: _sort == s ? _green : cs.onSurfaceVariant,
                  ),
                  title: Text(
                    _sortName(s),
                    style: TextStyle(
                      fontWeight: _sort == s ? FontWeight.w700 : FontWeight.w400,
                      color: _sort == s ? cs.onSurface : cs.onSurfaceVariant,
                    ),
                  ),
                  onTap: () => setState(() => _sort = s),
                ),
              const Gap(16),
              FilledButton(
                onPressed: () => Navigator.pop(
                  context,
                  _SheetResult(filter: _filter, sort: _sort),
                ),
                style: FilledButton.styleFrom(
                  backgroundColor: _green,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                child: Text('Apply Filters'.tr, style: TextStyle(fontWeight: FontWeight.w800)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _filterName(_ShowroomFilter f) {
    switch (f) {
      case _ShowroomFilter.all:
        return 'All Showrooms'.tr;
      case _ShowroomFilter.verified:
        return 'Verified Only'.tr;
      case _ShowroomFilter.partner:
        return 'Official Partners'.tr;
    }
  }

  String _sortName(_ShowroomSort s) {
    switch (s) {
      case _ShowroomSort.latest:
        return 'Latest Listed'.tr;
      case _ShowroomSort.inventory:
        return 'Most Vehicles in Stock'.tr;
      case _ShowroomSort.name:
        return 'Name A–Z'.tr;
    }
  }
}

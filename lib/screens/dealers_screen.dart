import 'dart:ui';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gap/gap.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/dealer_model.dart';
import '../providers/home_provider.dart';
import '../utils/force_refresh.dart';
import '../utils/image_url.dart';
import '../widgets/optimized_network_image.dart';
import '../widgets/skeleton_loader.dart';
import 'dealer_profile_screen.dart';
import '../core/i18n/app_strings.dart';

const _green = Color(0xFF2E7D32);
const _emerald = Color(0xFF10B981);
const _gold = Color(0xFFF59E0B);

enum _ShowroomFilter { all, verified, partner }

enum _ShowroomSort { latest, inventory, name }

/// Digital Showroom: browse approved EV showrooms.
///
/// Dark brand header with search (like Ecosystem Apps and the Knowledge Hub),
/// filter pills, a featured carousel and full-width showroom cards.
class DealersScreen extends ConsumerStatefulWidget {
  const DealersScreen({super.key});

  @override
  ConsumerState<DealersScreen> createState() => _DealersScreenState();
}

class _DealersScreenState extends ConsumerState<DealersScreen> {
  final _searchCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();
  final _searchFocus = FocusNode();
  final _listKey = GlobalKey();

  /// True once the big header has scrolled away: shows the compact top bar.
  bool _compact = false;
  final List<DealerModel> _dealers = [];
  bool _loading = true;
  bool _loadingMore = false;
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
    _searchFocus.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _onScroll() {
    final compact = _scrollCtrl.offset > 330;
    if (compact != _compact) setState(() => _compact = compact);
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

  /// Back to the top and into the search box (from the compact bar).
  Future<void> _jumpToSearch() async {
    HapticFeedback.selectionClick();
    await _scrollCtrl.animateTo(0, duration: const Duration(milliseconds: 380), curve: Curves.easeOutCubic);
    if (mounted) _searchFocus.requestFocus();
  }

  bool _hasMap(DealerModel d) =>
      (d.latitude != null && d.longitude != null) || (d.location ?? '').trim().isNotEmpty;

  Future<void> _openMaps(DealerModel d) async {
    HapticFeedback.selectionClick();
    final query = d.latitude != null && d.longitude != null
        ? '${d.latitude},${d.longitude}'
        : Uri.encodeComponent((d.location ?? '').trim());
    final uri = Uri.parse('https://www.google.com/maps/search/?api=1&query=$query');
    if (await canLaunchUrl(uri)) await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Future<void> _callPhone(String? phone) async {
    if (phone == null || phone.isEmpty) return;
    final uri = Uri(scheme: 'tel', path: phone);
    if (await canLaunchUrl(uri)) await launchUrl(uri);
  }

  /// Scrolls down to the "All showrooms" list (hero "Explore" button).
  void _scrollToList() {
    HapticFeedback.selectionClick();
    final ctx = _listKey.currentContext;
    if (ctx != null) {
      Scrollable.ensureVisible(ctx, duration: const Duration(milliseconds: 450), curve: Curves.easeOutCubic, alignment: 0.08);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = _Tone(context);
    final bottom = MediaQuery.paddingOf(context).bottom;
    final showFeatured = !_loading && _search.isEmpty && _filter == _ShowroomFilter.all && _featuredDealers.isNotEmpty;

    final List<Widget> content;
    if (_loading) {
      content = const [SliverToBoxAdapter(child: _ShowroomSkeleton())];
    } else if (_dealers.isEmpty) {
      content = [
        SliverFillRemaining(
          hasScrollBody: false,
          child: _EmptyState(hasActiveFilters: _hasActiveFilters, onClear: _clearFilters),
        ),
      ];
    } else {
      content = [
        if (showFeatured) ...[
          SliverToBoxAdapter(
            child: _SectionTitle(title: 'Featured Showrooms'.tr, count: _featuredDealers.length),
          ),
          SliverToBoxAdapter(
            child: SizedBox(
              height: 288,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                clipBehavior: Clip.none,
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                itemCount: _featuredDealers.length,
                separatorBuilder: (_, __) => const Gap(14),
                itemBuilder: (context, i) {
                  final dealer = _featuredDealers[i];
                  return _FeaturedDealerCard(dealer: dealer, onTap: () => _openDealer(dealer))
                      .animate()
                      .fadeIn(duration: 320.ms, delay: (i * 70).ms)
                      .slideX(begin: 0.08, end: 0, duration: 320.ms, delay: (i * 70).ms, curve: Curves.easeOutCubic);
                },
              ),
            ),
          ),
        ],
        SliverToBoxAdapter(
          child: KeyedSubtree(
            key: _listKey,
            child: _SectionTitle(
              title: _search.isEmpty
                  ? 'All Showrooms'.tr
                  : (_total == 1 ? '{n} showroom found for "{q}"' : '{n} showrooms found for "{q}"')
                      .trf({'n': _total, 'q': _search.trim()}),
              count: _search.isEmpty && _total > 0 ? _total : null,
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          sliver: SliverList(
            delegate: SliverChildBuilderDelegate(
              (context, index) {
                final dealer = _dealers[index];
                final phone = dealer.contactPhone;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: _ShowroomCard(
                    dealer: dealer,
                    onTap: () => _openDealer(dealer),
                    onCall: phone != null && phone.isNotEmpty
                        ? () {
                            HapticFeedback.selectionClick();
                            _callPhone(phone);
                          }
                        : null,
                    onDirections: _hasMap(dealer) ? () => _openMaps(dealer) : null,
                  ),
                )
                    .animate(key: ValueKey('dealer-${dealer.id}'))
                    .fadeIn(duration: 320.ms, delay: ((index % 8) * 55).ms)
                    .slideY(begin: 0.06, end: 0, duration: 320.ms, delay: ((index % 8) * 55).ms, curve: Curves.easeOutCubic);
              },
              childCount: _dealers.length,
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: _loadingMore
              ? Padding(
                  padding: const EdgeInsets.symmetric(vertical: 18),
                  child: Center(child: CircularProgressIndicator(strokeWidth: 2.5, color: t.accent)),
                )
              : SizedBox(height: 24 + bottom),
        ),
      ];
    }

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: t.isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: t.bg,
        body: Stack(
          children: [
            // Soft green glow behind the top of the page.
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: 420,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [t.glow, t.bg.withValues(alpha: 0)],
                    ),
                  ),
                ),
              ),
            ),
            RefreshIndicator(
              color: t.accent,
              edgeOffset: MediaQuery.paddingOf(context).top,
              onRefresh: _refresh,
              child: CustomScrollView(
                controller: _scrollCtrl,
                physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
                slivers: [
                  SliverToBoxAdapter(child: _TopBar(total: _loading ? null : _total, onFilters: _openFilters)),
                  SliverToBoxAdapter(
                    child: _HeroCard(
                      onExplore: _scrollToList,
                      onPartners: () {
                        HapticFeedback.selectionClick();
                        _setFilter(_ShowroomFilter.partner);
                        _scrollToList();
                      },
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
                      child: _SearchField(
                        controller: _searchCtrl,
                        focusNode: _searchFocus,
                        onChanged: (v) {
                          setState(() {});
                          _onSearchChanged(v);
                        },
                        onClear: () {
                          _searchCtrl.clear();
                          setState(() {});
                          _onSearchChanged('');
                        },
                        onFilters: _openFilters,
                        filtersActive: _sort != _ShowroomSort.latest,
                      ),
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: SizedBox(
                      height: 72,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
                        children: [
                          _QuickChip(
                            label: 'All'.tr,
                            icon: Icons.grid_view_rounded,
                            selected: _filter == _ShowroomFilter.all,
                            onTap: () => _setFilter(_ShowroomFilter.all),
                          ),
                          const Gap(10),
                          _QuickChip(
                            label: 'Verified Only'.tr,
                            icon: Icons.verified_rounded,
                            selected: _filter == _ShowroomFilter.verified,
                            onTap: () => _setFilter(_ShowroomFilter.verified),
                          ),
                          const Gap(10),
                          _QuickChip(
                            label: 'Official Partners'.tr,
                            icon: Icons.workspace_premium_rounded,
                            selected: _filter == _ShowroomFilter.partner,
                            onTap: () => _setFilter(_ShowroomFilter.partner),
                          ),
                          const Gap(10),
                          _QuickChip(
                            label: _sortLabel(_sort),
                            icon: Icons.swap_vert_rounded,
                            selected: false,
                            onTap: _openFilters,
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (_hasActiveFilters && !_loading)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(24, 6, 14, 0),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                (_total == 1 ? '{n} result' : '{n} results').trf({'n': _total}),
                                style: TextStyle(color: t.muted, fontSize: 13, fontWeight: FontWeight.w600),
                              ),
                            ),
                            TextButton.icon(
                              onPressed: () {
                                HapticFeedback.selectionClick();
                                _clearFilters();
                              },
                              style: TextButton.styleFrom(foregroundColor: t.text, visualDensity: VisualDensity.compact),
                              icon: const Icon(Icons.close_rounded, size: 16),
                              label: Text('Clear all'.tr, style: const TextStyle(fontWeight: FontWeight.w800)),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ...content,
                ],
              ),
            ),
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: IgnorePointer(
                ignoring: !_compact,
                child: AnimatedSlide(
                  offset: _compact ? Offset.zero : const Offset(0, -1),
                  duration: const Duration(milliseconds: 240),
                  curve: Curves.easeOutCubic,
                  child: AnimatedOpacity(
                    opacity: _compact ? 1 : 0,
                    duration: const Duration(milliseconds: 200),
                    child: _CompactBar(
                      total: _loading ? null : _total,
                      onSearch: _jumpToSearch,
                      onFilters: _openFilters,
                    ),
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

/// Slim bar that slides in once the top of the page scrolls away.
class _CompactBar extends StatelessWidget {
  const _CompactBar({required this.total, required this.onSearch, required this.onFilters});

  final int? total;
  final VoidCallback onSearch;
  final VoidCallback onFilters;

  @override
  Widget build(BuildContext context) {
    final t = _Tone(context);
    final top = MediaQuery.paddingOf(context).top;
    return Container(
      padding: EdgeInsets.fromLTRB(16, top + 8, 16, 10),
      decoration: BoxDecoration(
        color: t.card,
        border: Border(bottom: BorderSide(color: t.line)),
        boxShadow: t.shadow,
      ),
      child: Row(
        children: [
          if (Navigator.canPop(context)) ...[
            _CircleButton(icon: Icons.arrow_back_rounded, onTap: () => Navigator.of(context).maybePop(), tooltip: 'Back'.tr),
            const Gap(12),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Digital Showroom'.tr,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: t.text, fontSize: 17, fontWeight: FontWeight.w800, letterSpacing: -0.3),
                ),
                if (total != null && total! > 0)
                  Text(
                    (total == 1 ? '{n} showroom' : '{n} showrooms').trf({'n': total}),
                    style: TextStyle(color: t.muted, fontSize: 12),
                  ),
              ],
            ),
          ),
          _CircleButton(icon: Icons.search_rounded, onTap: onSearch, tooltip: 'Search'.tr),
          const Gap(8),
          _CircleButton(icon: Icons.tune_rounded, onTap: onFilters, tooltip: 'Filter & sort'.tr),
        ],
      ),
    );
  }
}

// ─────────────────────────── Look ───────────────────────────

/// Light, airy colours with an ink-black primary and EVTOPIA green accents.
class _Tone {
  _Tone(BuildContext context) : isDark = Theme.of(context).brightness == Brightness.dark;

  final bool isDark;

  Color get bg => isDark ? const Color(0xFF0F1216) : const Color(0xFFF3F4F6);
  Color get card => isDark ? const Color(0xFF1A1F24) : Colors.white;
  Color get soft => isDark ? const Color(0xFF232A31) : const Color(0xFFF1F2F4);
  Color get line => isDark ? Colors.white.withValues(alpha: 0.08) : const Color(0xFFE9EBEE);
  Color get text => isDark ? const Color(0xFFF1F3F5) : const Color(0xFF111316);
  Color get muted => isDark ? Colors.white.withValues(alpha: 0.62) : const Color(0xFF6B7280);
  Color get faint => isDark ? Colors.white.withValues(alpha: 0.35) : const Color(0xFF9CA3AF);
  Color get accent => isDark ? const Color(0xFF4ADE80) : const Color(0xFF16A05A);

  /// Main buttons and selected chips: near-black in light mode, white in dark.
  Color get ink => isDark ? const Color(0xFFF1F3F5) : const Color(0xFF111316);
  Color get onInk => isDark ? const Color(0xFF111316) : Colors.white;

  /// Green haze at the top of the page.
  Color get glow => isDark ? const Color(0xFF16A05A).withValues(alpha: 0.22) : const Color(0xFFBFEFD3);

  List<BoxShadow> get shadow => isDark
      ? const []
      : [BoxShadow(color: Colors.black.withValues(alpha: 0.06), blurRadius: 20, offset: const Offset(0, 8))];
}

/// Showroom logo in a rounded square, with the first letter when there is none.
class _Logo extends StatelessWidget {
  const _Logo({required this.dealer, required this.size});

  final DealerModel dealer;
  final double size;

  @override
  Widget build(BuildContext context) {
    final t = _Tone(context);
    final url = imageUrl(dealer.logo);
    final letter = Center(
      child: Text(
        dealer.name.isNotEmpty ? dealer.name[0].toUpperCase() : '?',
        style: TextStyle(color: t.accent, fontWeight: FontWeight.w900, fontSize: size * 0.4),
      ),
    );
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(size * 0.3),
        border: Border.all(color: Colors.white, width: 2.5),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.16), blurRadius: 12, offset: const Offset(0, 4))],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(size * 0.3 - 2.5),
        child: url.isEmpty
            ? letter
            : OptimizedNetworkImage(
                url: url,
                width: size,
                height: size,
                cacheWidth: size * 2,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => letter,
              ),
      ),
    );
  }
}

/// Cover photo, or a soft green gradient with a shop icon when there is none.
class _Cover extends StatelessWidget {
  const _Cover({required this.dealer, required this.cacheWidth});

  final DealerModel dealer;
  final double cacheWidth;

  @override
  Widget build(BuildContext context) {
    final url = imageUrl(dealer.cover);
    final placeholder = Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFDDF5E7), Color(0xFFB7E8CB)],
        ),
      ),
      child: const Center(child: Icon(Icons.storefront_rounded, size: 44, color: Color(0xFF16A05A))),
    );
    if (url.isEmpty) return placeholder;
    return OptimizedNetworkImage(
      url: url,
      fit: BoxFit.cover,
      cacheWidth: cacheWidth,
      errorBuilder: (_, __, ___) => placeholder,
    );
  }
}

/// Frosted pill on a photo: "Partner" or "Verified".
class _PhotoTag extends StatelessWidget {
  const _PhotoTag({required this.dealer});

  final DealerModel dealer;

  @override
  Widget build(BuildContext context) {
    if (!dealer.isOfficialPartner && !dealer.isVerified) return const SizedBox.shrink();
    final partner = dealer.isOfficialPartner;
    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.78),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                partner ? Icons.workspace_premium_rounded : Icons.verified_rounded,
                size: 14,
                color: partner ? _gold : const Color(0xFF16A05A),
              ),
              const Gap(4),
              Text(
                partner ? 'Official Partner'.tr : 'Verified'.tr,
                style: const TextStyle(color: Color(0xFF111316), fontSize: 11.5, fontWeight: FontWeight.w700),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CircleButton extends StatelessWidget {
  const _CircleButton({required this.icon, required this.onTap, required this.tooltip});

  final IconData icon;
  final VoidCallback onTap;
  final String tooltip;

  @override
  Widget build(BuildContext context) {
    final t = _Tone(context);
    return Tooltip(
      message: tooltip,
      child: Material(
        color: t.card,
        shape: CircleBorder(side: BorderSide(color: t.line)),
        child: InkWell(
          onTap: () {
            HapticFeedback.selectionClick();
            onTap();
          },
          customBorder: const CircleBorder(),
          child: SizedBox(
            width: 44,
            height: 44,
            child: Icon(icon, size: 20, color: t.text),
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────── Top of the page ───────────────────────────

/// Back button, page title and the filter button.
class _TopBar extends StatelessWidget {
  const _TopBar({required this.total, required this.onFilters});

  final int? total;
  final VoidCallback onFilters;

  @override
  Widget build(BuildContext context) {
    final t = _Tone(context);
    final top = MediaQuery.paddingOf(context).top;
    final count = total ?? 0;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, top + 12, 20, 18),
      child: Row(
        children: [
          if (Navigator.canPop(context)) ...[
            _CircleButton(icon: Icons.arrow_back_rounded, onTap: () => Navigator.of(context).maybePop(), tooltip: 'Back'.tr),
            const Gap(14),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Digital Showroom'.tr,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: t.text, fontSize: 20, fontWeight: FontWeight.w800, letterSpacing: -0.4),
                ),
                if (count > 0)
                  Text(
                    (count == 1 ? '{n} showroom' : '{n} showrooms').trf({'n': count}),
                    style: TextStyle(color: t.muted, fontSize: 13),
                  ),
              ],
            ),
          ),
          _CircleButton(icon: Icons.tune_rounded, onTap: onFilters, tooltip: 'Filter & sort'.tr),
        ],
      ),
    );
  }
}

/// Frosted welcome card: tag, big headline, short line and two buttons.
class _HeroCard extends StatelessWidget {
  const _HeroCard({required this.onExplore, required this.onPartners});

  final VoidCallback onExplore;
  final VoidCallback onPartners;

  @override
  Widget build(BuildContext context) {
    final t = _Tone(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(30),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
          child: Container(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
            decoration: BoxDecoration(
              color: t.card.withValues(alpha: t.isDark ? 0.55 : 0.62),
              borderRadius: BorderRadius.circular(30),
              border: Border.all(color: Colors.white.withValues(alpha: t.isDark ? 0.08 : 0.9)),
            ),
            child: Stack(
              children: [
                Positioned(
                  right: -6,
                  top: 0,
                  child: Icon(Icons.storefront_rounded, size: 76, color: t.accent.withValues(alpha: 0.12)),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                      decoration: BoxDecoration(
                        color: t.card,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: t.line),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.bolt_rounded, size: 15, color: t.accent),
                          const Gap(4),
                          Text(
                            'Trusted EV showrooms'.tr,
                            style: TextStyle(color: t.text, fontSize: 12, fontWeight: FontWeight.w700),
                          ),
                        ],
                      ),
                    ),
                    const Gap(14),
                    Text(
                      'Find your EV showroom'.tr,
                      style: TextStyle(color: t.text, fontSize: 25, height: 1.12, fontWeight: FontWeight.w800, letterSpacing: -0.7),
                    ),
                    const Gap(8),
                    Text(
                      'See what each showroom has in stock, then call or get directions.'.tr,
                      style: TextStyle(color: t.muted, fontSize: 13.5, height: 1.45),
                    ),
                    const Gap(16),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        _PillButton(label: 'Explore'.tr, icon: Icons.arrow_forward_rounded, onTap: onExplore, filled: true),
                        _PillButton(label: 'Official Partners'.tr, onTap: onPartners),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PillButton extends StatelessWidget {
  const _PillButton({required this.label, required this.onTap, this.icon, this.filled = false});

  final String label;
  final VoidCallback onTap;
  final IconData? icon;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final t = _Tone(context);
    final fg = filled ? t.onInk : t.text;
    return Material(
      color: filled ? t.ink : t.card,
      shape: StadiumBorder(side: BorderSide(color: filled ? t.ink : t.line)),
      child: InkWell(
        onTap: onTap,
        customBorder: const StadiumBorder(),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(label, style: TextStyle(color: fg, fontSize: 14, fontWeight: FontWeight.w700)),
              if (icon != null) ...[
                const Gap(6),
                Icon(icon, size: 17, color: fg),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// White pill search box with a filter button inside it.
class _SearchField extends StatelessWidget {
  const _SearchField({
    required this.controller,
    required this.focusNode,
    required this.onChanged,
    required this.onClear,
    required this.onFilters,
    required this.filtersActive,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;
  final VoidCallback onFilters;
  final bool filtersActive;

  @override
  Widget build(BuildContext context) {
    final t = _Tone(context);
    return Container(
      padding: const EdgeInsets.only(left: 6, right: 6),
      decoration: BoxDecoration(
        color: t.card,
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: t.line),
        boxShadow: t.shadow,
      ),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: controller,
              focusNode: focusNode,
              textInputAction: TextInputAction.search,
              onTapOutside: (_) => focusNode.unfocus(),
              onChanged: onChanged,
              style: TextStyle(color: t.text, fontSize: 15),
              cursorColor: t.accent,
              decoration: InputDecoration(
                hintText: 'Search showroom name or city…'.tr,
                hintStyle: TextStyle(color: t.faint, fontSize: 14.5),
                prefixIcon: Icon(Icons.search_rounded, size: 22, color: t.text),
                suffixIcon: controller.text.isNotEmpty
                    ? IconButton(icon: Icon(Icons.close_rounded, size: 19, color: t.muted), onPressed: onClear)
                    : null,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                filled: false,
                contentPadding: const EdgeInsets.symmetric(vertical: 17),
              ),
            ),
          ),
          Tooltip(
            message: 'Filter & sort'.tr,
            child: Material(
              color: filtersActive ? t.ink : t.soft,
              shape: const CircleBorder(),
              child: InkWell(
                onTap: () {
                  HapticFeedback.selectionClick();
                  onFilters();
                },
                customBorder: const CircleBorder(),
                child: SizedBox(
                  width: 42,
                  height: 42,
                  child: Icon(Icons.tune_rounded, size: 19, color: filtersActive ? t.onInk : t.text),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.title, this.count});

  final String title;
  final int? count;

  @override
  Widget build(BuildContext context) {
    final t = _Tone(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 22, 24, 12),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: t.text, fontSize: 18, fontWeight: FontWeight.w700, letterSpacing: -0.3),
            ),
          ),
          if (count != null)
            Text('$count', style: TextStyle(color: t.muted, fontSize: 14, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}

// ─────────────────────────── Cards ───────────────────────────

/// Name and stock on one line, location under it.
class _NameBlock extends StatelessWidget {
  const _NameBlock({required this.dealer, this.big = false});

  final DealerModel dealer;
  final bool big;

  @override
  Widget build(BuildContext context) {
    final t = _Tone(context);
    final location = (dealer.location ?? '').trim();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Row(
                children: [
                  Flexible(
                    child: Text(
                      dealer.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: t.text,
                        fontSize: big ? 19 : 17,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.4,
                      ),
                    ),
                  ),
                  if (dealer.isVerified) ...[
                    const Gap(5),
                    Icon(Icons.verified_rounded, size: big ? 18 : 16, color: _emerald),
                  ],
                ],
              ),
            ),
            const Gap(10),
            Text(
              '${dealer.carsAvailable}',
              style: TextStyle(color: t.text, fontSize: big ? 20 : 18, fontWeight: FontWeight.w800, letterSpacing: -0.4),
            ),
            const Gap(3),
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Text(dealer.carsAvailable == 1 ? 'EV'.tr : 'EVs'.tr, style: TextStyle(color: t.muted, fontSize: 12.5)),
            ),
          ],
        ),
        const Gap(5),
        Row(
          children: [
            Icon(Icons.location_on_outlined, size: 16, color: t.muted),
            const Gap(4),
            Expanded(
              child: Text(
                location.isNotEmpty ? location : 'EV Showroom'.tr,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: t.muted, fontSize: 13),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Photo inside a soft rounded frame, with a frosted tag and the logo on it.
class _FramedPhoto extends StatelessWidget {
  const _FramedPhoto({required this.dealer, required this.height, required this.cacheWidth});

  final DealerModel dealer;
  final double height;
  final double cacheWidth;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: Stack(
          fit: StackFit.expand,
          children: [
            _Cover(dealer: dealer, cacheWidth: cacheWidth),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.transparent, Colors.black.withValues(alpha: 0.28)],
                  stops: const [0.55, 1],
                ),
              ),
            ),
            Positioned(top: 10, left: 10, child: _PhotoTag(dealer: dealer)),
            Positioned(left: 12, bottom: 12, child: _Logo(dealer: dealer, size: 46)),
          ],
        ),
      ),
    );
  }
}

/// Featured carousel card.
class _FeaturedDealerCard extends StatelessWidget {
  const _FeaturedDealerCard({required this.dealer, required this.onTap});

  final DealerModel dealer;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = _Tone(context);
    return Container(
      width: 290,
      decoration: BoxDecoration(
        color: t.card,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: t.line),
        boxShadow: t.shadow,
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(28),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _FramedPhoto(dealer: dealer, height: 186, cacheWidth: 320),
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 12, 8, 6),
                  child: _NameBlock(dealer: dealer),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Full-width showroom card with call, directions and a dark "View" button.
class _ShowroomCard extends StatelessWidget {
  const _ShowroomCard({required this.dealer, required this.onTap, this.onCall, this.onDirections});

  final DealerModel dealer;
  final VoidCallback onTap;
  final VoidCallback? onCall;
  final VoidCallback? onDirections;

  @override
  Widget build(BuildContext context) {
    final t = _Tone(context);
    return Container(
      decoration: BoxDecoration(
        color: t.card,
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: t.line),
        boxShadow: t.shadow,
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(30),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _FramedPhoto(dealer: dealer, height: 190, cacheWidth: 520),
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 14, 8, 4),
                  child: _NameBlock(dealer: dealer, big: true),
                ),
                const Gap(12),
                Row(
                  children: [
                    if (onCall != null) ...[
                      _CircleButton(icon: Icons.call_outlined, onTap: onCall!, tooltip: 'Call'.tr),
                      const Gap(8),
                    ],
                    if (onDirections != null) ...[
                      _CircleButton(icon: Icons.near_me_outlined, onTap: onDirections!, tooltip: 'Directions'.tr),
                      const Gap(8),
                    ],
                    Expanded(
                      child: Material(
                        color: t.ink,
                        shape: const StadiumBorder(),
                        child: InkWell(
                          onTap: onTap,
                          customBorder: const StadiumBorder(),
                          child: SizedBox(
                            height: 46,
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Flexible(
                                  child: Text(
                                    'View showroom'.tr,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(color: t.onInk, fontSize: 14.5, fontWeight: FontWeight.w700),
                                  ),
                                ),
                                const Gap(6),
                                Icon(Icons.arrow_forward_rounded, size: 18, color: t.onInk),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Filter chip: round icon plus label; the selected one turns ink-black.
class _QuickChip extends StatelessWidget {
  const _QuickChip({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = _Tone(context);
    final fg = selected ? t.onInk : t.text;
    return Material(
      color: selected ? t.ink : t.card,
      shape: StadiumBorder(side: BorderSide(color: selected ? t.ink : t.line)),
      child: InkWell(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        customBorder: const StadiumBorder(),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(5, 5, 16, 5),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: selected ? Colors.white.withValues(alpha: t.isDark ? 0.0 : 0.14) : t.soft,
                  border: selected ? Border.all(color: t.onInk.withValues(alpha: 0.25)) : null,
                ),
                child: Icon(icon, size: 17, color: fg),
              ),
              const Gap(8),
              Text(label, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: fg)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Loading placeholder shaped like the showroom cards.
class _ShowroomSkeleton extends StatelessWidget {
  const _ShowroomSkeleton();

  @override
  Widget build(BuildContext context) {
    final t = _Tone(context);
    Widget card() => Container(
          margin: const EdgeInsets.only(bottom: 16),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(color: t.card, borderRadius: BorderRadius.circular(30)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SkeletonBox(width: double.infinity, height: 190, borderRadius: BorderRadius.circular(22)),
              const Padding(
                padding: EdgeInsets.fromLTRB(8, 16, 8, 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SkeletonBox(width: 170, height: 18),
                    Gap(10),
                    SkeletonBox(width: 210, height: 12),
                    Gap(16),
                    SkeletonBox(width: double.infinity, height: 46, borderRadius: BorderRadius.all(Radius.circular(23))),
                  ],
                ),
              ),
            ],
          ),
        );
    return Shimmer(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 22, 20, 0),
        child: Column(children: [card(), card()]),
      ),
    );
  }
}

/// Shown when no showroom matches, or none are published yet.
class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.hasActiveFilters, required this.onClear});

  final bool hasActiveFilters;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final t = _Tone(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(32, 24, 32, 48),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 84,
            height: 84,
            decoration: BoxDecoration(color: t.card, shape: BoxShape.circle, border: Border.all(color: t.line)),
            child: Icon(
              hasActiveFilters ? Icons.search_off_rounded : Icons.storefront_rounded,
              size: 36,
              color: t.text,
            ),
          ),
          const Gap(18),
          Text(
            'No showrooms found'.tr,
            textAlign: TextAlign.center,
            style: TextStyle(color: t.text, fontSize: 18, fontWeight: FontWeight.w800),
          ),
          const Gap(8),
          Text(
            hasActiveFilters
                ? 'We couldn\'t find any EV showrooms matching your active search or filters.'.tr
                : 'New electric vehicle showrooms will appear here soon.'.tr,
            textAlign: TextAlign.center,
            style: TextStyle(color: t.muted, fontSize: 13.5, height: 1.45),
          ),
          if (hasActiveFilters) ...[
            const Gap(20),
            _PillButton(label: 'Clear all filters'.tr, icon: Icons.close_rounded, onTap: onClear, filled: true),
          ],
        ],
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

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
    final compact = _scrollCtrl.offset > 190;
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
            child: _SectionTitle(icon: Icons.workspace_premium_rounded, iconColor: _gold, title: 'Featured Showrooms'.tr),
          ),
          SliverToBoxAdapter(
            child: SizedBox(
              height: 214,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                clipBehavior: Clip.none,
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
                itemCount: _featuredDealers.length,
                separatorBuilder: (_, __) => const Gap(12),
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
          child: _SectionTitle(
            title: _search.isEmpty
                ? 'All Showrooms'.tr
                : (_total == 1 ? '{n} showroom found for "{q}"' : '{n} showrooms found for "{q}"')
                    .trf({'n': _total, 'q': _search.trim()}),
            trailing: _search.isEmpty && _total > 0 ? '$_total' : null,
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          sliver: SliverList(
            delegate: SliverChildBuilderDelegate(
              (context, index) {
                final dealer = _dealers[index];
                final phone = dealer.contactPhone;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 14),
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
      value: _compact && !t.isDark ? SystemUiOverlayStyle.dark : SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: t.bg,
        body: Stack(
          children: [
            RefreshIndicator(
              color: t.accent,
              edgeOffset: MediaQuery.paddingOf(context).top,
              onRefresh: _refresh,
              child: CustomScrollView(
                controller: _scrollCtrl,
                physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
                slivers: [
                  SliverToBoxAdapter(
                    child: _Hero(
                      total: _loading ? null : _total,
                      search: _SearchField(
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
                      ),
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: SizedBox(
                      height: 40,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(horizontal: 16),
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
                            icon: Icons.swap_vert_rounded,
                            selected: _sort != _ShowroomSort.latest,
                            onTap: _openFilters,
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (_hasActiveFilters && !_loading)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(20, 12, 12, 0),
                        child: Row(
                          children: [
                            Icon(Icons.tune_rounded, size: 16, color: t.muted),
                            const Gap(6),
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
                              style: TextButton.styleFrom(foregroundColor: t.accent, visualDensity: VisualDensity.compact),
                              icon: const Icon(Icons.close_rounded, size: 16),
                              label: Text('Clear all'.tr, style: const TextStyle(fontWeight: FontWeight.w800)),
                            ),
                          ],
                        ),
                      ),
                    ),
                  const SliverToBoxAdapter(child: Gap(6)),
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

/// Slim bar that slides in once the big header scrolls away.
class _CompactBar extends StatelessWidget {
  const _CompactBar({required this.total, required this.onSearch, required this.onFilters});

  final int? total;
  final VoidCallback onSearch;
  final VoidCallback onFilters;

  @override
  Widget build(BuildContext context) {
    final t = _Tone(context);
    final top = MediaQuery.paddingOf(context).top;
    Widget iconButton(IconData icon, VoidCallback onTap, String tip) => IconButton(
          onPressed: onTap,
          tooltip: tip,
          icon: Icon(icon, size: 22, color: t.text),
        );
    return Container(
      padding: EdgeInsets.fromLTRB(4, top + 4, 4, 6),
      decoration: BoxDecoration(
        color: t.card,
        border: Border(bottom: BorderSide(color: t.line)),
        boxShadow: t.shadow,
      ),
      child: Row(
        children: [
          if (Navigator.canPop(context))
            iconButton(Icons.arrow_back_rounded, () => Navigator.of(context).maybePop(), 'Back'.tr)
          else
            const Gap(12),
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
          iconButton(Icons.search_rounded, onSearch, 'Search'.tr),
          iconButton(Icons.tune_rounded, onFilters, 'Filter & sort'.tr),
        ],
      ),
    );
  }
}

// ─────────────────────────── Look ───────────────────────────

/// Colours shared with Ecosystem Apps, following light / dark theme.
class _Tone {
  _Tone(BuildContext context) : isDark = Theme.of(context).brightness == Brightness.dark;

  final bool isDark;

  Color get bg => isDark ? const Color(0xFF0F1216) : const Color(0xFFF4F5F7);
  Color get card => isDark ? const Color(0xFF1A1F24) : Colors.white;
  Color get soft => isDark ? const Color(0xFF232A31) : const Color(0xFFEDEFF2);
  Color get line => isDark ? Colors.white.withValues(alpha: 0.08) : const Color(0xFFE8EAED);
  Color get text => isDark ? const Color(0xFFE8EAED) : const Color(0xFF111316);
  Color get muted => isDark ? Colors.white.withValues(alpha: 0.62) : const Color(0xFF5F6872);
  Color get faint => isDark ? Colors.white.withValues(alpha: 0.35) : const Color(0xFF9AA2AC);
  Color get accent => isDark ? const Color(0xFF4ADE80) : const Color(0xFF16A05A);
  Color get onAccent => isDark ? const Color(0xFF04140A) : Colors.white;

  List<BoxShadow> get shadow => isDark
      ? const []
      : [BoxShadow(color: Colors.black.withValues(alpha: 0.06), blurRadius: 16, offset: const Offset(0, 6))];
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
        borderRadius: BorderRadius.circular(size * 0.28),
        border: Border.all(color: Colors.white, width: 2),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.18), blurRadius: 10, offset: const Offset(0, 4))],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(size * 0.28 - 2),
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

/// Cover photo, or a dark green gradient with a shop icon when there is none.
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
          colors: [Color(0xFF0E1A14), Color(0xFF12301F), Color(0xFF16A05A)],
        ),
      ),
      child: Center(child: Icon(Icons.storefront_rounded, size: 40, color: Colors.white.withValues(alpha: 0.22))),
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

/// "Official Partner" (gold) or "Verified" (green) label shown on a cover.
class _TrustBadge extends StatelessWidget {
  const _TrustBadge({required this.dealer});

  final DealerModel dealer;

  @override
  Widget build(BuildContext context) {
    if (!dealer.isOfficialPartner && !dealer.isVerified) return const SizedBox.shrink();
    final partner = dealer.isOfficialPartner;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: partner ? _gold : Colors.black.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(20),
        border: partner ? null : Border.all(color: Colors.white.withValues(alpha: 0.2)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            partner ? Icons.workspace_premium_rounded : Icons.verified_rounded,
            size: 13,
            color: partner ? Colors.black : const Color(0xFF4ADE80),
          ),
          const Gap(4),
          Text(
            partner ? 'Official Partner'.tr : 'Verified'.tr,
            style: TextStyle(
              color: partner ? Colors.black : Colors.white,
              fontSize: 11,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────── Header ───────────────────────────

class _Hero extends StatelessWidget {
  const _Hero({required this.total, required this.search});

  /// Showroom count, or null while loading.
  final int? total;
  final Widget search;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    final count = total ?? 0;
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: EdgeInsets.fromLTRB(16, top + 10, 16, 22),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF0E1A14), Color(0xFF12301F), Color(0xFF16A05A)],
          stops: [0, 0.55, 1],
        ),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(32)),
      ),
      child: Stack(
        children: [
          Positioned(
            right: -46,
            top: 6,
            child: IgnorePointer(
              child: Container(
                width: 180,
                height: 180,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white.withValues(alpha: 0.07), width: 26),
                ),
              ),
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                height: 42,
                child: Row(
                  children: [
                    if (Navigator.canPop(context))
                      _GlassIcon(icon: Icons.arrow_back_rounded, onTap: () => Navigator.of(context).maybePop()),
                    const Spacer(),
                    if (count > 0)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.storefront_rounded, size: 15, color: Colors.white),
                            const Gap(6),
                            Text(
                              (count == 1 ? '{n} showroom' : '{n} showrooms').trf({'n': count}),
                              style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w700),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              const Gap(24),
              Text(
                'Digital Showroom'.tr,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 32,
                  height: 1.08,
                  fontWeight: FontWeight.w500,
                  letterSpacing: -1.0,
                ),
              ),
              const Gap(8),
              Text(
                'Visit trusted EV showrooms, see what they have in stock and contact them directly.'.tr,
                style: TextStyle(color: Colors.white.withValues(alpha: 0.78), fontSize: 14, height: 1.45),
              ),
              const Gap(18),
              search,
            ],
          ),
        ],
      ),
    );
  }
}

class _GlassIcon extends StatelessWidget {
  const _GlassIcon({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white.withValues(alpha: 0.12),
      shape: CircleBorder(side: BorderSide(color: Colors.white.withValues(alpha: 0.2))),
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: SizedBox(width: 42, height: 42, child: Icon(icon, size: 20, color: Colors.white)),
      ),
    );
  }
}

/// White search box sitting on the dark header.
class _SearchField extends StatelessWidget {
  const _SearchField({
    required this.controller,
    required this.focusNode,
    required this.onChanged,
    required this.onClear,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final t = _Tone(context);
    return Container(
      decoration: BoxDecoration(
        color: t.card,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.18), blurRadius: 18, offset: const Offset(0, 8))],
      ),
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
          prefixIcon: Icon(Icons.search_rounded, size: 21, color: t.muted),
          suffixIcon: controller.text.isNotEmpty
              ? IconButton(icon: Icon(Icons.close_rounded, size: 19, color: t.muted), onPressed: onClear)
              : null,
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          filled: false,
          contentPadding: const EdgeInsets.symmetric(vertical: 15),
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.title, this.icon, this.iconColor, this.trailing});

  final String title;
  final IconData? icon;
  final Color? iconColor;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    final t = _Tone(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 12),
      child: Row(
        children: [
          if (icon != null) ...[
            Icon(icon, size: 19, color: iconColor ?? t.accent),
            const Gap(7),
          ],
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: t.text, fontSize: 18, fontWeight: FontWeight.w800, letterSpacing: -0.3),
            ),
          ),
          if (trailing != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(color: t.soft, borderRadius: BorderRadius.circular(20)),
              child: Text(trailing!, style: TextStyle(color: t.muted, fontSize: 12.5, fontWeight: FontWeight.w800)),
            ),
        ],
      ),
    );
  }
}

// ─────────────────────────── Cards ───────────────────────────

/// Featured carousel card: full cover photo with logo, name and stock on top.
class _FeaturedDealerCard extends StatelessWidget {
  const _FeaturedDealerCard({required this.dealer, required this.onTap});

  final DealerModel dealer;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = _Tone(context);
    return Container(
      width: 280,
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(26), boxShadow: t.shadow),
      child: Material(
        borderRadius: BorderRadius.circular(26),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Stack(
            fit: StackFit.expand,
            children: [
              _Cover(dealer: dealer, cacheWidth: 300),
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Colors.black.withValues(alpha: 0.2), Colors.transparent, Colors.black.withValues(alpha: 0.85)],
                    stops: const [0, 0.35, 1],
                  ),
                ),
              ),
              Positioned(top: 12, left: 12, child: _TrustBadge(dealer: dealer)),
              Positioned(
                left: 14,
                right: 14,
                bottom: 14,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    _Logo(dealer: dealer, size: 50),
                    const Gap(12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            dealer.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.3,
                            ),
                          ),
                          const Gap(3),
                          Text(
                            '{n} EVs in stock'.trf({'n': dealer.carsAvailable}),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Color(0xFF6EE7A8), fontSize: 12.5, fontWeight: FontWeight.w700),
                          ),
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
    );
  }
}

/// Full-width showroom card: cover, logo, name, location, stock and actions.
class _ShowroomCard extends StatelessWidget {
  const _ShowroomCard({required this.dealer, required this.onTap, this.onCall, this.onDirections});

  final DealerModel dealer;
  final VoidCallback onTap;
  final VoidCallback? onCall;
  final VoidCallback? onDirections;

  @override
  Widget build(BuildContext context) {
    final t = _Tone(context);
    final location = (dealer.location ?? '').trim();
    return Container(
      decoration: BoxDecoration(
        color: t.card,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: t.line),
        boxShadow: t.shadow,
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(24),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Cover with the logo hanging over its bottom edge.
              SizedBox(
                height: 162,
                child: Stack(
                  children: [
                    Positioned(left: 0, right: 0, top: 0, bottom: 26, child: _Cover(dealer: dealer, cacheWidth: 480)),
                    Positioned(
                      left: 0,
                      right: 0,
                      top: 0,
                      bottom: 26,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [Colors.black.withValues(alpha: 0.25), Colors.transparent],
                            stops: const [0, 0.5],
                          ),
                        ),
                      ),
                    ),
                    Positioned(top: 12, right: 12, child: _TrustBadge(dealer: dealer)),
                    Positioned(left: 16, bottom: 0, child: _Logo(dealer: dealer, size: 60)),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            dealer.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: t.text, fontSize: 18, fontWeight: FontWeight.w800, letterSpacing: -0.3),
                          ),
                        ),
                        if (dealer.isVerified) ...[
                          const Gap(5),
                          const Icon(Icons.verified_rounded, size: 17, color: _emerald),
                        ],
                      ],
                    ),
                    const Gap(5),
                    Row(
                      children: [
                        Icon(Icons.location_on_outlined, size: 15, color: t.faint),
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
                    const Gap(14),
                    Row(
                      children: [
                        Flexible(
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                            decoration: BoxDecoration(
                              color: t.accent.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.electric_car_rounded, size: 15, color: t.accent),
                                const Gap(5),
                                Flexible(
                                  child: Text(
                                    '{n} EVs in stock'.trf({'n': dealer.carsAvailable}),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(color: t.accent, fontSize: 12.5, fontWeight: FontWeight.w800),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const Gap(10),
                        const Spacer(),
                        if (onCall != null) ...[
                          _RoundAction(icon: Icons.phone_rounded, onTap: onCall!, tooltip: 'Call'.tr),
                          const Gap(8),
                        ],
                        if (onDirections != null) ...[
                          _RoundAction(icon: Icons.directions_rounded, onTap: onDirections!, tooltip: 'Directions'.tr),
                          const Gap(8),
                        ],
                        _RoundAction(
                          icon: Icons.arrow_forward_rounded,
                          onTap: onTap,
                          filled: true,
                          tooltip: 'View showroom'.tr,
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
    );
  }
}

class _RoundAction extends StatelessWidget {
  const _RoundAction({required this.icon, required this.onTap, required this.tooltip, this.filled = false});

  final IconData icon;
  final VoidCallback onTap;
  final String tooltip;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final t = _Tone(context);
    return Tooltip(
      message: tooltip,
      child: Material(
        color: filled ? t.accent : t.soft,
        shape: const CircleBorder(),
        child: InkWell(
          onTap: onTap,
          customBorder: const CircleBorder(),
          child: SizedBox(
            width: 42,
            height: 42,
            child: Icon(icon, size: 19, color: filled ? t.onAccent : t.accent),
          ),
        ),
      ),
    );
  }
}

/// Filter pill under the header.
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
    final t = _Tone(context);
    final fg = selected ? t.onAccent : t.text;
    return Material(
      color: selected ? t.accent : t.card,
      shape: StadiumBorder(side: BorderSide(color: selected ? t.accent : t.line)),
      child: InkWell(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        customBorder: const StadiumBorder(),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 15, color: selected ? fg : (iconColor ?? t.muted)),
                const Gap(6),
              ],
              Text(label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: fg)),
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
          margin: const EdgeInsets.only(bottom: 14),
          decoration: BoxDecoration(color: t.card, borderRadius: BorderRadius.circular(24)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SkeletonBox(width: double.infinity, height: 136, borderRadius: BorderRadius.circular(24)),
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 20, 16, 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SkeletonBox(width: 160, height: 17),
                    Gap(10),
                    SkeletonBox(width: 210, height: 12),
                    Gap(16),
                    SkeletonBox(width: 120, height: 28, borderRadius: BorderRadius.all(Radius.circular(12))),
                  ],
                ),
              ),
            ],
          ),
        );
    return Shimmer(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
        child: Column(children: [card(), card(), card()]),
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
            decoration: BoxDecoration(color: t.accent.withValues(alpha: 0.12), shape: BoxShape.circle),
            child: Icon(
              hasActiveFilters ? Icons.search_off_rounded : Icons.storefront_rounded,
              size: 38,
              color: t.accent,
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
            FilledButton.icon(
              onPressed: onClear,
              style: FilledButton.styleFrom(
                backgroundColor: t.accent,
                foregroundColor: t.onAccent,
                shape: const StadiumBorder(),
                padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 13),
              ),
              icon: const Icon(Icons.filter_alt_off_rounded, size: 18),
              label: Text('Clear all filters'.tr),
            ),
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

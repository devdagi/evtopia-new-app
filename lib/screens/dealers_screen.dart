import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gap/gap.dart';

import '../models/dealer_model.dart';
import '../providers/home_provider.dart';
import '../utils/force_refresh.dart';
import '../utils/image_url.dart';
import '../widgets/optimized_network_image.dart';
import '../widgets/skeleton_loader.dart';
import 'dealer_profile_screen.dart';

const _green = Color(0xFF2E7D32);

enum _ShowroomFilter { all, verified, partner }

enum _ShowroomSort { latest, inventory, name }

String _showroomLabel(int count) => count == 1 ? 'showroom' : 'showrooms';

/// Discovery: browse approved dealer showrooms.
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
    if (_scrollCtrl.position.pixels > _scrollCtrl.position.maxScrollExtent - 240) {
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
      showDragHandle: true,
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
        return 'Latest';
      case _ShowroomSort.inventory:
        return 'Most vehicles';
      case _ShowroomSort.name:
        return 'Name A–Z';
    }
  }

  void _openDealer(DealerModel dealer) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => DealerProfileScreen(slug: dealer.slug)),
    );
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
          ClipRect(
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
              child: Container(
                decoration: BoxDecoration(
                  color: cs.surface.withValues(alpha: 0.92),
                  border: Border(
                    bottom: BorderSide(color: cs.outlineVariant.withValues(alpha: 0.25)),
                  ),
                ),
                padding: EdgeInsets.fromLTRB(8, topPad + 4, 12, 12),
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
                          const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Showrooms',
                                style: theme.textTheme.titleLarge?.copyWith(
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: -0.4,
                                ),
                              ),
                              Text(
                                _loading
                                    ? 'Loading dealers…'
                                    : '$_total ${_showroomLabel(_total)} · Browse verified dealers',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: cs.onSurfaceVariant,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'Filter & sort',
                          onPressed: _openFilters,
                          icon: Badge(
                            isLabelVisible: _hasActiveFilters,
                            smallSize: 8,
                            child: const Icon(Icons.tune_rounded),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Refresh',
                          onPressed: _loading ? null : _refresh,
                          icon: const Icon(Icons.refresh_rounded),
                        ),
                      ],
                    ),
                    const Gap(10),
                    TextField(
                      controller: _searchCtrl,
                      textInputAction: TextInputAction.search,
                      onChanged: (v) {
                        setState(() {});
                        _onSearchChanged(v);
                      },
                      decoration: InputDecoration(
                        hintText: 'Search name or location',
                        prefixIcon: const Icon(Icons.search_rounded, size: 22),
                        suffixIcon: _searchCtrl.text.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.close_rounded, size: 20),
                                onPressed: () {
                                  _searchCtrl.clear();
                                  _onSearchChanged('');
                                },
                              )
                            : null,
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(vertical: 12),
                        filled: true,
                        fillColor: cs.surfaceContainerHighest.withValues(alpha: 0.65),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                    const Gap(10),
                    SizedBox(
                      height: 36,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        children: [
                          _QuickChip(
                            label: 'All',
                            selected: _filter == _ShowroomFilter.all,
                            onTap: () => _setFilter(_ShowroomFilter.all),
                          ),
                          const Gap(8),
                          _QuickChip(
                            label: 'Verified',
                            selected: _filter == _ShowroomFilter.verified,
                            onTap: () => _setFilter(_ShowroomFilter.verified),
                          ),
                          const Gap(8),
                          _QuickChip(
                            label: 'Partners',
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
          Expanded(
            child: _loading
                ? ListView.separated(
                    padding: const EdgeInsets.all(16),
                    itemCount: 8,
                    separatorBuilder: (_, __) => const Gap(10),
                    itemBuilder: (_, __) => const _DealerRowSkeleton(),
                  )
                : _dealers.isEmpty
                    ? _EmptyState(
                        hasActiveFilters: _hasActiveFilters,
                        onClear: _clearFilters,
                      )
                    : RefreshIndicator(
                        color: _green,
                        onRefresh: _refresh,
                        child: ListView.separated(
                          controller: _scrollCtrl,
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                          itemCount: _dealers.length + (_loadingMore ? 1 : 0) + 1,
                          separatorBuilder: (_, __) => const Gap(10),
                          itemBuilder: (context, index) {
                            if (index == 0) {
                              return Text(
                                _search.isEmpty
                                    ? '${_dealers.length} of $_total'
                                    : '$_total match "${_search.trim()}"',
                                style: theme.textTheme.labelMedium?.copyWith(
                                  color: cs.onSurfaceVariant,
                                  fontWeight: FontWeight.w600,
                                ),
                              );
                            }
                            final dealerIndex = index - 1;
                            if (dealerIndex >= _dealers.length) {
                              return const Padding(
                                padding: EdgeInsets.symmetric(vertical: 12),
                                child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
                              );
                            }
                            return _DealerRow(
                              dealer: _dealers[dealerIndex],
                              onTap: () => _openDealer(_dealers[dealerIndex]),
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

class _QuickChip extends StatelessWidget {
  const _QuickChip({
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Material(
      color: selected ? _green : cs.surfaceContainerHighest,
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
                Icon(icon, size: 14, color: selected ? Colors.white : cs.onSurfaceVariant),
                const Gap(4),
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

class _DealerRow extends StatelessWidget {
  const _DealerRow({required this.dealer, required this.onTap});

  final DealerModel dealer;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final cover = imageUrl(dealer.cover);
    final logo = imageUrl(dealer.logo);
    final thumb = cover.isNotEmpty ? cover : logo;

    final meta = <String>[
      '${dealer.carsAvailable} vehicles',
      if (dealer.location != null && dealer.location!.isNotEmpty) dealer.location!,
    ].join(' · ');

    return Material(
      color: cs.surfaceContainerLow,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            border: Border.all(color: cs.outlineVariant.withValues(alpha: isDark ? 0.3 : 0.18)),
            borderRadius: BorderRadius.circular(16),
          ),
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: SizedBox(
                  width: 64,
                  height: 64,
                  child: thumb.isEmpty
                      ? ColoredBox(
                          color: _green.withValues(alpha: 0.12),
                          child: Center(
                            child: Text(
                              dealer.name.isNotEmpty ? dealer.name[0].toUpperCase() : '?',
                              style: const TextStyle(
                                color: _green,
                                fontWeight: FontWeight.w900,
                                fontSize: 24,
                              ),
                            ),
                          ),
                        )
                      : OptimizedNetworkImage(
                          url: thumb,
                          cacheWidth: 128,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => ColoredBox(
                            color: _green.withValues(alpha: 0.12),
                            child: const Icon(Icons.storefront_rounded, color: _green),
                          ),
                        ),
                ),
              ),
              const Gap(12),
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
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (dealer.isVerified)
                          const Padding(
                            padding: EdgeInsets.only(left: 4),
                            child: Icon(Icons.verified_rounded, size: 16, color: Color(0xFF10B981)),
                          ),
                      ],
                    ),
                    const Gap(4),
                    Text(
                      meta,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: cs.onSurfaceVariant,
                        height: 1.3,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (dealer.isOfficialPartner) ...[
                      const Gap(6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: cs.primary.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          'Official partner',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: cs.primary,
                            fontWeight: FontWeight.w700,
                            fontSize: 10,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: cs.onSurfaceVariant.withValues(alpha: 0.6)),
            ],
          ),
        ),
      ),
    );
  }
}

class _DealerRowSkeleton extends StatelessWidget {
  const _DealerRowSkeleton();

  @override
  Widget build(BuildContext context) {
    return Shimmer(
      child: Container(
        height: 88,
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(16),
        ),
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            SkeletonBox(width: 64, height: 64, borderRadius: BorderRadius.circular(14)),
            const Gap(12),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SkeletonBox(width: 140, height: 14),
                  Gap(8),
                  SkeletonBox(width: 200, height: 12),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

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
            Icon(Icons.storefront_outlined, size: 48, color: cs.onSurfaceVariant.withValues(alpha: 0.4)),
            const Gap(16),
            Text(
              'No showrooms found',
              style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
            ),
            const Gap(8),
            Text(
              hasActiveFilters
                  ? 'Try different filters or clear your search.'
                  : 'New dealers will appear here soon.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant),
            ),
            if (hasActiveFilters) ...[
              const Gap(16),
              FilledButton(
                onPressed: onClear,
                style: FilledButton.styleFrom(backgroundColor: _green),
                child: const Text('Clear filters'),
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

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Filter & sort', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
            const Gap(16),
            Text('Show', style: theme.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700)),
            const Gap(8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final f in _ShowroomFilter.values)
                  ChoiceChip(
                    label: Text(_filterName(f)),
                    selected: _filter == f,
                    onSelected: (_) => setState(() => _filter = f),
                  ),
              ],
            ),
            const Gap(16),
            Text('Sort by', style: theme.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700)),
            const Gap(8),
            for (final s in _ShowroomSort.values)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  _sort == s ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                  color: _sort == s ? _green : null,
                ),
                title: Text(_sortName(s)),
                onTap: () => setState(() => _sort = s),
              ),
            const Gap(8),
            FilledButton(
              onPressed: () => Navigator.pop(
                context,
                _SheetResult(filter: _filter, sort: _sort),
              ),
              style: FilledButton.styleFrom(backgroundColor: _green),
              child: const Text('Apply'),
            ),
            if (widget.hasActiveFilters)
              TextButton(
                onPressed: () => Navigator.pop(context, const _SheetResult(clear: true)),
                child: const Text('Clear all'),
              ),
          ],
        ),
      ),
    );
  }

  String _filterName(_ShowroomFilter f) {
    switch (f) {
      case _ShowroomFilter.all:
        return 'All';
      case _ShowroomFilter.verified:
        return 'Verified';
      case _ShowroomFilter.partner:
        return 'Partners';
    }
  }

  String _sortName(_ShowroomSort s) {
    switch (s) {
      case _ShowroomSort.latest:
        return 'Latest';
      case _ShowroomSort.inventory:
        return 'Most vehicles';
      case _ShowroomSort.name:
        return 'Name A–Z';
    }
  }
}

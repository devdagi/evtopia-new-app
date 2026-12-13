import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gap/gap.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/dealer_model.dart';
import '../providers/auth_provider.dart';
import '../providers/home_provider.dart';
import '../utils/force_refresh.dart';
import '../utils/image_url.dart';
import '../widgets/optimized_network_image.dart';
import '../widgets/skeleton_loader.dart';
import 'dealer_vehicle_detail_screen.dart';
import '../core/i18n/app_strings.dart';

const _green = Color(0xFF2E7D32);
const _greenDark = Color(0xFF1B5E20);

class DealerProfileScreen extends ConsumerStatefulWidget {
  const DealerProfileScreen({super.key, required this.slug});

  final String slug;

  @override
  ConsumerState<DealerProfileScreen> createState() => _DealerProfileScreenState();
}

class _DealerProfileScreenState extends ConsumerState<DealerProfileScreen> {
  DealerModel? _dealer;
  bool _loading = true;
  String? _error;
  final _searchCtrl = TextEditingController();
  String _vehicleSearch = '';
  String _category = 'all';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final dealer = await ref.read(dealerServiceProvider).getDealer(
            widget.slug,
            forceRefresh: true,
          );
      if (!mounted) return;
      setState(() {
        _dealer = dealer;
        _loading = false;
        if (dealer == null) _error = 'Showroom not found'.tr;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Failed to load showroom'.tr;
      });
    }
  }

  Future<void> _refresh() async {
    await ForceRefresh.clearImageCaches();
    await _load();
  }

  List<DealerInventoryItem> get _filteredInventory {
    final dealer = _dealer;
    if (dealer == null) return [];
    var items = dealer.inventory;
    if (_category != 'all') {
      items = items.where((item) => _categoryKey(item) == _category).toList();
    }
    if (_vehicleSearch.isNotEmpty) {
      final q = _vehicleSearch.toLowerCase();
      items = items
          .where((item) =>
              item.title.toLowerCase().contains(q) ||
              (item.model?.toLowerCase().contains(q) ?? false))
          .toList();
    }
    return items;
  }

  List<_CategoryOption> get _categories {
    final dealer = _dealer;
    if (dealer == null) return const [];
    final map = <String, String>{};
    for (final item in dealer.inventory) {
      final key = _categoryKey(item);
      map[key] = _categoryLabel(item);
    }
    return map.entries.map((e) => _CategoryOption(e.key, e.value)).toList()
      ..sort((a, b) => a.label.compareTo(b.label));
  }

  String _categoryKey(DealerInventoryItem item) =>
      item.category ?? item.categoryLabel ?? 'other';

  String _categoryLabel(DealerInventoryItem item) =>
      item.categoryLabel ?? item.category ?? 'Other'.tr;

  bool get _hasVehicleFilters => _vehicleSearch.isNotEmpty || _category != 'all';

  void _clearVehicleFilters() {
    _searchCtrl.clear();
    setState(() {
      _vehicleSearch = '';
      _category = 'all';
    });
  }

  Future<void> _call(String? phone) async {
    if (phone == null || phone.isEmpty) return;
    final uri = Uri(scheme: 'tel', path: phone);
    if (await canLaunchUrl(uri)) await launchUrl(uri);
  }

  Future<void> _email(String? email) async {
    if (email == null || email.isEmpty) return;
    final uri = Uri(scheme: 'mailto', path: email);
    if (await canLaunchUrl(uri)) await launchUrl(uri);
  }

  Future<void> _openMaps({
    double? lat,
    double? lng,
    String? address,
  }) async {
    Uri? uri;
    if (lat != null && lng != null) {
      uri = Uri.parse('https://www.google.com/maps/search/?api=1&query=$lat,$lng');
    } else if (address != null && address.trim().isNotEmpty) {
      uri = Uri.parse(
        'https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent(address.trim())}',
      );
    }
    if (uri == null) return;
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  Future<void> _openExternal(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  void _showGalleryPhoto(String url) {
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog.fullscreen(
        backgroundColor: Colors.black,
        child: Stack(
          children: [
            Center(
              child: InteractiveViewer(
                child: OptimizedNetworkImage(
                  url: imageUrl(url),
                  cacheWidth: 1200,
                  fit: BoxFit.contain,
                ),
              ),
            ),
            SafeArea(
              child: Align(
                alignment: Alignment.topRight,
                child: IconButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  icon: const Icon(Icons.close_rounded, color: Colors.white),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _openVehicle(DealerInventoryItem item) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => DealerVehicleDetailScreen(
          dealerSlug: widget.slug,
          vehicleSlug: item.slug,
        ),
      ),
    ).then((_) {
      if (mounted) _load();
    });
  }

  Future<void> _toggleFavorite(DealerInventoryItem item) async {
    if (!ref.read(authProvider).isAuthenticated) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text("Login to save EV's".tr)),
      );
      return;
    }
    try {
      await ref.read(homeServiceProvider).toggleDealerInventoryFavorite(item.id);
      if (!mounted) return;
      final dealer = _dealer;
      if (dealer == null) return;
      final isFav = !item.isFavorite;
      final favCount = (item.favoritesCount ?? 0) + (isFav ? 1 : -1);
      setState(() {
        _dealer = dealer.copyWith(
          inventory: dealer.inventory
              .map(
                (e) => e.id == item.id
                    ? e.copyWith(
                        isFavorite: isFav,
                        favoritesCount: favCount < 0 ? 0 : favCount,
                      )
                    : e,
              )
              .toList(),
        );
      });
      ref.invalidate(favoriteProductsProvider);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(body: _ProfileSkeleton());
    }

    if (_error != null || _dealer == null) {
      return Scaffold(
        appBar: AppBar(),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.storefront_outlined, size: 48, color: Colors.grey),
                const Gap(16),
                Text(_error ?? 'Showroom not found'.tr),
                const Gap(16),
                FilledButton(onPressed: _load, child: Text('Retry'.tr)),
              ],
            ),
          ),
        ),
      );
    }

    final dealer = _dealer!;
    final filtered = _filteredInventory;
    final aboutText = dealer.companyProfile?.trim() ?? '';
    final hasAbout = aboutText.isNotEmpty;
    final galleryItems = dealer.gallery
        .where((item) => item.url.trim().isNotEmpty)
        .toList(growable: false);
    final hasGallery = galleryItems.isNotEmpty;
    final hasBranches = dealer.branches.isNotEmpty;
    final hasInventory = dealer.inventory.isNotEmpty;

    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.surface,
      body: RefreshIndicator(
        color: _green,
        onRefresh: _refresh,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
          slivers: [
            SliverToBoxAdapter(
              child: _ProfileHeader(
                dealer: dealer,
                onCall: () => _call(dealer.contactPhone),
                onEmail: () => _email(dealer.contactEmail),
                onDirections: () => _openMaps(
                  lat: dealer.latitude,
                  lng: dealer.longitude,
                  address: dealer.location,
                ),
                onBack: () => Navigator.of(context).maybePop(),
              ),
            ),
            if (hasAbout)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  child: _AboutCard(text: aboutText),
                ),
              ),
            if (hasBranches)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  child: _BranchesSection(
                    branches: dealer.branches,
                    onCall: _call,
                    onDirections: (branch) => _openMaps(
                      lat: branch.latitude,
                      lng: branch.longitude,
                      address: branch.address,
                    ),
                  ),
                ),
              ),
            if (hasGallery)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  child: _GallerySection(
                    items: galleryItems,
                    onPhotoTap: _showGalleryPhoto,
                    onVideoTap: _openExternal,
                  ),
                ),
              ),
            if (hasInventory) ...[
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  child: _VehicleFilters(
                    searchCtrl: _searchCtrl,
                    categories: _categories,
                    selectedCategory: _category,
                    totalCount: dealer.inventory.length,
                    filteredCount: filtered.length,
                    hasFilters: _hasVehicleFilters,
                    onSearchChanged: (value) => setState(() => _vehicleSearch = value.trim()),
                    onCategorySelected: (value) => setState(() => _category = value),
                    onClear: _clearVehicleFilters,
                  ),
                ),
              ),
              if (filtered.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: _InventoryEmpty(
                    hasInventory: true,
                    hasFilters: _hasVehicleFilters,
                    onClear: _clearVehicleFilters,
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                  sliver: SliverGrid(
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      mainAxisSpacing: 14,
                      crossAxisSpacing: 14,
                      childAspectRatio: 0.68,
                    ),
                    delegate: SliverChildBuilderDelegate(
                      (context, index) => _VehicleCard(
                        item: filtered[index],
                        onTap: () => _openVehicle(filtered[index]),
                        onFavorite: () => _toggleFavorite(filtered[index]),
                      ),
                      childCount: filtered.length,
                    ),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ProfileHeader extends StatefulWidget {
  const _ProfileHeader({
    required this.dealer,
    required this.onCall,
    required this.onEmail,
    required this.onDirections,
    required this.onBack,
  });

  final DealerModel dealer;
  final VoidCallback onCall;
  final VoidCallback onEmail;
  final VoidCallback onDirections;
  final VoidCallback onBack;

  @override
  State<_ProfileHeader> createState() => _ProfileHeaderState();
}

class _ProfileHeaderState extends State<_ProfileHeader> {
  @override
  Widget build(BuildContext context) {
    final dealer = widget.dealer;
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final cover = imageUrl(dealer.cover);
    final logo = imageUrl(dealer.logo);
    final topPad = MediaQuery.paddingOf(context).top;
    final hasCall = dealer.contactPhone != null && dealer.contactPhone!.isNotEmpty;
    final hasEmail = dealer.contactEmail != null && dealer.contactEmail!.isNotEmpty;
    final hasDirections = (dealer.latitude != null && dealer.longitude != null) ||
        (dealer.location != null && dealer.location!.isNotEmpty);
    final openLabel = dealer.primaryBranch?.openStatusLabel;
    final openNow = dealer.primaryBranch?.isOpenNow;

    final badgeChips = <Widget>[
      if (dealer.isOfficialPartner)
        _StatusChip(
          label: 'Official Partner'.tr,
          icon: Icons.handshake_rounded,
          tone: _ChipTone.partner,
        ),
      for (final badge in dealer.badges)
        if (badge.slug != 'verified_dealer' &&
            badge.slug != 'official_partner' &&
            (badge.name).trim().isNotEmpty)
          _StatusChip(
            label: badge.name,
            icon: _iconForBadgeSlug(badge.slug),
            tone: _ChipTone.badge,
          ),
      if (openLabel != null)
        _StatusChip(
          label: openNow == true ? 'Open now'.tr : 'Closed'.tr,
          icon: openNow == true ? Icons.schedule_rounded : Icons.schedule_outlined,
          tone: openNow == true ? _ChipTone.open : _ChipTone.closed,
        ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 246,
          child: Stack(
            children: [
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: 200,
                child: cover.isEmpty
                    ? DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: isDark
                                ? [const Color(0xFF14532D), const Color(0xFF0F172A)]
                                : [const Color(0xFF2E7D32), const Color(0xFF0F3D1E)],
                          ),
                        ),
                        child: Center(
                          child: Icon(
                            Icons.storefront_rounded,
                            size: 72,
                            color: Colors.white.withValues(alpha: 0.18),
                          ),
                        ),
                      )
                    : OptimizedNetworkImage(
                        url: cover,
                        cacheWidth: 1000,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => ColoredBox(color: cs.surfaceContainerHighest),
                      ),
              ),
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: 200,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.black.withValues(alpha: 0.45),
                        Colors.black.withValues(alpha: 0.1),
                        cs.surface,
                      ],
                      stops: const [0, 0.45, 1],
                    ),
                  ),
                ),
              ),
              Positioned(
                top: topPad + 8,
                left: 12,
                child: _CircleIconButton(
                  icon: Icons.arrow_back_ios_new_rounded,
                  onTap: widget.onBack,
                ),
              ),
              Positioned(
                left: 16,
                right: 16,
                bottom: 0,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Container(
                      width: 92,
                      height: 92,
                      decoration: BoxDecoration(
                        color: cs.surface,
                        shape: BoxShape.circle,
                        border: Border.all(color: cs.surface, width: 4),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.16),
                            blurRadius: 18,
                            offset: const Offset(0, 8),
                          ),
                        ],
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: logo.isEmpty
                          ? Center(
                              child: Text(
                                dealer.name.isNotEmpty ? dealer.name[0].toUpperCase() : '?',
                                style: const TextStyle(
                                  fontSize: 34,
                                  fontWeight: FontWeight.w900,
                                  color: _green,
                                ),
                              ),
                            )
                          : OptimizedNetworkImage(url: logo, cacheWidth: 184, fit: BoxFit.cover),
                    ),
                    if (hasCall || hasEmail || hasDirections) ...[
                      const Gap(10),
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: _ProfileContactActions(
                          hasCall: hasCall,
                          hasEmail: hasEmail,
                          hasDirections: hasDirections,
                          onCall: widget.onCall,
                          onEmail: widget.onEmail,
                          onDirections: widget.onDirections,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
        const Gap(12),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Flexible(
                    child: Text(
                      dealer.name,
                      style: TextStyle(
                        fontFamily: 'Mulish',
                        fontSize: 28,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.8,
                        height: 1.12,
                        color: cs.onSurface,
                      ),
                    ),
                  ),
                  if (dealer.isVerified) ...[
                    const Gap(6),
                    const Icon(
                      Icons.verified_rounded,
                      color: Color(0xFF1D9BF0),
                      size: 24,
                    ),
                  ],
                ],
              ),
              const Gap(4),
              Text(
                '{name} Digital Showroom'.trf({'name': dealer.name}),
                style: const TextStyle(
                  fontFamily: 'Mulish',
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.1,
                  color: _green,
                  height: 1.25,
                ),
              ),
              if (badgeChips.isNotEmpty) ...[
                const Gap(10),
                SizedBox(
                  height: 30,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: badgeChips.length,
                    separatorBuilder: (_, __) => const Gap(6),
                    itemBuilder: (_, i) => badgeChips[i],
                  ),
                ),
              ],
              if (dealer.location != null && dealer.location!.isNotEmpty) ...[
                const Gap(10),
                Row(
                  children: [
                    Icon(Icons.location_on_rounded, size: 16, color: cs.onSurfaceVariant),
                    const Gap(4),
                    Expanded(
                      child: Text(
                        dealer.location!,
                        style: theme.textTheme.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
                      ),
                    ),
                  ],
                ),
              ],
              const Gap(8),
            ],
          ),
        ),
      ],
    );
  }
}

IconData _iconForBadgeSlug(String slug) {
  switch (slug) {
    case 'official_partner':
      return Icons.handshake_rounded;
    case 'inspection_partner':
      return Icons.manage_search_rounded;
    case 'warranty_certified':
      return Icons.verified_outlined;
    case 'certified_vehicles':
      return Icons.directions_car_filled_rounded;
    case 'insurance_partner':
      return Icons.umbrella_rounded;
    case 'financing_available':
      return Icons.payments_rounded;
    case 'ev_expert':
      return Icons.bolt_rounded;
    case 'charging_support':
      return Icons.ev_station_rounded;
    case 'service_center':
      return Icons.build_rounded;
    case 'battery_check_certified':
      return Icons.battery_charging_full_rounded;
    default:
      return Icons.workspace_premium_rounded;
  }
}

class _ProfileContactActions extends StatefulWidget {
  const _ProfileContactActions({
    required this.hasCall,
    required this.hasEmail,
    required this.hasDirections,
    required this.onCall,
    required this.onEmail,
    required this.onDirections,
  });

  final bool hasCall;
  final bool hasEmail;
  final bool hasDirections;
  final VoidCallback onCall;
  final VoidCallback onEmail;
  final VoidCallback onDirections;

  @override
  State<_ProfileContactActions> createState() => _ProfileContactActionsState();
}

class _ProfileContactActionsState extends State<_ProfileContactActions>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _expand;
  bool _open = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 280),
    );
    _expand = CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _toggle() {
    setState(() => _open = !_open);
    if (_open) {
      _controller.forward();
    } else {
      _controller.reverse();
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final actions = <({IconData icon, VoidCallback onTap, String tip})>[
      if (widget.hasCall) (icon: Icons.call_rounded, onTap: widget.onCall, tip: 'Call'.tr),
      if (widget.hasEmail) (icon: Icons.email_outlined, onTap: widget.onEmail, tip: 'Email'.tr),
      if (widget.hasDirections)
        (icon: Icons.directions_rounded, onTap: widget.onDirections, tip: 'Map'.tr),
    ];

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Material(
          color: _open ? cs.surfaceContainerHighest : _green,
          shape: const CircleBorder(),
          elevation: 3,
          shadowColor: Colors.black38,
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: _toggle,
            child: SizedBox(
              width: 44,
              height: 44,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                child: Icon(
                  _open ? Icons.close_rounded : Icons.contact_phone_rounded,
                  key: ValueKey(_open),
                  color: _open ? cs.onSurface : Colors.white,
                  size: 20,
                ),
              ),
            ),
          ),
        ),
        SizeTransition(
          sizeFactor: _expand,
          axis: Axis.horizontal,
          alignment: Alignment.centerLeft,
          child: FadeTransition(
            opacity: _expand,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final action in actions) ...[
                  const Gap(8),
                  _MiniContactBtn(
                    icon: action.icon,
                    tooltip: action.tip,
                    onTap: action.onTap,
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _MiniContactBtn extends StatelessWidget {
  const _MiniContactBtn({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: _green.withValues(alpha: 0.12),
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
            width: 42,
            height: 42,
            child: Icon(icon, color: _green, size: 18),
          ),
        ),
      ),
    );
  }
}

class _CircleIconButton extends StatelessWidget {
  const _CircleIconButton({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ClipOval(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
        child: Material(
          color: Colors.black.withValues(alpha: 0.35),
          child: InkWell(
            onTap: onTap,
            child: SizedBox(
              width: 40,
              height: 40,
              child: Icon(icon, color: Colors.white, size: 18),
            ),
          ),
        ),
      ),
    );
  }
}

enum _ChipTone { normal, partner, badge, open, closed }

class _StatusChip extends StatelessWidget {
  const _StatusChip({
    required this.label,
    required this.icon,
    this.tone = _ChipTone.normal,
  });

  final String label;
  final IconData icon;
  final _ChipTone tone;

  @override
  Widget build(BuildContext context) {
    final Color bg;
    final Color fg;
    switch (tone) {
      case _ChipTone.partner:
        bg = const Color(0xFFFFF8E1);
        fg = const Color(0xFFB45309);
      case _ChipTone.badge:
        bg = const Color(0xFFE8F5E9);
        fg = _greenDark;
      case _ChipTone.open:
        bg = const Color(0xFFE8F5E9);
        fg = _greenDark;
      case _ChipTone.closed:
        bg = const Color(0xFFFFEBEE);
        fg = const Color(0xFFC62828);
      case _ChipTone.normal:
        bg = _green.withValues(alpha: 0.12);
        fg = _green;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: fg.withValues(alpha: 0.18)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: fg),
          const Gap(5),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            softWrap: false,
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: fg),
          ),
        ],
      ),
    );
  }
}

class _AboutCard extends StatefulWidget {
  const _AboutCard({required this.text});

  final String text;

  @override
  State<_AboutCard> createState() => _AboutCardState();
}

class _AboutCardState extends State<_AboutCard> {
  static const _collapsedMaxLines = 4;
  static const _expandCharThreshold = 160;

  bool _expanded = false;

  bool get _needsToggle => widget.text.trim().length > _expandCharThreshold;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final bodyStyle = theme.textTheme.bodyMedium?.copyWith(
      height: 1.55,
      color: cs.onSurfaceVariant,
    );

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.28)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: _green.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.info_outline_rounded, color: _green, size: 18),
              ),
              const Gap(10),
              Text(
                'About the showroom'.tr,
                style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w900),
              ),
            ],
          ),
          const Gap(12),
          AnimatedCrossFade(
            firstChild: Text(
              widget.text,
              style: bodyStyle,
              maxLines: _collapsedMaxLines,
              overflow: TextOverflow.ellipsis,
            ),
            secondChild: Text(widget.text, style: bodyStyle),
            crossFadeState:
                _expanded ? CrossFadeState.showSecond : CrossFadeState.showFirst,
            duration: const Duration(milliseconds: 220),
            sizeCurve: Curves.easeInOut,
          ),
          if (_needsToggle) ...[
            const Gap(8),
            GestureDetector(
              onTap: () => setState(() => _expanded = !_expanded),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    _expanded ? 'Show less'.tr : 'Read more'.tr,
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: _green,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const Gap(2),
                  Icon(
                    _expanded ? Icons.expand_less_rounded : Icons.expand_more_rounded,
                    size: 18,
                    color: _green,
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _BranchesSection extends StatefulWidget {
  const _BranchesSection({
    required this.branches,
    required this.onCall,
    required this.onDirections,
  });

  final List<DealerBranch> branches;
  final Future<void> Function(String? phone) onCall;
  final void Function(DealerBranch branch) onDirections;

  @override
  State<_BranchesSection> createState() => _BranchesSectionState();
}

class _BranchesSectionState extends State<_BranchesSection> {
  late final PageController _pageController;
  int _index = 0;

  @override
  void initState() {
    super.initState();
    _pageController = PageController(viewportFraction: 0.92);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final branches = widget.branches;
    final useSlider = branches.length > 1;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: _green.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.store_mall_directory_rounded, color: _green, size: 18),
            ),
            const Gap(10),
            Expanded(
              child: Text(
                'Branches'.tr,
                style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900),
              ),
            ),
            if (useSlider)
              Text(
                '${_index + 1}/${branches.length}',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: _green,
                  fontWeight: FontWeight.w800,
                ),
              ),
          ],
        ),
        const Gap(12),
        if (!useSlider)
          _BranchCard(
            branch: branches.first,
            onCall: () => widget.onCall(branches.first.phone),
            onDirections: () => widget.onDirections(branches.first),
          )
        else ...[
          SizedBox(
            height: 168,
            child: PageView.builder(
              controller: _pageController,
              itemCount: branches.length,
              onPageChanged: (i) => setState(() => _index = i),
              itemBuilder: (context, i) {
                final branch = branches[i];
                return Padding(
                  padding: EdgeInsets.only(right: i == branches.length - 1 ? 0 : 10),
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: _BranchCard(
                      branch: branch,
                      scrollable: true,
                      onCall: () => widget.onCall(branch.phone),
                      onDirections: () => widget.onDirections(branch),
                    ),
                  ),
                );
              },
            ),
          ),
          const Gap(10),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(branches.length, (i) {
              final active = i == _index;
              return AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                margin: const EdgeInsets.symmetric(horizontal: 3),
                width: active ? 18 : 7,
                height: 7,
                decoration: BoxDecoration(
                  color: active ? _green : cs.outlineVariant.withValues(alpha: 0.7),
                  borderRadius: BorderRadius.circular(999),
                ),
              );
            }),
          ),
        ],
      ],
    );
  }
}

class _BranchCard extends StatefulWidget {
  const _BranchCard({
    required this.branch,
    required this.onCall,
    required this.onDirections,
    this.scrollable = false,
  });

  final DealerBranch branch;
  final VoidCallback onCall;
  final VoidCallback onDirections;
  final bool scrollable;

  @override
  State<_BranchCard> createState() => _BranchCardState();
}

class _BranchCardState extends State<_BranchCard> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final branch = widget.branch;
    final hours = branch.weeklyHours;
    final open = branch.isOpenNow;
    final hasPhone = branch.phone != null && branch.phone!.isNotEmpty;
    final hasMap = (branch.latitude != null && branch.longitude != null) ||
        (branch.address != null && branch.address!.isNotEmpty);

    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          branch.name,
                          style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w900),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (branch.isPrimary) ...[
                        const Gap(8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: _green.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            'Primary'.tr,
                            style: TextStyle(
                              color: _green,
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  if (branch.openStatusLabel != null) ...[
                    const Gap(4),
                    Text(
                      branch.openStatusLabel!,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: open == true ? _green : cs.onSurfaceVariant,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
        if (branch.address != null && branch.address!.isNotEmpty) ...[
          const Gap(8),
          Text(
            branch.address!,
            style: theme.textTheme.bodyMedium?.copyWith(color: cs.onSurfaceVariant, height: 1.35),
            maxLines: widget.scrollable && !_expanded ? 2 : null,
            overflow: widget.scrollable && !_expanded ? TextOverflow.ellipsis : null,
          ),
        ],
        if (hasPhone || hasMap) ...[
          const Gap(12),
          Row(
            children: [
              if (hasPhone)
                Flexible(
                  child: TextButton.icon(
                    onPressed: widget.onCall,
                    icon: const Icon(Icons.call_rounded, size: 16),
                    label: Text(
                      branch.phone!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    style: TextButton.styleFrom(
                      foregroundColor: _green,
                      visualDensity: VisualDensity.compact,
                    ),
                  ),
                ),
              if (hasMap)
                TextButton.icon(
                  onPressed: widget.onDirections,
                  icon: const Icon(Icons.directions_rounded, size: 16),
                  label: Text('Directions'.tr),
                  style: TextButton.styleFrom(
                    foregroundColor: _green,
                    visualDensity: VisualDensity.compact,
                  ),
                ),
            ],
          ),
        ],
        if (hours.isNotEmpty) ...[
          const Gap(4),
          InkWell(
            onTap: () => setState(() => _expanded = !_expanded),
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                children: [
                  Text(
                    'Weekly hours'.tr,
                    style: theme.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w800),
                  ),
                  const Spacer(),
                  Icon(
                    _expanded ? Icons.expand_less_rounded : Icons.expand_more_rounded,
                    color: cs.onSurfaceVariant,
                  ),
                ],
              ),
            ),
          ),
          if (_expanded)
            ...hours.map((row) {
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        row.label,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontWeight: row.isToday ? FontWeight.w900 : FontWeight.w600,
                          color: row.isToday ? _green : cs.onSurface,
                        ),
                      ),
                    ),
                    Text(
                      row.closed
                          ? 'Closed'.tr
                          : '${row.open ?? '--'} – ${row.close ?? '--'}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: row.isToday ? FontWeight.w800 : FontWeight.w500,
                        color: row.closed
                            ? const Color(0xFFC62828)
                            : (row.isToday ? _greenDark : cs.onSurfaceVariant),
                      ),
                    ),
                  ],
                ),
              );
            }),
        ],
      ],
    );

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.28)),
      ),
      child: widget.scrollable
          ? SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              child: content,
            )
          : content,
    );
  }
}

class _GallerySection extends StatelessWidget {
  const _GallerySection({
    required this.items,
    required this.onPhotoTap,
    required this.onVideoTap,
  });

  final List<DealerGalleryItem> items;
  final void Function(String url) onPhotoTap;
  final void Function(String url) onVideoTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: _green.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.photo_library_outlined, color: _green, size: 18),
            ),
            const Gap(10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Gallery'.tr,
                    style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900),
                  ),
                  Text(
                    'Photos & videos from the showroom'.tr,
                    style: theme.textTheme.labelSmall?.copyWith(color: cs.onSurfaceVariant),
                  ),
                ],
              ),
            ),
          ],
        ),
        const Gap(12),
        SizedBox(
          height: 132,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: items.length,
            separatorBuilder: (_, __) => const Gap(10),
            itemBuilder: (context, index) {
              final item = items[index];
              final url = imageUrl(item.url);
              return GestureDetector(
                onTap: () {
                  if (item.isVideo) {
                    onVideoTap(item.url);
                  } else {
                    onPhotoTap(item.url);
                  }
                },
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: SizedBox(
                    width: index == 0 ? 210 : 150,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        if (item.isVideo)
                          ColoredBox(
                            color: const Color(0xFF0F3D1E),
                            child: Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.play_circle_fill_rounded,
                                    color: Colors.white.withValues(alpha: 0.92),
                                    size: 42,
                                  ),
                                  const Gap(6),
                                  Text(
                                    'Watch video'.tr,
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w800,
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          )
                        else
                          OptimizedNetworkImage(
                            url: url,
                            cacheWidth: 420,
                            fit: BoxFit.cover,
                          ),
                        if (!item.isVideo)
                          Positioned(
                            left: 0,
                            right: 0,
                            bottom: 0,
                            child: Container(
                              height: 40,
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [
                                    Colors.transparent,
                                    Colors.black.withValues(alpha: 0.35),
                                  ],
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _CategoryOption {
  const _CategoryOption(this.key, this.label);
  final String key;
  final String label;
}

class _VehicleFilters extends StatefulWidget {
  const _VehicleFilters({
    required this.searchCtrl,
    required this.categories,
    required this.selectedCategory,
    required this.totalCount,
    required this.filteredCount,
    required this.hasFilters,
    required this.onSearchChanged,
    required this.onCategorySelected,
    required this.onClear,
  });

  final TextEditingController searchCtrl;
  final List<_CategoryOption> categories;
  final String selectedCategory;
  final int totalCount;
  final int filteredCount;
  final bool hasFilters;
  final ValueChanged<String> onSearchChanged;
  final ValueChanged<String> onCategorySelected;
  final VoidCallback onClear;

  @override
  State<_VehicleFilters> createState() => _VehicleFiltersState();
}

class _VehicleFiltersState extends State<_VehicleFilters> {
  @override
  void initState() {
    super.initState();
    widget.searchCtrl.addListener(_rebuild);
  }

  @override
  void dispose() {
    widget.searchCtrl.removeListener(_rebuild);
    super.dispose();
  }

  void _rebuild() => setState(() {});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: _green.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.grid_view_rounded, color: _green, size: 18),
            ),
            const Gap(10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Products'.tr,
                    style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900),
                  ),
                  Text(
                    'Browse products in this digital showroom'.tr,
                    style: theme.textTheme.labelSmall?.copyWith(color: cs.onSurfaceVariant),
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: _green.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                widget.hasFilters
                    ? '${widget.filteredCount}/${widget.totalCount}'
                    : '${widget.totalCount}',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: _greenDark,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
            if (widget.hasFilters) ...[
              const Gap(4),
              TextButton(
                onPressed: widget.onClear,
                style: TextButton.styleFrom(
                  foregroundColor: _green,
                  visualDensity: VisualDensity.compact,
                ),
                child: Text('Clear'.tr),
              ),
            ],
          ],
        ),
        const Gap(14),
        TextField(
          controller: widget.searchCtrl,
          onChanged: widget.onSearchChanged,
          decoration: InputDecoration(
            hintText: 'Search products'.tr,
            prefixIcon: const Icon(Icons.search_rounded, size: 22, color: _green),
            suffixIcon: widget.searchCtrl.text.isNotEmpty
                ? IconButton(
                    icon: const Icon(Icons.close_rounded, size: 20),
                    onPressed: () {
                      widget.searchCtrl.clear();
                      widget.onSearchChanged('');
                    },
                  )
                : null,
            isDense: true,
            filled: true,
            fillColor: cs.surfaceContainerHighest.withValues(alpha: 0.55),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide.none,
            ),
          ),
        ),
        if (widget.categories.length > 1) ...[
          const Gap(12),
          SizedBox(
            height: 36,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                _FilterChip(
                  label: 'All'.tr,
                  selected: widget.selectedCategory == 'all',
                  onTap: () => widget.onCategorySelected('all'),
                ),
                const Gap(8),
                for (final cat in widget.categories) ...[
                  _FilterChip(
                    label: cat.label,
                    selected: widget.selectedCategory == cat.key,
                    onTap: () => widget.onCategorySelected(cat.key),
                  ),
                  const Gap(8),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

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
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: selected ? Colors.white : cs.onSurface,
            ),
          ),
        ),
      ),
    );
  }
}

class _VehicleCard extends StatelessWidget {
  const _VehicleCard({
    required this.item,
    required this.onTap,
    required this.onFavorite,
  });

  final DealerInventoryItem item;
  final VoidCallback onTap;
  final VoidCallback onFavorite;

  String _compactCount(int value) =>
      value > 999 ? '${(value / 1000).toStringAsFixed(1)}k' : '$value';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final url = imageUrl(item.thumbnailUrl);
    final category = (item.categoryLabel ?? item.category ?? 'EV').toUpperCase();
    final title = [
      if (item.model != null && item.model!.isNotEmpty) item.model,
      if (item.model == null || item.model!.isEmpty) item.title,
    ].whereType<String>().join(' ').trim();
    final displayTitle = title.isNotEmpty ? title : item.title;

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
                  Positioned(
                    top: 6,
                    right: 6,
                    child: GestureDetector(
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
                          item.isFavorite
                              ? Icons.favorite_rounded
                              : Icons.favorite_border_rounded,
                          size: 16,
                          color: item.isFavorite
                              ? const Color(0xFFE53935)
                              : cs.onSurfaceVariant.withValues(alpha: 0.5),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    bottom: 4,
                    left: 6,
                    right: 6,
                    child: Row(
                      children: [
                        if (item.viewsCount != null && item.viewsCount! > 0) ...[
                          const Icon(Icons.visibility_rounded, size: 11, color: Colors.white70),
                          const SizedBox(width: 3),
                          Text(
                            _compactCount(item.viewsCount!),
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(width: 8),
                        ],
                        if (item.favoritesCount != null && item.favoritesCount! > 0) ...[
                          const Icon(Icons.favorite_rounded, size: 11, color: Color(0xFFEF9A9A)),
                          const SizedBox(width: 3),
                          Text(
                            _compactCount(item.favoritesCount!),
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
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    category,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: _green,
                      fontWeight: FontWeight.w900,
                      fontSize: 9,
                      letterSpacing: 0.6,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    displayTitle,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      fontSize: 13,
                      letterSpacing: -0.3,
                      height: 1.2,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (item.title != displayTitle) ...[
                    const SizedBox(height: 3),
                    Text(
                      item.title,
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
                  Wrap(
                    spacing: 4,
                    runSpacing: 4,
                    children: [
                      if (item.drivingRange != null)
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
                                '${item.drivingRange!.toStringAsFixed(0)} km',
                                style: const TextStyle(
                                  color: _greenDark,
                                  fontSize: 9,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      if (item.year != null)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: cs.surfaceContainerHighest.withValues(alpha: 0.5),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            '${item.year}',
                            style: TextStyle(
                              color: cs.onSurfaceVariant,
                              fontSize: 9,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      if (item.batteryCapacity != null)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: cs.surfaceContainerHighest.withValues(alpha: 0.5),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            '${item.batteryCapacity!.toStringAsFixed(0)} kWh',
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
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Expanded(
                        child: Text(
                          item.price != null ? formatPrice(item.price!) : 'Ask price'.tr,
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
                      if (item.price != null)
                        Text(
                          ' ETB'.tr,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: _green,
                            fontWeight: FontWeight.w900,
                            fontSize: 9,
                          ),
                        ),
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

class _InventoryEmpty extends StatelessWidget {
  const _InventoryEmpty({
    required this.hasInventory,
    required this.hasFilters,
    required this.onClear,
  });

  final bool hasInventory;
  final bool hasFilters;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.directions_car_outlined, size: 44, color: cs.onSurfaceVariant.withValues(alpha: 0.4)),
          const Gap(12),
          Text(
            hasInventory ? 'No products match your filters'.tr : 'No products listed yet'.tr,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
            textAlign: TextAlign.center,
          ),
          if (hasFilters) ...[
            const Gap(12),
            FilledButton(onPressed: onClear, child: Text('Clear filters'.tr)),
          ],
        ],
      ),
    );
  }
}

class _ProfileSkeleton extends StatelessWidget {
  const _ProfileSkeleton();

  @override
  Widget build(BuildContext context) {
    return Shimmer(
      child: CustomScrollView(
        physics: const NeverScrollableScrollPhysics(),
        slivers: [
          SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SkeletonBox(height: 200),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 52, 16, 16),
                  child: Row(
                    children: [
                      SkeletonBox(width: 92, height: 92, borderRadius: BorderRadius.circular(999)),
                      const Gap(14),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SkeletonBox(width: 80, height: 12),
                            Gap(8),
                            SkeletonBox(width: 180, height: 20),
                            Gap(8),
                            SkeletonBox(width: 140, height: 12),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const Gap(16),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 16),
                  child: SkeletonBox(height: 50, borderRadius: BorderRadius.all(Radius.circular(16))),
                ),
              ],
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.all(16),
            sliver: SliverGrid(
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                childAspectRatio: 0.68,
              ),
              delegate: SliverChildBuilderDelegate(
                (_, __) => SkeletonBox(borderRadius: BorderRadius.circular(16)),
                childCount: 4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
    final t = _Tone(context);

    if (_loading) {
      return Scaffold(backgroundColor: t.bg, body: const _ProfileSkeleton());
    }

    if (_error != null || _dealer == null) {
      return Scaffold(
        backgroundColor: t.bg,
        appBar: AppBar(backgroundColor: t.bg, surfaceTintColor: Colors.transparent),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 84,
                  height: 84,
                  decoration: BoxDecoration(color: t.accent.withValues(alpha: 0.12), shape: BoxShape.circle),
                  child: Icon(Icons.storefront_rounded, size: 38, color: t.accent),
                ),
                const Gap(18),
                Text(
                  _error ?? 'Showroom not found'.tr,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: t.text, fontSize: 17, fontWeight: FontWeight.w800),
                ),
                const Gap(18),
                FilledButton.icon(
                  onPressed: _load,
                  style: FilledButton.styleFrom(
                    backgroundColor: t.accent,
                    foregroundColor: t.onAccent,
                    shape: const StadiumBorder(),
                    padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 13),
                  ),
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: Text('Retry'.tr),
                ),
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
    final bottom = MediaQuery.paddingOf(context).bottom;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: t.bg,
        body: RefreshIndicator(
          color: t.accent,
          edgeOffset: MediaQuery.paddingOf(context).top,
          onRefresh: _refresh,
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
            slivers: [
              SliverToBoxAdapter(
                child: _ProfileHeader(
                  dealer: dealer,
                  galleryCount: galleryItems.length,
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
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 18),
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
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 18),
                    child: _GallerySection(
                      items: galleryItems,
                      onPhotoTap: _showGalleryPhoto,
                      onVideoTap: _openExternal,
                    ),
                  ),
                ),
              if (!hasInventory)
                SliverToBoxAdapter(
                  child: _InventoryEmpty(hasInventory: false, hasFilters: false, onClear: _clearVehicleFilters),
                ),
              if (hasInventory) ...[
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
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
                    padding: EdgeInsets.fromLTRB(16, 0, 16, 28 + bottom),
                    sliver: SliverGrid(
                      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 2,
                        mainAxisSpacing: 14,
                        crossAxisSpacing: 14,
                        // Fixed height so the text never overflows on narrow phones.
                        mainAxisExtent: 276,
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
      ),
    );
  }
}

// ─────────────────────────── Look ───────────────────────────

/// Colours shared with Digital Showroom and Ecosystem Apps (light / dark).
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

/// Title row used by every section: icon tile, title, optional line and trailing.
class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.icon, required this.title, this.subtitle, this.trailing});

  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final t = _Tone(context);
    return Row(
      children: [
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(color: t.accent.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(12)),
          child: Icon(icon, color: t.accent, size: 19),
        ),
        const Gap(12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(color: t.text, fontSize: 17, fontWeight: FontWeight.w800, letterSpacing: -0.3),
              ),
              if (subtitle != null) ...[
                const Gap(1),
                Text(subtitle!, style: TextStyle(color: t.muted, fontSize: 12.5)),
              ],
            ],
          ),
        ),
        if (trailing != null) trailing!,
      ],
    );
  }
}

/// White rounded card used for each section's body.
class _Panel extends StatelessWidget {
  const _Panel({required this.child, this.padding = const EdgeInsets.all(18)});

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final t = _Tone(context);
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: t.card,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: t.line),
        boxShadow: t.shadow,
      ),
      child: child,
    );
  }
}

// ─────────────────────────── Header ───────────────────────────

class _ProfileHeader extends StatelessWidget {
  const _ProfileHeader({
    required this.dealer,
    required this.galleryCount,
    required this.onCall,
    required this.onEmail,
    required this.onDirections,
    required this.onBack,
  });

  final DealerModel dealer;
  final int galleryCount;
  final VoidCallback onCall;
  final VoidCallback onEmail;
  final VoidCallback onDirections;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final t = _Tone(context);
    final cover = imageUrl(dealer.cover);
    final logo = imageUrl(dealer.logo);
    final topPad = MediaQuery.paddingOf(context).top;
    final coverHeight = topPad + 210;
    final hasCall = dealer.contactPhone != null && dealer.contactPhone!.isNotEmpty;
    final hasEmail = dealer.contactEmail != null && dealer.contactEmail!.isNotEmpty;
    final hasDirections = (dealer.latitude != null && dealer.longitude != null) ||
        (dealer.location != null && dealer.location!.isNotEmpty);
    final openLabel = dealer.primaryBranch?.openStatusLabel;
    final openNow = dealer.primaryBranch?.isOpenNow;

    final badgeChips = <Widget>[
      if (openLabel != null)
        _StatusChip(
          label: openLabel,
          icon: Icons.schedule_rounded,
          tone: openNow == true ? _ChipTone.open : _ChipTone.closed,
        ),
      if (dealer.isOfficialPartner)
        _StatusChip(label: 'Official Partner'.tr, icon: Icons.handshake_rounded, tone: _ChipTone.partner),
      if (dealer.isVerified)
        _StatusChip(label: 'Verified'.tr, icon: Icons.verified_rounded, tone: _ChipTone.badge),
      for (final badge in dealer.badges)
        if (badge.slug != 'verified_dealer' && badge.slug != 'official_partner' && badge.name.trim().isNotEmpty)
          _StatusChip(label: badge.name, icon: _iconForBadgeSlug(badge.slug), tone: _ChipTone.badge),
    ];

    final placeholder = DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF0E1A14), Color(0xFF12301F), Color(0xFF16A05A)],
          stops: [0, 0.55, 1],
        ),
      ),
      child: Center(
        child: Icon(Icons.storefront_rounded, size: 72, color: Colors.white.withValues(alpha: 0.18)),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: coverHeight + 44,
          child: Stack(
            children: [
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: coverHeight,
                child: ClipRRect(
                  borderRadius: const BorderRadius.vertical(bottom: Radius.circular(32)),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      cover.isEmpty
                          ? placeholder
                          : OptimizedNetworkImage(
                              url: cover,
                              cacheWidth: 1000,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => placeholder,
                            ),
                      DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Colors.black.withValues(alpha: 0.45),
                              Colors.transparent,
                              Colors.black.withValues(alpha: 0.35),
                            ],
                            stops: const [0, 0.45, 1],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Positioned(
                top: topPad + 10,
                left: 16,
                child: _GlassButton(icon: Icons.arrow_back_rounded, onTap: onBack),
              ),
              // Logo hanging over the bottom of the cover.
              Positioned(
                left: 20,
                bottom: 0,
                child: Container(
                  width: 96,
                  height: 96,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(28),
                    border: Border.all(color: t.bg, width: 4),
                    boxShadow: [
                      BoxShadow(color: Colors.black.withValues(alpha: 0.18), blurRadius: 18, offset: const Offset(0, 8)),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(24),
                    child: logo.isEmpty
                        ? Center(
                            child: Text(
                              dealer.name.isNotEmpty ? dealer.name[0].toUpperCase() : '?',
                              style: TextStyle(fontSize: 36, fontWeight: FontWeight.w900, color: t.accent),
                            ),
                          )
                        : OptimizedNetworkImage(url: logo, cacheWidth: 200, fit: BoxFit.cover),
                  ),
                ),
              ),
            ],
          ),
        ),
        const Gap(14),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Flexible(
                    child: Text(
                      dealer.name,
                      style: TextStyle(
                        fontSize: 27,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.8,
                        height: 1.12,
                        color: t.text,
                      ),
                    ),
                  ),
                  if (dealer.isVerified) ...[
                    const Gap(6),
                    const Icon(Icons.verified_rounded, color: Color(0xFF10B981), size: 23),
                  ],
                ],
              ),
              if (dealer.location != null && dealer.location!.isNotEmpty) ...[
                const Gap(6),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 1),
                      child: Icon(Icons.location_on_outlined, size: 16, color: t.faint),
                    ),
                    const Gap(4),
                    Expanded(
                      child: Text(
                        dealer.location!,
                        style: TextStyle(color: t.muted, fontSize: 14, height: 1.35),
                      ),
                    ),
                  ],
                ),
              ],
              if (badgeChips.isNotEmpty) ...[
                const Gap(12),
                Wrap(spacing: 6, runSpacing: 6, children: badgeChips),
              ],
            ],
          ),
        ),
        if (hasCall || hasDirections || hasEmail) ...[
          const Gap(18),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                if (hasCall)
                  Expanded(
                    flex: 2,
                    child: _ActionButton(icon: Icons.call_rounded, label: 'Call'.tr, onTap: onCall, primary: true),
                  ),
                if (hasDirections) ...[
                  if (hasCall) const Gap(10),
                  Expanded(
                    flex: 2,
                    child: _ActionButton(icon: Icons.directions_rounded, label: 'Directions'.tr, onTap: onDirections),
                  ),
                ],
                if (hasEmail) ...[
                  if (hasCall || hasDirections) const Gap(10),
                  hasCall && hasDirections
                      ? _ActionButton(icon: Icons.mail_outline_rounded, onTap: onEmail, tooltip: 'Email'.tr)
                      : Expanded(
                          flex: 2,
                          child: _ActionButton(icon: Icons.mail_outline_rounded, label: 'Email'.tr, onTap: onEmail),
                        ),
                ],
              ],
            ),
          ),
        ],
        const Gap(16),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: _Panel(
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: IntrinsicHeight(
              child: Row(
                children: [
                  Expanded(
                    child: _Stat(
                      value: '${dealer.inventory.isNotEmpty ? dealer.inventory.length : dealer.carsAvailable}',
                      label: 'EVs in stock'.tr,
                    ),
                  ),
                  VerticalDivider(width: 1, thickness: 1, color: t.line),
                  Expanded(
                    child: _Stat(
                      value: '${dealer.branches.isEmpty ? 1 : dealer.branches.length}',
                      label: dealer.branches.length > 1 ? 'Branches'.tr : 'Branch'.tr,
                    ),
                  ),
                  VerticalDivider(width: 1, thickness: 1, color: t.line),
                  Expanded(child: _Stat(value: '$galleryCount', label: 'Photos & videos'.tr)),
                ],
              ),
            ),
          ),
        ),
        const Gap(18),
      ],
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final t = _Tone(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Column(
        children: [
          Text(
            value,
            style: TextStyle(color: t.text, fontSize: 21, fontWeight: FontWeight.w800, letterSpacing: -0.5),
          ),
          const Gap(2),
          Text(
            label,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: t.muted, fontSize: 11.5, height: 1.25),
          ),
        ],
      ),
    );
  }
}

/// Contact button under the header: filled green for the main action.
class _ActionButton extends StatelessWidget {
  const _ActionButton({required this.icon, required this.onTap, this.label, this.tooltip, this.primary = false});

  final IconData icon;
  final VoidCallback onTap;
  final String? label;
  final String? tooltip;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final t = _Tone(context);
    final fg = primary ? t.onAccent : t.accent;
    final button = Material(
      color: primary ? t.accent : t.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: primary ? BorderSide.none : BorderSide(color: t.line),
      ),
      child: InkWell(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        borderRadius: BorderRadius.circular(18),
        child: SizedBox(
          height: 52,
          width: label == null ? 52 : null,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 19, color: fg),
              if (label != null) ...[
                const Gap(7),
                Flexible(
                  child: Text(
                    label!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: fg, fontSize: 14.5, fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
    return tooltip == null ? button : Tooltip(message: tooltip!, child: button);
  }
}

class _GlassButton extends StatelessWidget {
  const _GlassButton({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ClipOval(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
        child: Material(
          color: Colors.black.withValues(alpha: 0.3),
          shape: CircleBorder(side: BorderSide(color: Colors.white.withValues(alpha: 0.2))),
          child: InkWell(
            onTap: onTap,
            customBorder: const CircleBorder(),
            child: SizedBox(width: 42, height: 42, child: Icon(icon, color: Colors.white, size: 20)),
          ),
        ),
      ),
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
    final t = _Tone(context);
    final Color fg;
    switch (tone) {
      case _ChipTone.partner:
        fg = t.isDark ? const Color(0xFFFBBF24) : const Color(0xFFB45309);
      case _ChipTone.closed:
        fg = t.isDark ? const Color(0xFFF87171) : const Color(0xFFC62828);
      case _ChipTone.badge:
      case _ChipTone.open:
      case _ChipTone.normal:
        fg = t.accent;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: fg.withValues(alpha: t.isDark ? 0.16 : 0.1),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: fg),
          const Gap(5),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              softWrap: false,
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: fg),
            ),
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
    final t = _Tone(context);
    final bodyStyle = TextStyle(fontSize: 14.5, height: 1.6, color: t.muted);

    return _Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _SectionHeader(icon: Icons.info_outline_rounded, title: 'About the showroom'.tr),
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
                    style: TextStyle(color: t.accent, fontSize: 14, fontWeight: FontWeight.w800),
                  ),
                  const Gap(2),
                  Icon(
                    _expanded ? Icons.expand_less_rounded : Icons.expand_more_rounded,
                    size: 18,
                    color: t.accent,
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
    final t = _Tone(context);
    final branches = widget.branches;
    final useSlider = branches.length > 1;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionHeader(
          icon: Icons.store_mall_directory_rounded,
          title: 'Branches'.tr,
          trailing: useSlider
              ? Text(
                  '${_index + 1}/${branches.length}',
                  style: TextStyle(color: t.accent, fontSize: 13, fontWeight: FontWeight.w800),
                )
              : null,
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
            height: 186,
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
                  color: active ? t.accent : t.line,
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
    final t = _Tone(context);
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
                          style: TextStyle(color: t.text, fontSize: 15.5, fontWeight: FontWeight.w800),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (branch.isPrimary) ...[
                        const Gap(8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: t.accent.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            'Primary'.tr,
                            style: TextStyle(
                              color: t.accent,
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
                        color: open == true ? t.accent : t.muted,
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
            style: theme.textTheme.bodyMedium?.copyWith(color: t.muted, height: 1.35),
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
                      foregroundColor: t.accent,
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
                    foregroundColor: t.accent,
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
                    style: TextStyle(color: t.text, fontSize: 13.5, fontWeight: FontWeight.w800),
                  ),
                  const Spacer(),
                  Icon(
                    _expanded ? Icons.expand_less_rounded : Icons.expand_more_rounded,
                    color: t.muted,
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
                          color: row.isToday ? t.accent : t.text,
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
                            : (row.isToday ? t.accent : t.muted),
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
        color: t.card,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: t.line),
        boxShadow: t.shadow,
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionHeader(
          icon: Icons.photo_library_outlined,
          title: 'Gallery'.tr,
          subtitle: 'Photos & videos from the showroom'.tr,
        ),
        const Gap(12),
        SizedBox(
          height: 150,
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
                  borderRadius: BorderRadius.circular(20),
                  child: SizedBox(
                    width: index == 0 ? 240 : 160,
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
    final t = _Tone(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SectionHeader(
          icon: Icons.electric_car_rounded,
          title: 'Products'.tr,
          subtitle: 'Browse products in this digital showroom'.tr,
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.hasFilters)
                TextButton(
                  onPressed: widget.onClear,
                  style: TextButton.styleFrom(foregroundColor: t.accent, visualDensity: VisualDensity.compact),
                  child: Text('Clear'.tr),
                ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(color: t.soft, borderRadius: BorderRadius.circular(999)),
                child: Text(
                  widget.hasFilters ? '${widget.filteredCount}/${widget.totalCount}' : '${widget.totalCount}',
                  style: TextStyle(color: t.muted, fontSize: 12.5, fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
        ),
        const Gap(14),
        TextField(
          controller: widget.searchCtrl,
          onChanged: widget.onSearchChanged,
          style: TextStyle(color: t.text, fontSize: 15),
          cursorColor: t.accent,
          decoration: InputDecoration(
            hintText: 'Search products'.tr,
            hintStyle: TextStyle(color: t.faint),
            prefixIcon: Icon(Icons.search_rounded, size: 21, color: t.muted),
            suffixIcon: widget.searchCtrl.text.isNotEmpty
                ? IconButton(
                    icon: const Icon(Icons.close_rounded, size: 20),
                    onPressed: () {
                      widget.searchCtrl.clear();
                      widget.onSearchChanged('');
                    },
                  )
                : null,
            contentPadding: const EdgeInsets.symmetric(vertical: 14),
            filled: true,
            fillColor: t.card,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(color: t.line),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(color: t.line),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(color: t.accent, width: 1.4),
            ),
          ),
        ),
        if (widget.categories.length > 1) ...[
          const Gap(12),
          SizedBox(
            height: 38,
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
    final t = _Tone(context);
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
          padding: const EdgeInsets.symmetric(horizontal: 15),
          child: Center(
            widthFactor: 1,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: selected ? t.onAccent : t.text,
              ),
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
    final t = _Tone(context);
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
          color: t.card,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: t.line),
          boxShadow: t.shadow,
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
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    category,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: t.accent,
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
                            color: t.accent.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.bolt_rounded, size: 11, color: t.accent),
                              const SizedBox(width: 2),
                              Text(
                                '${item.drivingRange!.toStringAsFixed(0)} km',
                                style: TextStyle(
                                  color: t.accent,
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
                            color: t.text,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (item.price != null)
                        Text(
                          ' ETB'.tr,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: t.accent,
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
    final t = _Tone(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(32, 16, 32, 48),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(color: t.accent.withValues(alpha: 0.12), shape: BoxShape.circle),
            child: Icon(
              hasFilters ? Icons.search_off_rounded : Icons.directions_car_outlined,
              size: 32,
              color: t.accent,
            ),
          ),
          const Gap(14),
          Text(
            hasInventory ? 'No products match your filters'.tr : 'No products listed yet'.tr,
            style: TextStyle(color: t.text, fontSize: 16, fontWeight: FontWeight.w800),
            textAlign: TextAlign.center,
          ),
          if (hasFilters) ...[
            const Gap(16),
            FilledButton.icon(
              onPressed: onClear,
              style: FilledButton.styleFrom(
                backgroundColor: t.accent,
                foregroundColor: t.onAccent,
                shape: const StadiumBorder(),
              ),
              icon: const Icon(Icons.filter_alt_off_rounded, size: 18),
              label: Text('Clear filters'.tr),
            ),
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
    final top = MediaQuery.paddingOf(context).top;
    return Shimmer(
      child: CustomScrollView(
        physics: const NeverScrollableScrollPhysics(),
        slivers: [
          SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  height: top + 254,
                  child: Stack(
                    children: [
                      SkeletonBox(
                        height: top + 210,
                        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(32)),
                      ),
                      Positioned(
                        left: 20,
                        bottom: 0,
                        child: SkeletonBox(width: 96, height: 96, borderRadius: BorderRadius.circular(28)),
                      ),
                    ],
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.fromLTRB(20, 16, 20, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SkeletonBox(width: 200, height: 24),
                      Gap(10),
                      SkeletonBox(width: 240, height: 13),
                      Gap(14),
                      SkeletonBox(width: 150, height: 26, borderRadius: BorderRadius.all(Radius.circular(13))),
                    ],
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.fromLTRB(16, 18, 16, 0),
                  child: Row(
                    children: [
                      Expanded(child: SkeletonBox(height: 52, borderRadius: BorderRadius.all(Radius.circular(18)))),
                      Gap(10),
                      Expanded(child: SkeletonBox(height: 52, borderRadius: BorderRadius.all(Radius.circular(18)))),
                    ],
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.fromLTRB(16, 16, 16, 0),
                  child: SkeletonBox(height: 76, borderRadius: BorderRadius.all(Radius.circular(24))),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

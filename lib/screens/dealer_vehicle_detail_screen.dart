import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/constants/api_constants.dart';
import '../models/dealer_model.dart';
import '../providers/auth_provider.dart';
import '../providers/home_provider.dart';
import '../utils/image_url.dart';
import '../widgets/optimized_network_image.dart';
import 'dealer_profile_screen.dart';
import '../core/i18n/app_strings.dart';

const _primaryGreen = Color(0xFF2E7D32);

class DealerVehicleDetailScreen extends ConsumerStatefulWidget {
  const DealerVehicleDetailScreen({
    super.key,
    required this.dealerSlug,
    required this.vehicleSlug,
  });

  final String dealerSlug;
  final String vehicleSlug;

  @override
  ConsumerState<DealerVehicleDetailScreen> createState() =>
      _DealerVehicleDetailScreenState();
}

class _DealerVehicleDetailScreenState extends ConsumerState<DealerVehicleDetailScreen> {
  DealerVehicleDetail? _detail;
  bool _loading = true;
  String? _error;
  late PageController _pageController;
  int _imageIndex = 0;
  bool _liked = false;
  bool _liking = false;

  @override
  void initState() {
    super.initState();
    _pageController = PageController();
    _load();
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final detail = await ref.read(dealerServiceProvider).getVehicle(
            widget.dealerSlug,
            widget.vehicleSlug,
            forceRefresh: true,
          );
      if (!mounted) return;
      setState(() {
        _detail = detail;
        _liked = detail?.vehicle.isFavorite ?? false;
        _loading = false;
        if (detail == null) _error = 'Vehicle not found'.tr;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Failed to load vehicle'.tr;
      });
    }
  }

  String get _shareLink =>
      '${ApiConstants.baseUrl}/dealers/${widget.dealerSlug}/vehicles/${widget.vehicleSlug}';

  Future<void> _toggleLike() async {
    if (_liking) return;
    final vehicle = _detail?.vehicle;
    if (vehicle == null) return;

    if (!ref.read(authProvider).isAuthenticated) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Login to like this EV'.tr),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    setState(() {
      _liking = true;
      _liked = !_liked;
    });
    try {
      await ref.read(homeServiceProvider).toggleDealerInventoryFavorite(vehicle.id);
      if (!mounted) return;
      final favCount = (vehicle.favoritesCount ?? 0) + (_liked ? 1 : -1);
      setState(() {
        _detail = DealerVehicleDetail(
          dealer: _detail!.dealer,
          vehicle: vehicle.copyWith(
            isFavorite: _liked,
            favoritesCount: favCount < 0 ? 0 : favCount,
          ),
        );
      });
      ref.invalidate(favoriteProductsProvider);
    } catch (_) {
      if (mounted) setState(() => _liked = !_liked);
    } finally {
      if (mounted) setState(() => _liking = false);
    }
  }

  Future<void> _call(String? phone) async {
    if (phone == null || phone.isEmpty) return;
    final uri = Uri(scheme: 'tel', path: phone);
    if (await canLaunchUrl(uri)) await launchUrl(uri);
  }

  Future<void> _inquire(DealerModel dealer, DealerInventoryItem vehicle) async {
    final phone = dealer.contactPhone;
    final email = dealer.contactEmail;
    if (phone != null && phone.isNotEmpty) {
      final uri = Uri(
        scheme: 'sms',
        path: phone,
        queryParameters: {
          'body': 'Hi, I\'m interested in ${vehicle.title} listed on EVTOPIA.',
        },
      );
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri);
        return;
      }
    }
    if (email != null && email.isNotEmpty) {
      final uri = Uri(
        scheme: 'mailto',
        path: email,
        queryParameters: {
          'subject': 'Inquiry: ${vehicle.title}',
          'body': 'Hi, I\'m interested in ${vehicle.title} listed on EVTOPIA.',
        },
      );
      if (await canLaunchUrl(uri)) await launchUrl(uri);
    }
  }

  void _showShareSheet(DealerInventoryItem vehicle) {
    final theme = Theme.of(context);
    final shareLink = _shareLink;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: theme.colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: theme.colorScheme.outlineVariant,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 24),
            Text(
              'Share Listing'.tr,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w900,
                letterSpacing: -0.5,
              ),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: theme.colorScheme.outlineVariant.withValues(alpha: 0.5),
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      shareLink,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: _primaryGreen,
                        fontWeight: FontWeight.w700,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  IconButton.filledTonal(
                    onPressed: () async {
                      await Clipboard.setData(ClipboardData(text: shareLink));
                      if (ctx.mounted) {
                        ScaffoldMessenger.of(ctx).showSnackBar(
                          SnackBar(content: Text('Link copied to clipboard'.tr)),
                        );
                      }
                    },
                    icon: const Icon(Icons.copy_rounded, size: 20),
                    style: IconButton.styleFrom(
                      backgroundColor: _primaryGreen.withValues(alpha: 0.1),
                      foregroundColor: _primaryGreen,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () {
                      launchUrl(
                        Uri.parse(
                          'sms:?body=${Uri.encodeComponent('${vehicle.title}\n$shareLink')}',
                        ),
                        mode: LaunchMode.externalApplication,
                      );
                    },
                    icon: const Icon(Icons.sms_rounded),
                    label: const Text('SMS'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () {
                      launchUrl(
                        Uri.parse(
                          'https://wa.me/?text=${Uri.encodeComponent('${vehicle.title}\n$shareLink')}',
                        ),
                        mode: LaunchMode.externalApplication,
                      );
                    },
                    icon: const Icon(Icons.chat_rounded),
                    label: const Text('WhatsApp'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator(color: _primaryGreen)));
    }

    if (_error != null || _detail == null) {
      return Scaffold(
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.error_outline_rounded, size: 48, color: cs.error),
                  const SizedBox(height: 16),
                  Text(_error ?? 'Vehicle not found'.tr, textAlign: TextAlign.center),
                  const SizedBox(height: 16),
                  FilledButton(onPressed: _load, child: Text('Retry'.tr)),
                  TextButton(
                    onPressed: () => Navigator.of(context).maybePop(),
                    child: Text('Back'.tr),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final dealer = _detail!.dealer;
    final vehicle = _detail!.vehicle;
    final images = vehicle.images.isNotEmpty
        ? vehicle.images
        : (vehicle.thumbnailUrl != null ? [vehicle.thumbnailUrl!] : <String>[]);
    final logo = imageUrl(dealer.logo);
    final category = (vehicle.categoryLabel ?? vehicle.category ?? 'EV').toUpperCase();

    return Scaffold(
      backgroundColor: cs.surface,
      body: Stack(
        children: [
          ListView(
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.only(bottom: 110),
            children: [
              SizedBox(height: MediaQuery.paddingOf(context).top + 56),
              _ImageGallery(
                images: images,
                pageController: _pageController,
                currentIndex: _imageIndex,
                onPageChanged: (i) => setState(() => _imageIndex = i),
                viewsCount: vehicle.viewsCount,
                favoritesCount: vehicle.favoritesCount,
              ),
              const SizedBox(height: 16),
              _InfoCard(
                category: category,
                title: vehicle.title,
                model: vehicle.model,
                year: vehicle.year,
                price: vehicle.price,
                onShare: () => _showShareSheet(vehicle),
              ),
              if (_hasSpecs(vehicle)) ...[
                const SizedBox(height: 16),
                _SpecsCard(vehicle: vehicle),
              ],
              if (vehicle.description != null && vehicle.description!.trim().isNotEmpty) ...[
                const SizedBox(height: 16),
                _DescriptionCard(text: vehicle.description!.trim()),
              ],
              const SizedBox(height: 16),
              _DealerCard(
                dealer: dealer,
                logo: logo,
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => DealerProfileScreen(slug: dealer.slug),
                    ),
                  );
                },
              ),
              const SizedBox(height: 16),
            ],
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Row(
                  children: [
                    _CircleBtn(
                      icon: Icons.arrow_back_ios_new_rounded,
                      onTap: () => Navigator.of(context).maybePop(),
                    ),
                    const Spacer(),
                    _CircleBtn(
                      icon: Icons.ios_share_rounded,
                      onTap: () => _showShareSheet(vehicle),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: Container(
        padding: EdgeInsets.fromLTRB(
          16,
          12,
          16,
          MediaQuery.paddingOf(context).bottom + 12,
        ),
        decoration: BoxDecoration(
          color: cs.surface,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 10,
              offset: const Offset(0, -2),
            ),
          ],
        ),
        child: Row(
          children: [
            GestureDetector(
              onTap: _toggleLike,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: _liked
                      ? const Color(0xFFFFEBEE)
                      : cs.surfaceContainerHighest.withValues(alpha: 0.6),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: _liked ? const Color(0xFFE57373) : Colors.transparent,
                  ),
                ),
                child: _liking
                    ? const Center(
                        child: SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Color(0xFFE57373),
                          ),
                        ),
                      )
                    : Icon(
                        _liked ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                        color: _liked ? const Color(0xFFE57373) : cs.onSurfaceVariant,
                        size: 24,
                      ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: SizedBox(
                height: 52,
                child: FilledButton(
                  onPressed: () => _inquire(dealer, vehicle),
                  style: FilledButton.styleFrom(
                    backgroundColor: _primaryGreen,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  child: Text(
                    'Inquire'.tr,
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              ),
            ),
            if (dealer.contactPhone != null && dealer.contactPhone!.isNotEmpty) ...[
              const SizedBox(width: 8),
              Expanded(
                child: SizedBox(
                  height: 52,
                  child: OutlinedButton(
                    onPressed: () => _call(dealer.contactPhone),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: _primaryGreen,
                      side: const BorderSide(color: _primaryGreen),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    child: Text(
                      'Call'.tr,
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  bool _hasSpecs(DealerInventoryItem v) =>
      v.drivingRange != null ||
      v.batteryCapacity != null ||
      v.peakPower != null ||
      v.accelerationTime != null ||
      v.year != null ||
      v.kilometer != null;
}

class _CircleBtn extends StatelessWidget {
  const _CircleBtn({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white.withValues(alpha: 0.92),
      shape: const CircleBorder(),
      elevation: 2,
      shadowColor: Colors.black26,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          width: 44,
          height: 44,
          child: Icon(icon, size: 20, color: _primaryGreen),
        ),
      ),
    );
  }
}

class _ImageGallery extends StatelessWidget {
  const _ImageGallery({
    required this.images,
    required this.pageController,
    required this.currentIndex,
    required this.onPageChanged,
    this.viewsCount,
    this.favoritesCount,
  });

  final List<String> images;
  final PageController pageController;
  final int currentIndex;
  final ValueChanged<int> onPageChanged;
  final int? viewsCount;
  final int? favoritesCount;

  String _compact(int v) => v > 999 ? '${(v / 1000).toStringAsFixed(1)}k' : '$v';

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    if (images.isEmpty) {
      return Container(
        height: 320,
        margin: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(
          color: cs.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(28),
        ),
        child: Icon(Icons.electric_car_rounded, size: 56, color: cs.onSurfaceVariant.withValues(alpha: 0.35)),
      );
    }

    return Column(
      children: [
        Container(
          height: 340,
          margin: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(28),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.12),
                blurRadius: 20,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            children: [
              PageView.builder(
                controller: pageController,
                itemCount: images.length,
                onPageChanged: onPageChanged,
                itemBuilder: (_, i) {
                  final url = imageUrl(images[i]);
                  return OptimizedNetworkImage(url: url, cacheWidth: 900, fit: BoxFit.cover);
                },
              ),
              Positioned.fill(
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.black.withValues(alpha: 0.2),
                          Colors.transparent,
                          Colors.black.withValues(alpha: 0.35),
                        ],
                        stops: const [0, 0.45, 1],
                      ),
                    ),
                  ),
                ),
              ),
              if ((viewsCount ?? 0) > 0 || (favoritesCount ?? 0) > 0)
                Positioned(
                  left: 14,
                  bottom: 14,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.45),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if ((viewsCount ?? 0) > 0) ...[
                          const Icon(Icons.visibility_rounded, size: 14, color: Colors.white70),
                          const SizedBox(width: 4),
                          Text(
                            _compact(viewsCount!),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                        if ((viewsCount ?? 0) > 0 && (favoritesCount ?? 0) > 0)
                          const SizedBox(width: 10),
                        if ((favoritesCount ?? 0) > 0) ...[
                          const Icon(Icons.favorite_rounded, size: 14, color: Color(0xFFEF9A9A)),
                          const SizedBox(width: 4),
                          Text(
                            _compact(favoritesCount!),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              if (images.length > 1)
                Positioned(
                  right: 14,
                  bottom: 14,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.45),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '${currentIndex + 1}/${images.length}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        if (images.length > 1) ...[
          const SizedBox(height: 12),
          SizedBox(
            height: 64,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              scrollDirection: Axis.horizontal,
              itemCount: images.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (context, i) {
                final selected = i == currentIndex;
                return GestureDetector(
                  onTap: () {
                    pageController.animateToPage(
                      i,
                      duration: const Duration(milliseconds: 280),
                      curve: Curves.easeOutCubic,
                    );
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    width: 72,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: selected ? _primaryGreen : cs.outlineVariant,
                        width: selected ? 2 : 1,
                      ),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: OptimizedNetworkImage(
                      url: imageUrl(images[i]),
                      cacheWidth: 144,
                      fit: BoxFit.cover,
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ],
    );
  }
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({
    required this.category,
    required this.title,
    required this.onShare,
    this.model,
    this.year,
    this.price,
  });

  final String category;
  final String title;
  final String? model;
  final int? year;
  final double? price;
  final VoidCallback onShare;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final meta = [
      if (year != null) '$year',
      if (model != null && model!.isNotEmpty) model!,
    ].join(' · ');

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.3)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 15,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  category,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: _primaryGreen,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.8,
                  ),
                ),
              ),
              IconButton(
                onPressed: onShare,
                icon: const Icon(Icons.share_rounded, color: _primaryGreen),
                visualDensity: VisualDensity.compact,
              ),
            ],
          ),
          Text(
            title,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w900,
              letterSpacing: -0.4,
              height: 1.15,
            ),
          ),
          if (meta.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              meta,
              style: theme.textTheme.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
            ),
          ],
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Flexible(
                child: Text(
                  price != null ? formatPrice(price!) : 'Ask for price'.tr,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    color: _primaryGreen,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.6,
                  ),
                ),
              ),
              if (price != null) ...[
                const SizedBox(width: 6),
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text(
                    'ETB',
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: _primaryGreen,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _SpecsCard extends StatelessWidget {
  const _SpecsCard({required this.vehicle});

  final DealerInventoryItem vehicle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final chips = <({IconData icon, String label, String value})>[
      if (vehicle.drivingRange != null)
        (
          icon: Icons.electric_car_rounded,
          label: 'Range'.tr,
          value: '${vehicle.drivingRange!.toStringAsFixed(0)} km',
        ),
      if (vehicle.batteryCapacity != null)
        (
          icon: Icons.battery_saver_rounded,
          label: 'Battery'.tr,
          value: '${vehicle.batteryCapacity!.toStringAsFixed(1)} kWh',
        ),
      if (vehicle.peakPower != null)
        (
          icon: Icons.bolt_rounded,
          label: 'Power'.tr,
          value: '${vehicle.peakPower!.toStringAsFixed(0)} kW',
        ),
      if (vehicle.accelerationTime != null)
        (
          icon: Icons.speed_rounded,
          label: '0-100',
          value: '${vehicle.accelerationTime!.toStringAsFixed(1)} s',
        ),
      if (vehicle.year != null)
        (
          icon: Icons.event_available_rounded,
          label: 'Year'.tr,
          value: '${vehicle.year}',
        ),
      if (vehicle.kilometer != null)
        (
          icon: Icons.route_rounded,
          label: 'Mileage'.tr,
          value: '${vehicle.kilometer!.toStringAsFixed(0)} km',
        ),
    ];

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.3),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 15,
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
                  color: _primaryGreen.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.analytics_rounded, color: _primaryGreen, size: 20),
              ),
              const SizedBox(width: 12),
              Text(
                'Specifications'.tr,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w900,
                  letterSpacing: -0.2,
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          GridView.count(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisCount: 2,
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            childAspectRatio: 2.2,
            children: [
              for (final chip in chips)
                _SpecChip(icon: chip.icon, label: chip.label, value: chip.value),
            ],
          ),
        ],
      ),
    );
  }
}

class _SpecChip extends StatelessWidget {
  const _SpecChip({required this.icon, required this.label, required this.value});

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _primaryGreen.withValues(alpha: 0.1)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: _primaryGreen.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 18, color: _primaryGreen),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  value,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    fontSize: 13,
                    letterSpacing: -0.2,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DescriptionCard extends StatelessWidget {
  const _DescriptionCard({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.3),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'About this EV'.tr,
            style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 10),
          Text(
            text,
            style: theme.textTheme.bodyMedium?.copyWith(
              height: 1.5,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _DealerCard extends StatelessWidget {
  const _DealerCard({
    required this.dealer,
    required this.logo,
    required this.onTap,
  });

  final DealerModel dealer;
  final String logo;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final showroomTitle = '{name} Digital Showroom'.trf({'name': dealer.name});

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            _primaryGreen.withValues(alpha: 0.08),
            cs.surface,
          ],
        ),
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: _primaryGreen.withValues(alpha: 0.18)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(28),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Container(
                  width: 60,
                  height: 60,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.4)),
                    boxShadow: [
                      BoxShadow(
                        color: _primaryGreen.withValues(alpha: 0.12),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: logo.isEmpty
                      ? Center(
                          child: Text(
                            dealer.name.isNotEmpty ? dealer.name[0].toUpperCase() : '?',
                            style: const TextStyle(
                              fontWeight: FontWeight.w900,
                              fontSize: 24,
                              color: _primaryGreen,
                            ),
                          ),
                        )
                      : OptimizedNetworkImage(url: logo, cacheWidth: 120, fit: BoxFit.cover),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'SOLD BY'.tr,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: _primaryGreen,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.9,
                          fontSize: 10,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        showroomTitle,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w900,
                          letterSpacing: -0.3,
                          height: 1.2,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (dealer.contactPhone != null && dealer.contactPhone!.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          dealer.contactPhone!,
                          style: theme.textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: _primaryGreen,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Visit'.tr,
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                          fontSize: 12,
                        ),
                      ),
                      SizedBox(width: 4),
                      Icon(Icons.arrow_forward_rounded, color: Colors.white, size: 16),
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

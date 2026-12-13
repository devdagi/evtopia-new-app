import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/service_model.dart';
import '../providers/home_provider.dart';
import '../utils/force_refresh.dart';
import '../utils/image_url.dart';
import '../widgets/optimized_network_image.dart';
import '../widgets/skeleton_loader.dart';
import 'service_detail_screen.dart';
import 'service_request_sheet.dart';
import '../core/i18n/app_strings.dart';

const _vibrantGreen = Color(0xFF38E57C);

/// Our Service screen: list of EV services with header, back button, and dynamic category badges.
class OurServiceScreen extends ConsumerStatefulWidget {
  const OurServiceScreen({super.key});

  @override
  ConsumerState<OurServiceScreen> createState() => _OurServiceScreenState();
}

class _OurServiceScreenState extends ConsumerState<OurServiceScreen>
    with SingleTickerProviderStateMixin {
  int _page = 1;
  static const int _perPage = 10;
  List<ServiceModel> _services = [];
  int _total = 0;
  bool _loading = false;
  bool _loaded = false;
  bool _animationStarted = false;
  AnimationController? _animController;

  Future<void> _load({bool forceRefresh = false}) async {
    if (_loading) return;
    setState(() => _loading = true);
    final res = await ref.read(homeServiceProvider).getServices(
          page: _page,
          perPage: _perPage,
          forceRefresh: forceRefresh,
        );
    if (!mounted) return;
    setState(() {
      _loading = false;
      _loaded = true;
      if (res != null) {
        _total = res.total;
        if (_page == 1) {
          _services = res.services;
          if (_services.isNotEmpty && !_animationStarted) {
            _animationStarted = true;
            _animController?.forward();
          }
        } else {
          _services.addAll(res.services);
        }
      }
    });
  }

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    _animController?.dispose();
    super.dispose();
  }

  void _openServiceDetail(BuildContext context, ServiceModel service) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (ctx) => ServiceDetailScreen(serviceId: service.id),
      ),
    );
  }

  void _openServiceRequestSheet(BuildContext context, ServiceModel service) {
    ServiceRequestSheet.show(
      context,
      serviceId: service.id,
      serviceName: service.name,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final canPop = Navigator.canPop(context);

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF121418) : cs.surface,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: canPop
            ? IconButton(
                icon: Icon(Icons.arrow_back_rounded, color: cs.onSurface),
                onPressed: () => Navigator.of(context).pop(),
                tooltip: 'Back'.tr,
              )
            : null,
        title: Text(
          'Our Services'.tr,
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w900,
            letterSpacing: -0.3,
          ),
        ),
        centerTitle: true,
      ),
      body: !_loaded && !_loading
          ? const SkeletonListPage(itemCount: 4, itemHeight: 300)
          : RefreshIndicator(
              onRefresh: () async {
                await ForceRefresh.clearImageCaches();
                setState(() {
                  _page = 1;
                  _services = [];
                  _animationStarted = false;
                  _animController?.reset();
                });
                await _load(forceRefresh: true);
              },
              color: const Color(0xFF2E7D32),
              child: _services.isEmpty && !_loading
                  ? ListView(
                      children: [
                        SizedBox(height: MediaQuery.of(context).size.height * 0.3),
                        Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.handyman_rounded,
                                size: 56,
                                color: cs.onSurface.withValues(alpha: 0.4),
                              ),
                              const SizedBox(height: 16),
                              Text(
                                'No services available'.tr,
                                style: theme.textTheme.titleMedium?.copyWith(
                                  color: cs.onSurface.withValues(alpha: 0.6),
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 80),
                      itemCount: _services.length +
                          (_loading ? 1 : 0) +
                          (_page * _perPage < _total ? 1 : 0),
                      separatorBuilder: (_, __) => const SizedBox(height: 20),
                      itemBuilder: (context, i) {
                        if (i == _services.length) {
                          if (_loading) {
                            return const Padding(
                              padding: EdgeInsets.symmetric(vertical: 16),
                              child: Center(
                                child: SkeletonBox(height: 280, borderRadius: BorderRadius.all(Radius.circular(22))),
                              ),
                            );
                          }
                          _page++;
                          _load();
                          return const Padding(
                            padding: EdgeInsets.symmetric(vertical: 16),
                            child: Center(
                              child: SkeletonBox(height: 280, borderRadius: BorderRadius.all(Radius.circular(22))),
                            ),
                          );
                        }
                        final s = _services[i];
                        return _ServiceCard(
                          service: s,
                          index: i,
                          animationController: _animController,
                          onTap: () => _openServiceDetail(context, s),
                          onRequestService: () => _openServiceRequestSheet(context, s),
                        );
                      },
                    ),
            ),
    );
  }
}

class _ServiceCard extends StatelessWidget {
  const _ServiceCard({
    required this.service,
    required this.index,
    required this.animationController,
    required this.onTap,
    required this.onRequestService,
  });

  final ServiceModel service;
  final int index;
  final AnimationController? animationController;
  final VoidCallback onTap;
  final VoidCallback onRequestService;

  String? _getCategoryBadgeText(ServiceModel service) {
    if (service.categories != null && service.categories!.isNotEmpty) {
      return service.categories!.first;
    }
    final name = service.name.toLowerCase();
    if (name.contains('academy') || name.contains('learn') || name.contains('train')) {
      return 'Education & Training'.tr;
    }
    if (name.contains('charg') || name.contains('power') || name.contains('station')) {
      return 'EV Charging'.tr;
    }
    if (name.contains('diagnostic') || name.contains('battery') || name.contains('health')) {
      return 'Diagnostics'.tr;
    }
    if (name.contains('mainten') || name.contains('repair') || name.contains('garage')) {
      return 'Maintenance & Repair'.tr;
    }
    if (name.contains('part') || name.contains('access')) {
      return 'Parts & Accessories'.tr;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final url = imageUrl(service.thumbnail);
    final badgeText = _getCategoryBadgeText(service);

    final cardBgColor = isDark ? const Color(0xFF1E2026) : cs.surface;

    final cardContent = GestureDetector(
      onTap: onTap,
      child: Container(
      decoration: BoxDecoration(
        color: cardBgColor,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.08)
              : cs.outlineVariant.withValues(alpha: 0.2),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.4 : 0.08),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Top Image Header
          SizedBox(
            height: 190,
            child: Stack(
              fit: StackFit.expand,
              children: [
                url.isEmpty
                    ? Container(
                        color: isDark ? const Color(0xFF282B33) : const Color(0xFFE5E8EC),
                        child: Icon(
                          Icons.handyman_rounded,
                          size: 52,
                          color: cs.onSurface.withValues(alpha: 0.3),
                        ),
                      )
                    : OptimizedNetworkImage(
                        url: url,
                        cacheWidth: 360,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => Container(
                          color: isDark ? const Color(0xFF282B33) : const Color(0xFFE5E8EC),
                          child: Icon(
                            Icons.handyman_rounded,
                            size: 52,
                            color: cs.onSurface.withValues(alpha: 0.3),
                          ),
                        ),
                      ),

                // Top Gradient Scrim
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.black.withValues(alpha: 0.35),
                          Colors.transparent,
                          Colors.black.withValues(alpha: 0.25),
                        ],
                      ),
                    ),
                  ),
                ),

                // Translucent Category Badge (Top Left)
                if (badgeText != null)
                  Positioned(
                    top: 12,
                    left: 12,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: BackdropFilter(
                        filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.22),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.35),
                              width: 1,
                            ),
                          ),
                          child: Text(
                            badgeText,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),

          // Card Body Content
          Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Title
                Text(
                  service.name,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w900,
                    fontSize: 18,
                    letterSpacing: -0.3,
                    color: cs.onSurface,
                    height: 1.2,
                  ),
                ),

                if (service.shortDescription != null && service.shortDescription!.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    service.shortDescription!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: cs.onSurfaceVariant.withValues(alpha: 0.75),
                      fontSize: 13,
                      height: 1.4,
                    ),
                  ),
                ],

                const SizedBox(height: 18),

                // Vibrant Green "Request Service" Button
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: ElevatedButton(
                    onPressed: onRequestService,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _vibrantGreen,
                      foregroundColor: Colors.black,
                      elevation: 0,
                      shadowColor: Colors.transparent,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(24),
                      ),
                    ),
                    child: Text(
                      'Request Service'.tr,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.2,
                        color: Colors.black,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
    );

    if (animationController == null) return cardContent;
    return AnimatedBuilder(
      animation: animationController!,
      builder: (context, child) {
        const stagger = 0.06;
        final span = 1.0 + (20 * stagger);
        final opacity = ((animationController!.value * span) - (index * stagger)).clamp(0.0, 1.0);
        final slide = 24.0 * (1.0 - opacity);
        return Opacity(
          opacity: opacity,
          child: Transform.translate(
            offset: Offset(0, slide),
            child: child,
          ),
        );
      },
      child: cardContent,
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_widget_from_html/flutter_widget_from_html.dart';

import '../models/service_detail_model.dart';
import '../models/service_model.dart';
import '../providers/home_provider.dart';
import '../utils/force_refresh.dart';
import '../utils/image_url.dart';
import '../utils/safe_url.dart';
import '../widgets/optimized_network_image.dart';
import '../widgets/skeleton_loader.dart';
import 'service_request_sheet.dart';
import '../core/i18n/app_strings.dart';

// ─────────────────────────── Design tokens ───────────────────────────
// Photo-first detail page: full-bleed gallery, a rounded content panel
// that overlaps it, white cards, one green action. Follows light / dark.

class _Tone {
  _Tone(BuildContext context) : isDark = Theme.of(context).brightness == Brightness.dark;

  final bool isDark;

  Color get bg => isDark ? const Color(0xFF0F1216) : const Color(0xFFF4F5F7);
  Color get card => isDark ? const Color(0xFF1A1F24) : Colors.white;
  Color get soft => isDark ? const Color(0xFF232A31) : const Color(0xFFECEEF1);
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

/// Service detail screen – GET /api/service-details?service_id=X.
class ServiceDetailScreen extends ConsumerWidget {
  const ServiceDetailScreen({super.key, required this.serviceId});

  final int serviceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = _Tone(context);
    final async = ref.watch(serviceDetailProvider(serviceId));

    Future<void> retry() async {
      await ForceRefresh.clearImageCaches();
      ref.invalidate(serviceDetailProvider(serviceId));
    }

    return Scaffold(
      backgroundColor: t.bg,
      body: async.when(
        data: (ServiceDetailModel? service) {
          if (service == null) {
            return _StateMessage(
              icon: Icons.search_off_rounded,
              title: 'Service not found'.tr,
              message: 'This service may have been removed.'.tr,
              onRetry: retry,
            );
          }
          return AnnotatedRegion<SystemUiOverlayStyle>(
            value: SystemUiOverlayStyle.light,
            child: Stack(
              children: [
                CustomScrollView(
                  physics: const BouncingScrollPhysics(),
                  slivers: [
                    SliverToBoxAdapter(
                      child: _Gallery(thumbnails: service.thumbnails, serviceName: service.name),
                    ),
                    SliverToBoxAdapter(
                      child: Transform.translate(
                        offset: const Offset(0, -28),
                        child: _HeaderPanel(service: service),
                      ),
                    ),
                    if (service.description != null && service.description!.isNotEmpty)
                      SliverToBoxAdapter(
                        child: _AboutCard(description: service.description!),
                      ),
                    if (service.relatedServices.isNotEmpty)
                      SliverToBoxAdapter(
                        child: _RelatedServicesSection(
                          relatedServices: service.relatedServices,
                          onServiceTap: (id) {
                            Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (ctx) => ServiceDetailScreen(serviceId: id),
                              ),
                            );
                          },
                        ),
                      ),
                    const SliverToBoxAdapter(child: SizedBox(height: 32)),
                  ],
                ),
                // Floating back button
                Positioned(
                  top: MediaQuery.paddingOf(context).top + 8,
                  left: 14,
                  child: _GlassButton(
                    icon: Icons.arrow_back_rounded,
                    tooltip: 'Back'.tr,
                    onTap: () => Navigator.of(context).pop(),
                  ),
                ),
              ],
            ),
          );
        },
        loading: () => const SkeletonServiceDetail(),
        error: (err, _) => _StateMessage(
          icon: Icons.cloud_off_rounded,
          title: 'Failed to load service'.tr,
          message: 'Please check your connection and try again.'.tr,
          onRetry: retry,
        ),
      ),
      bottomNavigationBar: async.whenOrNull(
        data: (service) => service != null ? _RequestServiceBar(service: service) : null,
      ),
    );
  }
}

// ─────────────────────────── Gallery ───────────────────────────

class _Gallery extends StatefulWidget {
  const _Gallery({required this.thumbnails, required this.serviceName});

  final List<String> thumbnails;
  final String serviceName;

  @override
  State<_Gallery> createState() => _GalleryState();
}

class _GalleryState extends State<_Gallery> {
  late final PageController _pageController;
  int _currentIndex = 0;

  @override
  void initState() {
    super.initState();
    _pageController = PageController();
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = _Tone(context);
    final width = MediaQuery.sizeOf(context).width;
    final topPad = MediaQuery.paddingOf(context).top;
    final height = 330 + topPad;
    final thumbnails = widget.thumbnails;

    Widget placeholder(IconData icon) => ColoredBox(
          color: t.soft,
          child: Center(child: Icon(icon, size: 52, color: t.faint)),
        );

    return SizedBox(
      height: height,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (thumbnails.isEmpty)
            placeholder(Icons.handyman_rounded)
          else
            PageView.builder(
              controller: _pageController,
              onPageChanged: (i) => setState(() => _currentIndex = i),
              itemCount: thumbnails.length,
              itemBuilder: (context, i) {
                final url = imageUrl(thumbnails[i]);
                if (url.isEmpty) return placeholder(Icons.image_not_supported_outlined);
                // Width only: decoding to a fixed width AND height squashes the
                // photo; BoxFit.cover then crops it at its real proportions.
                return OptimizedNetworkImage(
                  url: url,
                  cacheWidth: width * 1.5,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => placeholder(Icons.broken_image_outlined),
                );
              },
            ),
          // Top scrim so the back button and status bar stay readable.
          IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.black.withValues(alpha: 0.45),
                    Colors.transparent,
                    Colors.transparent,
                    Colors.black.withValues(alpha: 0.35),
                  ],
                  stops: const [0, 0.3, 0.7, 1],
                ),
              ),
            ),
          ),
          if (thumbnails.length > 1) ...[
            Positioned(
              top: topPad + 14,
              right: 16,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  '${_currentIndex + 1} / ${thumbnails.length}',
                  style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700),
                ),
              ),
            ),
            Positioned(
              bottom: 44,
              left: 0,
              right: 0,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(
                  thumbnails.length,
                  (i) => AnimatedContainer(
                    duration: const Duration(milliseconds: 300),
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    height: 6,
                    width: _currentIndex == i ? 22 : 6,
                    decoration: BoxDecoration(
                      color: _currentIndex == i ? Colors.white : Colors.white.withValues(alpha: 0.5),
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _GlassButton extends StatelessWidget {
  const _GlassButton({required this.icon, required this.tooltip, required this.onTap});

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.black.withValues(alpha: 0.35),
        shape: CircleBorder(side: BorderSide(color: Colors.white.withValues(alpha: 0.25))),
        child: InkWell(
          onTap: onTap,
          customBorder: const CircleBorder(),
          child: SizedBox(width: 44, height: 44, child: Icon(icon, color: Colors.white, size: 22)),
        ),
      ),
    );
  }
}

// ─────────────────────────── Header panel ───────────────────────────

class _HeaderPanel extends StatelessWidget {
  const _HeaderPanel({required this.service});

  final ServiceDetailModel service;

  @override
  Widget build(BuildContext context) {
    final t = _Tone(context);
    final cats = service.categories ?? const <String>[];
    final duration = (service.duration ?? '').trim();
    final summary = (service.shortDescription ?? '').trim();

    return Container(
      decoration: BoxDecoration(
        color: t.bg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: const EdgeInsets.fromLTRB(16, 22, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (cats.isNotEmpty) ...[
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final c in cats)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                    decoration: BoxDecoration(
                      color: t.accent.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      c,
                      style: TextStyle(color: t.accent, fontSize: 12, fontWeight: FontWeight.w700),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 14),
          ],
          Text(
            service.name,
            style: TextStyle(color: t.text, fontSize: 26, height: 1.15, fontWeight: FontWeight.w800, letterSpacing: -0.6),
          ),
          if (summary.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              summary,
              style: TextStyle(color: t.muted, fontSize: 14.5, height: 1.5),
            ),
          ],
          if (duration.isNotEmpty) ...[
            const SizedBox(height: 18),
            _InfoTile(icon: Icons.schedule_rounded, label: 'Duration'.tr, value: duration),
          ],
        ],
      ),
    );
  }
}

class _InfoTile extends StatelessWidget {
  const _InfoTile({required this.icon, required this.label, required this.value});

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final t = _Tone(context);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: t.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: t.line),
        boxShadow: t.shadow,
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(color: t.accent.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(13)),
            child: Icon(icon, size: 21, color: t.accent),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: TextStyle(color: t.muted, fontSize: 12)),
                const SizedBox(height: 2),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: t.text, fontSize: 15, fontWeight: FontWeight.w700),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────── About ───────────────────────────

class _AboutCard extends StatelessWidget {
  const _AboutCard({required this.description});

  final String description;

  @override
  Widget build(BuildContext context) {
    final t = _Tone(context);
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 0),
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 14),
      decoration: BoxDecoration(
        color: t.card,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: t.line),
        boxShadow: t.shadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 4,
                height: 18,
                decoration: BoxDecoration(color: t.accent, borderRadius: BorderRadius.circular(4)),
              ),
              const SizedBox(width: 10),
              Text(
                'About this service'.tr,
                style: TextStyle(color: t.text, fontSize: 17, fontWeight: FontWeight.w800, letterSpacing: -0.2),
              ),
            ],
          ),
          const SizedBox(height: 14),
          HtmlWidget(
            description,
            textStyle: TextStyle(color: t.text, fontSize: 14.5, height: 1.6),
            onTapUrl: (url) async => launchAllowedUrl(url),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────── Related ───────────────────────────

class _RelatedServicesSection extends StatelessWidget {
  const _RelatedServicesSection({
    required this.relatedServices,
    required this.onServiceTap,
  });

  final List<ServiceModel> relatedServices;
  final void Function(int serviceId) onServiceTap;

  @override
  Widget build(BuildContext context) {
    final t = _Tone(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 28, 20, 12),
          child: Text(
            'You may also need'.tr,
            style: TextStyle(color: t.text, fontSize: 18, fontWeight: FontWeight.w800, letterSpacing: -0.3),
          ),
        ),
        SizedBox(
          height: 222,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            itemCount: relatedServices.length,
            separatorBuilder: (_, __) => const SizedBox(width: 12),
            itemBuilder: (context, index) {
              final s = relatedServices[index];
              return _RelatedServiceCard(service: s, onTap: () => onServiceTap(s.id));
            },
          ),
        ),
      ],
    );
  }
}

class _RelatedServiceCard extends StatelessWidget {
  const _RelatedServiceCard({required this.service, required this.onTap});

  final ServiceModel service;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = _Tone(context);
    final thumbUrl = imageUrl(service.thumbnail);
    final fallback = ColoredBox(
      color: t.soft,
      child: Center(child: Icon(Icons.handyman_rounded, size: 36, color: t.faint)),
    );

    return Container(
      width: 220,
      decoration: BoxDecoration(
        color: t.card,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: t.line),
        boxShadow: t.shadow,
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(22),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: thumbUrl.isEmpty
                    ? fallback
                    : OptimizedNetworkImage(
                        url: thumbUrl,
                        cacheWidth: 220,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => fallback,
                      ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 10, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        service.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: t.text, fontSize: 14, height: 1.25, fontWeight: FontWeight.w700),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(color: t.accent.withValues(alpha: 0.14), shape: BoxShape.circle),
                      child: Icon(Icons.arrow_forward_rounded, size: 16, color: t.accent),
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

// ─────────────────────────── Bottom bar ───────────────────────────

class _RequestServiceBar extends StatelessWidget {
  const _RequestServiceBar({required this.service});

  final ServiceDetailModel service;

  @override
  Widget build(BuildContext context) {
    final t = _Tone(context);
    return Container(
      padding: EdgeInsets.fromLTRB(16, 12, 16, MediaQuery.paddingOf(context).bottom + 12),
      decoration: BoxDecoration(
        color: t.card,
        border: Border(top: BorderSide(color: t.line)),
      ),
      child: SizedBox(
        height: 56,
        child: FilledButton.icon(
          onPressed: () => ServiceRequestSheet.show(
            context,
            serviceId: service.id,
            serviceName: service.name,
          ),
          style: FilledButton.styleFrom(
            backgroundColor: t.accent,
            foregroundColor: t.onAccent,
            padding: EdgeInsets.zero,
            elevation: 0,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          ),
          icon: const Icon(Icons.build_circle_outlined, size: 22),
          label: Text('Request Service'.tr, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        ),
      ),
    );
  }
}

// ─────────────────────────── Empty / error ───────────────────────────

class _StateMessage extends StatelessWidget {
  const _StateMessage({required this.icon, required this.title, required this.message, required this.onRetry});

  final IconData icon;
  final String title;
  final String message;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    final t = _Tone(context);
    return SafeArea(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 84,
                height: 84,
                decoration: BoxDecoration(color: t.soft, shape: BoxShape.circle),
                child: Icon(icon, size: 38, color: t.faint),
              ),
              const SizedBox(height: 18),
              Text(title, style: TextStyle(color: t.text, fontSize: 18, fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              Text(message, textAlign: TextAlign.center, style: TextStyle(color: t.muted, fontSize: 13.5)),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: onRetry,
                style: FilledButton.styleFrom(
                  backgroundColor: t.accent,
                  foregroundColor: t.onAccent,
                  padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                child: Text('Retry'.tr, style: TextStyle(fontWeight: FontWeight.w700)),
              ),
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                style: TextButton.styleFrom(foregroundColor: t.muted),
                child: Text('Back'.tr),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/network/api_client.dart';
import '../models/mobile_app_model.dart';
import '../services/mobile_apps_service.dart';
import '../utils/image_url.dart';
import '../utils/safe_url.dart';
import '../widgets/optimized_network_image.dart';
import '../core/i18n/app_strings.dart';

final _mobileAppsServiceProvider = Provider<MobileAppsService>(
  (ref) => MobileAppsService(ApiClient()),
);

final mobileAppsProvider = FutureProvider<List<MobileAppModel>>((ref) {
  return ref.read(_mobileAppsServiceProvider).getApps();
});

// ─────────────────────────── Design tokens ───────────────────────────
// Dark brand header like the Knowledge Hub, a spotlight card for the first app,
// then app-store rows with "Open" pills. Follows the app's light / dark theme.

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

Future<void> _openApp(BuildContext context, MobileAppModel app) async {
  final opened = await openLinkInApp(context, app.link, title: app.title);
  if (!opened && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Could not open app link'.tr), behavior: SnackBarBehavior.floating),
    );
  }
}

/// The site an app opens, e.g. "evtopia.co/finance", shown under its name.
String _siteOf(String link) {
  final uri = Uri.tryParse(link.trim());
  if (uri == null || uri.host.isEmpty) return '';
  final host = uri.host.startsWith('www.') ? uri.host.substring(4) : uri.host;
  final path = uri.path == '/' ? '' : uri.path;
  return '$host$path';
}

/// Displays admin-managed apps.
class AppsScreen extends ConsumerWidget {
  const AppsScreen({super.key});

  Future<void> _reload(WidgetRef ref) async {
    ref.invalidate(mobileAppsProvider);
    await ref.read(mobileAppsProvider.future);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = _Tone(context);
    final appsAsync = ref.watch(mobileAppsProvider);
    final count = appsAsync.valueOrNull?.length ?? 0;
    final bottom = MediaQuery.paddingOf(context).bottom;

    final List<Widget> content = appsAsync.when(
      loading: () => [const SliverToBoxAdapter(child: _AppsLoadingSkeleton())],
      error: (_, __) => [
        SliverFillRemaining(
          hasScrollBody: false,
          child: _EmptyState(
            icon: Icons.cloud_off_rounded,
            title: 'Could not load apps'.tr,
            subtitle: 'Check your connection and swipe down to retry'.tr,
          ),
        ),
      ],
      data: (apps) {
        if (apps.isEmpty) {
          return [
            SliverFillRemaining(
              hasScrollBody: false,
              child: _EmptyState(
                icon: Icons.apps_rounded,
                title: 'No apps available yet'.tr,
                subtitle: 'Companion tools will appear here once published.'.tr,
              ),
            ),
          ];
        }
        final rest = apps.skip(1).toList();
        return [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
            sliver: SliverToBoxAdapter(child: _SpotlightCard(app: apps.first)),
          ),
          if (rest.isNotEmpty) ...[
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 26, 20, 10),
              sliver: SliverToBoxAdapter(
                child: Text(
                  'More from EVTOPIA'.tr,
                  style: TextStyle(color: t.text, fontSize: 18, fontWeight: FontWeight.w800, letterSpacing: -0.3),
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              sliver: SliverToBoxAdapter(
                child: Container(
                  decoration: BoxDecoration(
                    color: t.card,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: t.line),
                    boxShadow: t.shadow,
                  ),
                  child: Column(
                    children: [
                      for (var i = 0; i < rest.length; i++) ...[
                        if (i > 0) Divider(height: 1, thickness: 1, indent: 88, endIndent: 16, color: t.line),
                        _AppRow(app: rest[i]),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ],
          SliverPadding(
            padding: EdgeInsets.fromLTRB(16, 22, 16, 32 + bottom),
            sliver: const SliverToBoxAdapter(child: _ComingSoonNote()),
          ),
        ];
      },
    );

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: t.bg,
        body: RefreshIndicator(
          color: t.accent,
          edgeOffset: MediaQuery.paddingOf(context).top,
          onRefresh: () => _reload(ref),
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
            slivers: [
              SliverToBoxAdapter(child: _Hero(count: count)),
              ...content,
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────── Pieces ───────────────────────────

/// Dark green header with the title, a short line and how many apps there are.
class _Hero extends StatelessWidget {
  const _Hero({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return Container(
      margin: const EdgeInsets.only(bottom: 18),
      padding: EdgeInsets.fromLTRB(16, top + 10, 16, 30),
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
          // Soft rings in the corner, like a signal: the apps around your EV.
          Positioned(
            right: -40,
            top: 10,
            child: IgnorePointer(
              child: Container(
                width: 190,
                height: 190,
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
              Row(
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
                          const Icon(Icons.apps_rounded, size: 15, color: Colors.white),
                          const SizedBox(width: 6),
                          Text(
                            (count == 1 ? '{n} app' : '{n} apps').trf({'n': count}),
                            style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w700),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 30),
              Text(
                'Ecosystem Apps'.tr,
                style: const TextStyle(color: Colors.white, fontSize: 34, height: 1.08, fontWeight: FontWeight.w500, letterSpacing: -1.1),
              ),
              const SizedBox(height: 10),
              Text(
                'Everything around your EV, from charging to finance, one tap away.'.tr,
                style: TextStyle(color: Colors.white.withValues(alpha: 0.78), fontSize: 14.5, height: 1.45),
              ),
              const SizedBox(height: 18),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _HeroChip(icon: Icons.verified_rounded, label: 'Made by EVTOPIA'.tr),
                  _HeroChip(icon: Icons.lock_outline_rounded, label: 'Opens securely'.tr),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _HeroChip extends StatelessWidget {
  const _HeroChip({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 15, color: const Color(0xFF4ADE80)),
        const SizedBox(width: 5),
        Text(label, style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 12.5, fontWeight: FontWeight.w600)),
        const SizedBox(width: 6),
      ],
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

class _AppIcon extends StatelessWidget {
  const _AppIcon({required this.url, required this.size});

  final String url;
  final double size;

  @override
  Widget build(BuildContext context) {
    final t = _Tone(context);
    final radius = size * 0.26;
    final fallback = Container(
      color: t.accent.withValues(alpha: 0.12),
      child: Icon(Icons.apps_rounded, color: t.accent, size: size * 0.42),
    );

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: t.line),
        boxShadow: t.isDark
            ? null
            : [BoxShadow(color: Colors.black.withValues(alpha: 0.08), blurRadius: 12, offset: const Offset(0, 5))],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: url.isEmpty
            ? fallback
            : OptimizedNetworkImage(
                url: url,
                width: size,
                height: size,
                // Width only so non-square icons are not squashed.
                cacheWidth: size * 2,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => fallback,
              ),
      ),
    );
  }
}

/// Green "Open" pill, the one action on every app.
class _OpenPill extends StatelessWidget {
  const _OpenPill({required this.onTap, this.big = false});

  final VoidCallback onTap;
  final bool big;

  @override
  Widget build(BuildContext context) {
    final t = _Tone(context);
    return Material(
      color: big ? t.accent : t.accent.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(30),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(30),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: big ? 22 : 18, vertical: big ? 13 : 9),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                // "Open" as an action; the plain 'Open'.tr is the "open now" status.
                AppStrings.isAmharic ? 'ክፈት' : 'Open',
                style: TextStyle(
                  color: big ? t.onAccent : t.accent,
                  fontSize: big ? 15 : 14,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(width: 5),
              Icon(Icons.north_east_rounded, size: big ? 17 : 15, color: big ? t.onAccent : t.accent),
            ],
          ),
        ),
      ),
    );
  }
}

/// The first app, shown large: icon, name, its site and a big Open button.
class _SpotlightCard extends StatelessWidget {
  const _SpotlightCard({required this.app});

  final MobileAppModel app;

  @override
  Widget build(BuildContext context) {
    final t = _Tone(context);
    final site = _siteOf(app.link);
    return Container(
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
          onTap: () => _openApp(context, app),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(color: t.accent.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20)),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.star_rounded, size: 14, color: t.accent),
                          const SizedBox(width: 4),
                          Text('Featured'.tr, style: TextStyle(color: t.accent, fontSize: 12, fontWeight: FontWeight.w800)),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    _AppIcon(url: imageUrl(app.image), size: 76),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            app.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: t.text, fontSize: 21, height: 1.15, fontWeight: FontWeight.w800, letterSpacing: -0.4),
                          ),
                          if (site.isNotEmpty) ...[
                            const SizedBox(height: 5),
                            Row(
                              children: [
                                Icon(Icons.language_rounded, size: 14, color: t.faint),
                                const SizedBox(width: 5),
                                Expanded(
                                  child: Text(
                                    site,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(color: t.muted, fontSize: 13),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Works inside the app, no download needed.'.tr,
                        style: TextStyle(color: t.muted, fontSize: 12.5, height: 1.35),
                      ),
                    ),
                    const SizedBox(width: 12),
                    _OpenPill(onTap: () => _openApp(context, app), big: true),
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

/// One app in the list: icon, name, site and an Open pill.
class _AppRow extends StatelessWidget {
  const _AppRow({required this.app});

  final MobileAppModel app;

  @override
  Widget build(BuildContext context) {
    final t = _Tone(context);
    final site = _siteOf(app.link);
    return InkWell(
      onTap: () => _openApp(context, app),
      borderRadius: BorderRadius.circular(24),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
        child: Row(
          children: [
            _AppIcon(url: imageUrl(app.image), size: 58),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    app.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: t.text, fontSize: 16, fontWeight: FontWeight.w700, letterSpacing: -0.2),
                  ),
                  if (site.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(
                      site,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: t.muted, fontSize: 12.5),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 10),
            _OpenPill(onTap: () => _openApp(context, app)),
          ],
        ),
      ),
    );
  }
}

/// Quiet note at the bottom: more apps are on the way.
class _ComingSoonNote extends StatelessWidget {
  const _ComingSoonNote();

  @override
  Widget build(BuildContext context) {
    final t = _Tone(context);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: t.soft,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(color: t.card, borderRadius: BorderRadius.circular(12)),
            child: Icon(Icons.rocket_launch_rounded, size: 20, color: t.accent),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('More apps are coming'.tr, style: TextStyle(color: t.text, fontSize: 14, fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text(
                  'New EVTOPIA tools appear here as soon as they launch.'.tr,
                  style: TextStyle(color: t.muted, fontSize: 12.5, height: 1.35),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Skeleton while loading: a spotlight block and two rows.
class _AppsLoadingSkeleton extends StatelessWidget {
  const _AppsLoadingSkeleton();

  @override
  Widget build(BuildContext context) {
    final t = _Tone(context);
    Widget block(double h, {double r = 24}) => Container(
          height: h,
          decoration: BoxDecoration(color: t.soft, borderRadius: BorderRadius.circular(r)),
        );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        children: [
          block(196, r: 28),
          const SizedBox(height: 26),
          block(86),
          const SizedBox(height: 10),
          block(86),
        ],
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.icon, required this.title, this.subtitle});

  final IconData icon;
  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final t = _Tone(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 84,
              height: 84,
              decoration: BoxDecoration(color: t.soft, shape: BoxShape.circle),
              child: Icon(icon, size: 38, color: t.faint),
            ),
            const SizedBox(height: 16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(color: t.text, fontSize: 17, fontWeight: FontWeight.w800),
            ),
            if (subtitle != null) ...[
              const SizedBox(height: 6),
              Text(
                subtitle!,
                textAlign: TextAlign.center,
                style: TextStyle(color: t.muted, fontSize: 13, height: 1.4),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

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
// App-store look: spotlight card for the first app, then a clean list with
// "Open" pills. Follows the app's light / dark theme.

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

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: t.isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: t.bg,
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              // ── Header ──
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
                child: Row(
                  children: [
                    if (Navigator.canPop(context)) ...[
                      Material(
                        color: t.card,
                        shape: CircleBorder(side: BorderSide(color: t.line)),
                        child: InkWell(
                          onTap: () => Navigator.of(context).maybePop(),
                          customBorder: const CircleBorder(),
                          child: SizedBox(
                            width: 44,
                            height: 44,
                            child: Icon(Icons.arrow_back_rounded, size: 21, color: t.text),
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                    ],
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Ecosystem Apps'.tr,
                            style: TextStyle(color: t.text, fontSize: 24, fontWeight: FontWeight.w800, letterSpacing: -0.6),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            count > 0 ? (count == 1 ? '{n} companion app & tools' : '{n} companion apps & tools').trf({'n': count}) : 'Companion tools and charging apps'.tr,
                            style: TextStyle(color: t.muted, fontSize: 13),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              Expanded(
                child: RefreshIndicator(
                  color: t.accent,
                  onRefresh: () => _reload(ref),
                  child: appsAsync.when(
                    loading: () => const _AppsLoadingSkeleton(),
                    error: (_, __) => _RefreshScrollable(
                      child: _EmptyState(
                        icon: Icons.cloud_off_rounded,
                        title: 'Could not load apps'.tr,
                        subtitle: 'Check your connection and swipe down to retry'.tr,
                      ),
                    ),
                    data: (apps) {
                      if (apps.isEmpty) {
                        return _RefreshScrollable(
                          child: _EmptyState(
                            icon: Icons.apps_rounded,
                            title: 'No apps available yet'.tr,
                            subtitle: 'Companion tools will appear here once published.'.tr,
                          ),
                        );
                      }
                      return GridView.builder(
                        physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
                        padding: EdgeInsets.fromLTRB(16, 14, 16, 32 + MediaQuery.paddingOf(context).bottom),
                        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 2,
                          crossAxisSpacing: 12,
                          mainAxisSpacing: 12,
                          mainAxisExtent: 246,
                        ),
                        itemCount: apps.length,
                        itemBuilder: (context, i) => _AppCard(app: apps[i]),
                      );
                    },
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

// ─────────────────────────── Pieces ───────────────────────────

class _AppIcon extends StatelessWidget {
  const _AppIcon({required this.url, required this.size});

  final String url;
  final double size;

  @override
  Widget build(BuildContext context) {
    final t = _Tone(context);
    final radius = size * 0.24;
    final fallback = Container(
      color: t.accent.withValues(alpha: 0.12),
      child: Icon(Icons.apps_rounded, color: t.accent, size: size * 0.42),
    );

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: t.line),
        boxShadow: t.isDark
            ? null
            : [BoxShadow(color: Colors.black.withValues(alpha: 0.08), blurRadius: 10, offset: const Offset(0, 4))],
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
                cacheWidth: size * 1.5,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => fallback,
              ),
      ),
    );
  }
}

/// Tall app card: big icon, name, website, full-width Open button.
class _AppCard extends StatelessWidget {
  const _AppCard({required this.app});

  final MobileAppModel app;

  @override
  Widget build(BuildContext context) {
    final t = _Tone(context);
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
          onTap: () => _openApp(context, app),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 20, 14, 14),
            child: Column(
              children: [
                _AppIcon(url: imageUrl(app.image), size: 84),
                const SizedBox(height: 14),
                Text(
                  app.title,
                  maxLines: 2,
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: t.text, fontSize: 15.5, height: 1.2, fontWeight: FontWeight.w800, letterSpacing: -0.2),
                ),
                const Spacer(),
                SizedBox(
                  width: double.infinity,
                  height: 42,
                  child: FilledButton.icon(
                    onPressed: () => _openApp(context, app),
                    style: FilledButton.styleFrom(
                      backgroundColor: t.accent,
                      foregroundColor: t.onAccent,
                      padding: EdgeInsets.zero,
                      elevation: 0,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    icon: const Icon(Icons.open_in_new_rounded, size: 16),
                    label: Text('Open'.tr, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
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

/// Skeleton while loading.
class _AppsLoadingSkeleton extends StatelessWidget {
  const _AppsLoadingSkeleton();

  @override
  Widget build(BuildContext context) {
    final t = _Tone(context);
    Widget block(double h, {double r = 24}) => Container(
          height: h,
          decoration: BoxDecoration(color: t.soft, borderRadius: BorderRadius.circular(r)),
        );
    return GridView.builder(
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
        mainAxisExtent: 246,
      ),
      itemCount: 4,
      itemBuilder: (_, __) => block(246),
    );
  }
}

/// Ensures pull-to-refresh works even when content does not fill the screen.
class _RefreshScrollable extends StatelessWidget {
  const _RefreshScrollable({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        return SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: child,
          ),
        );
      },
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

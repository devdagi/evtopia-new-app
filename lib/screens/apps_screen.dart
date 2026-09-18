import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gap/gap.dart';

import '../core/network/api_client.dart';
import '../models/mobile_app_model.dart';
import '../services/mobile_apps_service.dart';
import '../utils/image_url.dart';
import '../utils/safe_url.dart';
import '../widgets/optimized_network_image.dart';

final _mobileAppsServiceProvider = Provider<MobileAppsService>(
  (ref) => MobileAppsService(ApiClient()),
);

final mobileAppsProvider = FutureProvider<List<MobileAppModel>>((ref) {
  return ref.read(_mobileAppsServiceProvider).getApps();
});

/// Displays admin-managed apps with clean cards and Evtopia brand styling.
class AppsScreen extends ConsumerWidget {
  const AppsScreen({super.key});

  static const _primaryGreen = Color(0xFF2E7D32);

  Future<void> _reload(WidgetRef ref) async {
    ref.invalidate(mobileAppsProvider);
    await ref.read(mobileAppsProvider.future);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final appsAsync = ref.watch(mobileAppsProvider);

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        title: const Text(
          'Ecosystem Apps',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        centerTitle: true,
        elevation: 0,
        backgroundColor: isDark ? theme.colorScheme.surface : Colors.white,
      ),
      body: RefreshIndicator(
        color: _primaryGreen,
        onRefresh: () => _reload(ref),
        child: appsAsync.when(
          loading: () => const _AppsLoadingSkeleton(),
          error: (_, __) => const _RefreshScrollable(
            child: _EmptyState(
              icon: Icons.cloud_off_rounded,
              title: 'Could not load apps',
              subtitle: 'Check your connection and swipe down to retry',
            ),
          ),
          data: (apps) {
            if (apps.isEmpty) {
              return const _RefreshScrollable(
                child: _EmptyState(
                  icon: Icons.apps_rounded,
                  title: 'No apps available yet',
                  subtitle: 'Companion tools will appear here once published.',
                ),
              );
            }

            return CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(
                parent: BouncingScrollPhysics(),
              ),
              slivers: [
                // Section Label
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(22, 16, 22, 10),
                    child: Row(
                      children: [
                        Container(
                          width: 3,
                          height: 12,
                          decoration: BoxDecoration(
                            color: _primaryGreen,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                        const Gap(6),
                        Text(
                          'AVAILABLE APPS',
                          style: theme.textTheme.labelSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.9,
                            color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.75),
                          ),
                        ),
                        const Spacer(),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(
                            color: _primaryGreen.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            '${apps.length}',
                            style: const TextStyle(
                              color: _primaryGreen,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                // App Cards Grid
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 6, 20, 32),
                  sliver: SliverGrid(
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      crossAxisSpacing: 14,
                      mainAxisSpacing: 16,
                      childAspectRatio: 0.72,
                    ),
                    delegate: SliverChildBuilderDelegate(
                      (context, index) => _AppCard(app: apps[index]),
                      childCount: apps.length,
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Clean App Card with squircle icon and branded Launch button
class _AppCard extends StatelessWidget {
  const _AppCard({required this.app});

  final MobileAppModel app;

  static const _primaryGreen = Color(0xFF2E7D32);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => _openApp(context),
        borderRadius: BorderRadius.circular(20),
        child: Ink(
          decoration: BoxDecoration(
            color: isDark ? theme.colorScheme.surfaceContainerHighest : Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: theme.colorScheme.outlineVariant.withValues(alpha: isDark ? 0.3 : 0.45),
            ),
            boxShadow: isDark
                ? null
                : [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.04),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
          ),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                // App Icon
                Container(
                  width: 96,
                  height: 96,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.06),
                        blurRadius: 8,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(20),
                    child: OptimizedNetworkImage(
                      url: imageUrl(app.image),
                      width: 96,
                      height: 96,
                      cacheWidth: 192,
                      cacheHeight: 192,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => Container(
                        color: _primaryGreen.withValues(alpha: 0.12),
                        child: const Icon(
                          Icons.apps_rounded,
                          color: _primaryGreen,
                          size: 36,
                        ),
                      ),
                    ),
                  ),
                ),
                const Gap(10),

                // Title
                Expanded(
                  child: Center(
                    child: Text(
                      app.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        height: 1.2,
                        letterSpacing: -0.2,
                      ),
                    ),
                  ),
                ),
                const Gap(8),

                // Branded Launch Button
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 7),
                  decoration: BoxDecoration(
                    color: _primaryGreen.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        'Launch',
                        style: TextStyle(
                          color: _primaryGreen,
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Gap(4),
                      Icon(
                        Icons.open_in_new_rounded,
                        size: 13,
                        color: _primaryGreen,
                      ),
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

  Future<void> _openApp(BuildContext context) async {
    final opened = await openLinkInApp(
      context,
      app.link,
      title: app.title,
    );
    if (!opened && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not open app link'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }
}

/// Shimmer skeleton loader for Apps screen
class _AppsLoadingSkeleton extends StatelessWidget {
  const _AppsLoadingSkeleton();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final placeholderColor = isDark
        ? theme.colorScheme.surfaceContainerHighest
        : Colors.grey.shade200;

    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          Expanded(
            child: GridView.builder(
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                crossAxisSpacing: 14,
                mainAxisSpacing: 16,
                childAspectRatio: 0.72,
              ),
              itemCount: 4,
              itemBuilder: (_, __) => Container(
                decoration: BoxDecoration(
                  color: placeholderColor,
                  borderRadius: BorderRadius.circular(20),
                ),
              ),
            ),
          ),
        ],
      ),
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
          physics: const AlwaysScrollableScrollPhysics(
            parent: BouncingScrollPhysics(),
          ),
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
  const _EmptyState({
    required this.icon,
    required this.title,
    this.subtitle,
  });

  final IconData icon;
  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.6),
                shape: BoxShape.circle,
              ),
              child: Icon(
                icon,
                size: 46,
                color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.6),
              ),
            ),
            const Gap(16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
                letterSpacing: -0.2,
              ),
            ),
            if (subtitle != null) ...[
              const Gap(6),
              Text(
                subtitle!,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.8),
                  height: 1.4,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

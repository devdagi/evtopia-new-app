import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gap/gap.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../models/user_model.dart';
import '../providers/auth_provider.dart';
import '../providers/notification_provider.dart';
import '../providers/theme_provider.dart';
import '../utils/image_url.dart';
import '../utils/safe_url.dart';
import '../widgets/auth_ui_common.dart';
import '../widgets/theme_mode_tile.dart';
import 'legal_page_screen.dart';

/// Clears [MainShellScreen]'s floating bottom navigation bar when scrolling.
double _mainShellBottomInset(BuildContext context) =>
    MediaQuery.paddingOf(context).bottom + 96;

/// Profile tab — modern, polished account hub with Evtopia brand styling.
class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  bool _notificationCountRefreshed = false;

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authProvider);
    final user = authState.user;

    if (user != null && !_notificationCountRefreshed) {
      _notificationCountRefreshed = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        ref.read(notificationProvider.notifier).refreshUnreadCount(user.id);
      });
    }

    if (authState.isLoading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: user == null ? _GuestProfile(onLogin: _goLogin) : _AuthenticatedProfile(user: user),
    );
  }

  void _goLogin() {
    Navigator.of(context).pushReplacementNamed('/login');
  }
}

class _AuthenticatedProfile extends ConsumerWidget {
  const _AuthenticatedProfile({required this.user});

  final UserModel user;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final unread = ref.watch(notificationProvider).unreadCount;
    final themePref = ref.watch(themePreferenceProvider);
    final isDark = theme.brightness == Brightness.dark;

    return CustomScrollView(
      physics: const BouncingScrollPhysics(),
      slivers: [
        SliverToBoxAdapter(
          child: _ProfileHero(
            name: user.name.isNotEmpty ? user.name : 'Evtopia Member',
            subtitle: user.phone?.isNotEmpty == true ? user.phone! : user.email,
            profilePhoto: user.profilePhoto,
            verified: user.emailVerified,
            onEdit: () => Navigator.of(context).pushNamed('/edit-profile'),
          ),
        ),

        // Quick Hub Row (My Ev, Liked EVs, Notifications)
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
          sliver: SliverToBoxAdapter(
            child: _QuickHubBar(
              unreadCount: unread,
              onMyCar: () => Navigator.of(context).pushNamed('/my-car'),
              onLikedEvs: () => Navigator.of(context).pushNamed('/liked-evs'),
              onNotifications: () => Navigator.of(context).pushNamed('/notifications'),
            ),
          ),
        ),

        // Shortcuts Section
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
          sliver: SliverToBoxAdapter(
            child: _MenuCard(
              title: 'EXPLORE & SERVICES',
              children: [
                _MenuTile(
                  icon: Icons.garage_rounded,
                  title: 'My Ev',
                  subtitle: 'Manage your registered EV details',
                  onTap: () => Navigator.of(context).pushNamed('/my-car'),
                ),
                _MenuTile(
                  icon: Icons.favorite_rounded,
                  title: 'Liked EVs',
                  subtitle: 'Saved listings and favorites',
                  iconColor: const Color(0xFFE53935),
                  onTap: () => Navigator.of(context).pushNamed('/liked-evs'),
                ),
                _MenuTile(
                  icon: Icons.storefront_rounded,
                  title: 'Dealers & Showrooms',
                  subtitle: 'Browse EV dealerships and showrooms',
                  onTap: () => Navigator.of(context).pushNamed('/dealers'),
                ),
                _MenuTile(
                  icon: Icons.build_circle_rounded,
                  title: 'EV Services',
                  subtitle: 'Book vehicle diagnostics and service',
                  onTap: () => Navigator.of(context).pushNamed('/our-service'),
                ),
                _MenuTile(
                  icon: Icons.apps_rounded,
                  title: 'Ecosystem Apps',
                  subtitle: 'Companion tools and charging apps',
                  onTap: () => Navigator.of(context).pushNamed('/apps'),
                  showDivider: false,
                ),
              ],
            ),
          ),
        ),

        // Sell Your EV Promotional Banner
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
          sliver: SliverToBoxAdapter(
            child: _SellCarPromo(
              onTap: () => Navigator.of(context).pushNamed('/post-car'),
            ),
          ),
        ),

        // Account Management Section
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
          sliver: SliverToBoxAdapter(
            child: _MenuCard(
              title: 'ACCOUNT',
              children: [
                _MenuTile(
                  icon: Icons.person_rounded,
                  title: 'Edit Profile',
                  subtitle: 'Update personal details, country and phone',
                  onTap: () => Navigator.of(context).pushNamed('/edit-profile'),
                ),
                if (!user.emailVerified)
                  _MenuTile(
                    icon: Icons.mark_email_unread_rounded,
                    title: 'Verify Email',
                    subtitle: 'Secure your account',
                    iconColor: Colors.orange.shade800,
                    badge: 'Action needed',
                    badgeColor: Colors.orange.shade800,
                    onTap: () => Navigator.of(context).pushNamed('/verify-email'),
                  ),
                _MenuTile(
                  icon: Icons.notifications_rounded,
                  title: 'Notifications',
                  subtitle: unread > 0 ? '$unread unread updates' : 'Alerts and updates',
                  badge: unread > 0 ? (unread > 99 ? '99+' : '$unread') : null,
                  badgeColor: theme.colorScheme.error,
                  onTap: () => Navigator.of(context).pushNamed('/notifications'),
                ),
                _MenuTile(
                  icon: themePref.icon,
                  title: 'Appearance',
                  subtitle: themePref.label,
                  onTap: () => showThemePickerSheet(context, ref),
                  showDivider: false,
                ),
              ],
            ),
          ),
        ),

        // Support & Info Section
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
          sliver: SliverToBoxAdapter(
            child: _MenuCard(
              title: 'SUPPORT',
              children: [
                _MenuTile(
                  icon: Icons.help_outline_rounded,
                  title: 'Help Center',
                  subtitle: 'Contact our support team',
                  onTap: () => _launchHelpEmail(context),
                ),
                _MenuTile(
                  icon: Icons.info_outline_rounded,
                  title: 'About Evtopia',
                  subtitle: 'Information about the platform',
                  onTap: () => Navigator.of(context).pushNamed('/about'),
                ),
                _MenuTile(
                  icon: Icons.description_outlined,
                  title: 'Terms & Conditions',
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const LegalPageScreen(
                        slug: 'terms-and-conditions',
                        title: 'Terms and Conditions',
                      ),
                    ),
                  ),
                ),
                _MenuTile(
                  icon: Icons.privacy_tip_outlined,
                  title: 'Privacy Policy',
                  showDivider: false,
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const LegalPageScreen(
                        slug: 'privacy-policy',
                        title: 'Privacy Policy',
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),

        // Logout Button
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 12),
          sliver: SliverToBoxAdapter(
            child: InkWell(
              onTap: () async {
                final confirm = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                    title: const Text('Log out of Evtopia?'),
                    content: const Text('Are you sure you want to log out of your account?'),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.of(ctx).pop(false),
                        child: const Text('Cancel'),
                      ),
                      FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: theme.colorScheme.error,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        onPressed: () => Navigator.of(ctx).pop(true),
                        child: const Text('Log Out'),
                      ),
                    ],
                  ),
                );

                if (confirm == true) {
                  await ref.read(authProvider.notifier).logout();
                  if (context.mounted) {
                    Navigator.of(context).pushReplacementNamed('/login');
                  }
                }
              },
              borderRadius: BorderRadius.circular(16),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 14),
                decoration: BoxDecoration(
                  color: isDark
                      ? theme.colorScheme.error.withValues(alpha: 0.1)
                      : theme.colorScheme.error.withValues(alpha: 0.06),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: theme.colorScheme.error.withValues(alpha: 0.25),
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.logout_rounded,
                      size: 19,
                      color: theme.colorScheme.error,
                    ),
                    const Gap(8),
                    Text(
                      'Log Out',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14.5,
                        color: theme.colorScheme.error,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),

        // Version Info
        SliverToBoxAdapter(
          child: FutureBuilder<PackageInfo>(
            future: PackageInfo.fromPlatform(),
            builder: (context, snapshot) {
              final version = snapshot.data?.version;
              return Padding(
                padding: const EdgeInsets.only(top: 8, bottom: 8),
                child: Center(
                  child: Text(
                    version != null ? 'Evtopia v$version' : 'Evtopia',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.45),
                    ),
                  ),
                ),
              );
            },
          ),
        ),

        SliverToBoxAdapter(
          child: SizedBox(height: _mainShellBottomInset(context)),
        ),
      ],
    );
  }

  Future<void> _launchHelpEmail(BuildContext context) async {
    final uri = Uri(
      scheme: 'mailto',
      path: 'info@evtopia.co',
      query: 'subject=${Uri.encodeComponent('Evtopia Support')}',
    );
    final launched = await launchAllowedUri(uri);
    if (!launched && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not open email client'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }
}

/// Rich, clean Evtopia Green Hero Banner (elegant, without neon flash)
class _ProfileHero extends StatelessWidget {
  const _ProfileHero({
    required this.name,
    required this.subtitle,
    this.profilePhoto,
    this.verified = false,
    this.isGuest = false,
    this.onEdit,
  });

  final String name;
  final String subtitle;
  final String? profilePhoto;
  final bool verified;
  final bool isGuest;
  final VoidCallback? onEdit;

  static const _deepGreen = Color(0xFF1B5E20);
  static const _primaryGreen = Color(0xFF2E7D32);

  @override
  Widget build(BuildContext context) {
    final topPadding = MediaQuery.paddingOf(context).top;

    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(20, topPadding + 14, 20, 24),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [_deepGreen, _primaryGreen],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.only(
          bottomLeft: Radius.circular(28),
          bottomRight: Radius.circular(28),
        ),
      ),
      child: Column(
        children: [
          // Top row with title and Edit button
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'My Profile',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.2,
                ),
              ),
              if (!isGuest && onEdit != null)
                Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: onEdit,
                    borderRadius: BorderRadius.circular(16),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.25),
                        ),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.edit_rounded, size: 14, color: Colors.white),
                          Gap(6),
                          Text(
                            'Edit',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const Gap(18),

          // Clean Profile Photo with white circle border
          Center(
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.12),
                        blurRadius: 16,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: CircleAvatar(
                    radius: 46,
                    backgroundColor: _primaryGreen.withValues(alpha: 0.15),
                    backgroundImage: !isGuest &&
                            profilePhoto != null &&
                            profilePhoto!.isNotEmpty
                        ? CachedNetworkImageProvider(imageUrl(profilePhoto!))
                        : null,
                    child: isGuest ||
                            profilePhoto == null ||
                            profilePhoto!.isEmpty
                        ? (isGuest
                            ? ClipOval(
                                child: Image.asset(
                                  kEvtopiaLogoAsset,
                                  width: 92,
                                  height: 92,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, __, ___) => const Icon(
                                    Icons.person_rounded,
                                    size: 46,
                                    color: _primaryGreen,
                                  ),
                                ),
                              )
                            : Text(
                                name.isNotEmpty ? name[0].toUpperCase() : '?',
                                style: const TextStyle(
                                  fontSize: 34,
                                  fontWeight: FontWeight.w800,
                                  color: _primaryGreen,
                                ),
                              ))
                        : null,
                  ),
                ),

                // Verified Badge
                if (verified)
                  Positioned(
                    right: 0,
                    bottom: 0,
                    child: Container(
                      padding: const EdgeInsets.all(3),
                      decoration: const BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.verified_rounded,
                        color: Color(0xFF10B981),
                        size: 20,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const Gap(14),

          // Name
          Text(
            name,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 21,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.3,
            ),
          ),
          const Gap(3),

          // Subtitle
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.85),
              fontSize: 13.5,
              fontWeight: FontWeight.w500,
            ),
          ),
          const Gap(10),

          // Status Badge Pill
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.25),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  isGuest
                      ? Icons.explore_rounded
                      : (verified ? Icons.check_circle_rounded : Icons.schedule_rounded),
                  size: 13,
                  color: Colors.white,
                ),
                const Gap(6),
                Text(
                  isGuest
                      ? 'Guest Explorer'
                      : (verified ? 'Verified Member' : 'Email Unverified'),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Clean, elevated Quick Actions Hub Bar
class _QuickHubBar extends StatelessWidget {
  const _QuickHubBar({
    required this.unreadCount,
    required this.onMyCar,
    required this.onLikedEvs,
    required this.onNotifications,
  });

  final int unreadCount;
  final VoidCallback onMyCar;
  final VoidCallback onLikedEvs;
  final VoidCallback onNotifications;

  static const _primaryGreen = Color(0xFF2E7D32);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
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
                  blurRadius: 14,
                  offset: const Offset(0, 4),
                ),
              ],
      ),
      child: Row(
        children: [
          Expanded(
            child: _QuickHubItem(
              icon: Icons.garage_rounded,
              label: 'My Ev',
              iconColor: _primaryGreen,
              onTap: onMyCar,
            ),
          ),
          Container(
            height: 32,
            width: 1,
            color: theme.colorScheme.outlineVariant.withValues(alpha: 0.35),
          ),
          Expanded(
            child: _QuickHubItem(
              icon: Icons.favorite_rounded,
              label: 'Saved EVs',
              iconColor: const Color(0xFFE53935),
              onTap: onLikedEvs,
            ),
          ),
          Container(
            height: 32,
            width: 1,
            color: theme.colorScheme.outlineVariant.withValues(alpha: 0.35),
          ),
          Expanded(
            child: _QuickHubItem(
              icon: Icons.notifications_rounded,
              label: 'Alerts',
              iconColor: const Color(0xFF1E88E5),
              badgeCount: unreadCount,
              onTap: onNotifications,
            ),
          ),
        ],
      ),
    );
  }
}

class _QuickHubItem extends StatelessWidget {
  const _QuickHubItem({
    required this.icon,
    required this.label,
    required this.iconColor,
    required this.onTap,
    this.badgeCount,
  });

  final IconData icon;
  final String label;
  final Color iconColor;
  final VoidCallback onTap;
  final int? badgeCount;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: iconColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(icon, color: iconColor, size: 21),
                ),
                if (badgeCount != null && badgeCount! > 0)
                  Positioned(
                    top: -4,
                    right: -4,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.error,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      constraints: const BoxConstraints(minWidth: 17, minHeight: 17),
                      child: Text(
                        badgeCount! > 99 ? '99+' : '$badgeCount',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 9.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const Gap(6),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w700,
                letterSpacing: -0.1,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Branded Evtopia Sell Your EV Banner
class _SellCarPromo extends StatelessWidget {
  const _SellCarPromo({required this.onTap});

  final VoidCallback onTap;

  static const _deepGreen = Color(0xFF1B5E20);
  static const _primaryGreen = Color(0xFF2E7D32);

  @override
  Widget build(BuildContext context) {
    return Material(
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Ink(
          padding: const EdgeInsets.all(16),
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [_deepGreen, _primaryGreen],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(
                  Icons.directions_car_filled_rounded,
                  color: Colors.white,
                  size: 22,
                ),
              ),
              const Gap(14),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Sell your EV',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 15.5,
                        letterSpacing: -0.2,
                      ),
                    ),
                    Gap(2),
                    Text(
                      'List your vehicle and reach buyers',
                      style: TextStyle(
                        color: Colors.white70,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Post Ad',
                      style: TextStyle(
                        color: _deepGreen,
                        fontWeight: FontWeight.w800,
                        fontSize: 12.5,
                      ),
                    ),
                    Gap(4),
                    Icon(Icons.arrow_forward_rounded, size: 13, color: _deepGreen),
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

class _MenuCard extends StatelessWidget {
  const _MenuCard({
    required this.title,
    required this.children,
  });

  final String title;
  final List<_MenuTile> children;

  static const _primaryGreen = Color(0xFF2E7D32);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 8),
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
                title,
                style: theme.textTheme.labelSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.9,
                  color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.75),
                ),
              ),
            ],
          ),
        ),
        Container(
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
                      blurRadius: 14,
                      offset: const Offset(0, 4),
                    ),
                  ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: Column(children: children),
          ),
        ),
      ],
    );
  }
}

class _MenuTile extends StatelessWidget {
  const _MenuTile({
    required this.icon,
    required this.title,
    this.subtitle,
    this.badge,
    this.badgeColor,
    this.iconColor,
    required this.onTap,
    this.showDivider = true,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final String? badge;
  final Color? badgeColor;
  final Color? iconColor;
  final VoidCallback onTap;
  final bool showDivider;

  static const _primaryGreen = Color(0xFF2E7D32);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = iconColor ?? _primaryGreen;

    return Column(
      children: [
        Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
              child: Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: Icon(icon, color: color, size: 20),
                  ),
                  const Gap(14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.1,
                          ),
                        ),
                        if (subtitle != null) ...[
                          const Gap(2),
                          Text(
                            subtitle!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.75),
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (badge != null) ...[
                    Container(
                      margin: const EdgeInsets.only(right: 6),
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
                      decoration: BoxDecoration(
                        color: badgeColor ?? theme.colorScheme.error,
                        borderRadius: BorderRadius.circular(7),
                      ),
                      child: Text(
                        badge!,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                  Icon(
                    Icons.chevron_right_rounded,
                    color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.45),
                    size: 19,
                  ),
                ],
              ),
            ),
          ),
        ),
        if (showDivider)
          Divider(
            height: 1,
            indent: 68,
            endIndent: 16,
            color: theme.colorScheme.outlineVariant.withValues(alpha: 0.25),
          ),
      ],
    );
  }
}

class _GuestProfile extends StatelessWidget {
  const _GuestProfile({required this.onLogin});

  final VoidCallback onLogin;

  static const _primaryGreen = Color(0xFF2E7D32);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return CustomScrollView(
      physics: const BouncingScrollPhysics(),
      slivers: [
        const SliverToBoxAdapter(
          child: _ProfileHero(
            name: 'Welcome to Evtopia',
            subtitle: 'Sign in to access your saved garage and listings',
            isGuest: true,
          ),
        ),

        // Sign in Card
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
          sliver: SliverToBoxAdapter(
            child: Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: isDark ? theme.colorScheme.surfaceContainerHighest : Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: _primaryGreen.withValues(alpha: 0.2),
                ),
                boxShadow: isDark
                    ? null
                    : [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.04),
                          blurRadius: 14,
                          offset: const Offset(0, 4),
                        ),
                      ],
              ),
              child: Column(
                children: [
                  const Text(
                    'Unlock Full EV Experience',
                    style: TextStyle(
                      fontSize: 16.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.2,
                    ),
                  ),
                  const Gap(6),
                  Text(
                    'Sign in to manage your vehicles, book maintenance services, and save your preferred listings.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      height: 1.35,
                    ),
                  ),
                  const Gap(16),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: onLogin,
                      style: AuthUiCommon.primaryButtonStyle(),
                      child: const Text('Sign in'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),

        // Explore Menu
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
          sliver: SliverToBoxAdapter(
            child: _MenuCard(
              title: 'EXPLORE',
              children: [
                _MenuTile(
                  icon: Icons.apps_rounded,
                  title: 'Ecosystem Apps',
                  subtitle: 'Companion tools and charging apps',
                  onTap: () => Navigator.of(context).pushNamed('/apps'),
                ),
                _MenuTile(
                  icon: Icons.info_outline_rounded,
                  title: 'About Evtopia',
                  subtitle: 'About our platform and services',
                  onTap: () => Navigator.of(context).pushNamed('/about'),
                ),
                _MenuTile(
                  icon: Icons.description_outlined,
                  title: 'Terms & Conditions',
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const LegalPageScreen(
                        slug: 'terms-and-conditions',
                        title: 'Terms and Conditions',
                      ),
                    ),
                  ),
                ),
                _MenuTile(
                  icon: Icons.privacy_tip_outlined,
                  title: 'Privacy Policy',
                  showDivider: false,
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const LegalPageScreen(
                        slug: 'privacy-policy',
                        title: 'Privacy Policy',
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),

        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.only(top: 32, bottom: 8),
            child: Text(
              'Browse EVs, compare specs, and explore dealers freely',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.5),
              ),
            ),
          ),
        ),

        SliverToBoxAdapter(
          child: SizedBox(height: _mainShellBottomInset(context)),
        ),
      ],
    );
  }
}

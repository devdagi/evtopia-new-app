import '../core/i18n/app_strings.dart';
import '../providers/app_language_provider.dart';
import '../widgets/language_picker.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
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

// ─────────────────────────── Design tokens ───────────────────────────

const _kGreen300 = Color(0xFF4ADE80);
const _kRed = Color(0xFFE5484D);
const _kAmber = Color(0xFFE2A21B);

/// Soft monochrome palette with Evtopia green as the only accent
/// (same look as the My EV page). Follows the app's light / dark theme.
class _Palette {
  _Palette(BuildContext context) : isDark = Theme.of(context).brightness == Brightness.dark;

  final bool isDark;

  Color get bg => isDark ? const Color(0xFF0E1114) : const Color(0xFFEEF0F2);
  Color get card => isDark ? const Color(0xFF171B20) : const Color(0xFFF8F9FA);
  Color get cardAlt => isDark ? const Color(0xFF20262C) : const Color(0xFFE4E7EA);
  Color get sheet => isDark ? const Color(0xFF171B20) : Colors.white;
  Color get divider => isDark ? Colors.white.withValues(alpha: 0.06) : const Color(0xFFE6E9EC);
  Color get text => isDark ? Colors.white : const Color(0xFF111418);
  Color get muted => isDark ? Colors.white.withValues(alpha: 0.62) : const Color(0xFF5F6872);
  Color get faint => isDark ? Colors.white.withValues(alpha: 0.38) : const Color(0xFF98A1AB);
  Color get accent => isDark ? _kGreen300 : const Color(0xFF16A05A);
  Color get onAccent => isDark ? const Color(0xFF04140A) : Colors.white;
}

/// Profile tab — account hub.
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
    final p = _Palette(context);

    if (user != null && !_notificationCountRefreshed) {
      _notificationCountRefreshed = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        ref.read(notificationProvider.notifier).refreshUnreadCount(user.id);
      });
    }

    if (authState.isLoading) {
      return Scaffold(
        backgroundColor: p.bg,
        body: Center(child: CircularProgressIndicator(color: p.accent, strokeWidth: 2.5)),
      );
    }

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: p.isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: p.bg,
        body: SafeArea(
          bottom: false,
          child: user == null ? _GuestProfile(onLogin: _goLogin) : _AuthenticatedProfile(user: user),
        ),
      ),
    );
  }

  void _goLogin() {
    Navigator.of(context).pushReplacementNamed('/login');
  }
}

// ─────────────────────────── Signed-in ───────────────────────────

class _AuthenticatedProfile extends ConsumerWidget {
  const _AuthenticatedProfile({required this.user});

  final UserModel user;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = _Palette(context);
    final unread = ref.watch(notificationProvider).unreadCount;
    final themePref = ref.watch(themePreferenceProvider);
    final name = user.name.isNotEmpty ? user.name : 'Evtopia Member'.tr;
    final subtitle = user.phone?.isNotEmpty == true ? user.phone! : user.email;

    return CustomScrollView(
      physics: const BouncingScrollPhysics(),
      slivers: [
        SliverToBoxAdapter(
          child: _Header(
            title: 'Account'.tr,
            unread: unread,
            onNotifications: () => Navigator.of(context).pushNamed('/notifications'),
          ),
        ),

        // Membership card
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 6, 20, 0),
          sliver: SliverToBoxAdapter(
            child: _MemberCard(
              name: name,
              subtitle: subtitle,
              profilePhoto: user.profilePhoto,
              verified: user.emailVerified,
              onEdit: () => Navigator.of(context).pushNamed('/edit-profile'),
              onVerify: () => Navigator.of(context).pushNamed('/verify-email'),
            ).animate().fadeIn(duration: 400.ms).slideY(begin: 0.05, curve: Curves.easeOutCubic),
          ),
        ),

        // Quick actions (2 x 2)
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
          sliver: SliverToBoxAdapter(
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _ActionTile(
                        icon: Icons.garage_rounded,
                        title: 'My EV'.tr,
                        caption: 'Car, battery & reports'.tr,
                        highlight: true,
                        onTap: () => Navigator.of(context).pushNamed('/my-car'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _ActionTile(
                        icon: Icons.favorite_rounded,
                        title: 'Saved EVs'.tr,
                        caption: 'Your favorites'.tr,
                        onTap: () => Navigator.of(context).pushNamed('/liked-evs'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _ActionTile(
                        icon: Icons.apps_rounded,
                        title: 'Ecosystem Apps'.tr,
                        caption: 'Charging & tools'.tr,
                        onTap: () => Navigator.of(context).pushNamed('/apps'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _ActionTile(
                        icon: Icons.build_rounded,
                        title: 'Services'.tr,
                        caption: 'Book a check-up'.tr,
                        onTap: () => Navigator.of(context).pushNamed('/our-service'),
                      ),
                    ),
                  ],
                ),
              ],
            ).animate().fadeIn(delay: 80.ms, duration: 350.ms).slideY(begin: 0.06, curve: Curves.easeOutCubic),
          ),
        ),

        // Sell your EV
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 0),
          sliver: SliverToBoxAdapter(
            child: _SellCarPromo(onTap: () => Navigator.of(context).pushNamed('/post-car'))
                .animate()
                .fadeIn(delay: 120.ms, duration: 350.ms),
          ),
        ),

        // Explore
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 26, 20, 0),
          sliver: SliverToBoxAdapter(
            child: _MenuSection(
              title: 'Explore'.tr,
              children: [
                _MenuTile(
                  icon: Icons.garage_outlined,
                  title: 'My EV'.tr,
                  subtitle: 'Your car, battery health and reports'.tr,
                  onTap: () => Navigator.of(context).pushNamed('/my-car'),
                ),
                _MenuTile(
                  icon: Icons.favorite_border_rounded,
                  title: 'Liked EVs'.tr,
                  subtitle: 'Saved listings and favorites'.tr,
                  onTap: () => Navigator.of(context).pushNamed('/liked-evs'),
                ),
                _MenuTile(
                  icon: Icons.storefront_outlined,
                  title: 'Dealers & Showrooms'.tr,
                  subtitle: 'Browse EV dealerships and showrooms'.tr,
                  onTap: () => Navigator.of(context).pushNamed('/dealers'),
                ),
                _MenuTile(
                  icon: Icons.build_circle_outlined,
                  title: 'EV Services'.tr,
                  subtitle: 'Book vehicle diagnostics and service'.tr,
                  onTap: () => Navigator.of(context).pushNamed('/our-service'),
                ),
                _MenuTile(
                  icon: Icons.notifications_none_rounded,
                  title: 'Alerts'.tr,
                  subtitle: unread > 0 ? '{n} unread'.trf({'n': unread}) : 'All caught up'.tr,
                  badge: unread > 0 ? (unread > 99 ? '99+' : '$unread') : null,
                  badgeColor: _kRed,
                  onTap: () => Navigator.of(context).pushNamed('/notifications'),
                ),
              ],
            ),
          ),
        ),

        // Account
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 22, 20, 0),
          sliver: SliverToBoxAdapter(
            child: _MenuSection(
              title: 'Account'.tr,
              children: [
                _MenuTile(
                  icon: Icons.person_outline_rounded,
                  title: 'Edit Profile'.tr,
                  subtitle: 'Personal details, country and phone'.tr,
                  onTap: () => Navigator.of(context).pushNamed('/edit-profile'),
                ),
                if (!user.emailVerified)
                  _MenuTile(
                    icon: Icons.mark_email_unread_outlined,
                    title: 'Verify Email'.tr,
                    subtitle: 'Secure your account'.tr,
                    tint: _kAmber,
                    badge: 'Action needed'.tr,
                    badgeColor: _kAmber,
                    onTap: () => Navigator.of(context).pushNamed('/verify-email'),
                  ),
                _MenuTile(
                  icon: Icons.notifications_none_rounded,
                  title: 'Notifications'.tr,
                  subtitle: unread > 0 ? '{n} unread updates'.trf({'n': unread}) : 'Alerts and updates'.tr,
                  badge: unread > 0 ? (unread > 99 ? '99+' : '$unread') : null,
                  badgeColor: _kRed,
                  onTap: () => Navigator.of(context).pushNamed('/notifications'),
                ),
                _MenuTile(
                  icon: themePref.icon,
                  title: 'Appearance'.tr,
                  subtitle: themePref.label,
                  onTap: () => showThemePickerSheet(context, ref),
                ),
                _MenuTile(
                  icon: Icons.translate_rounded,
                  title: 'Language'.tr,
                  subtitle: languageName(ref.watch(appLanguageProvider)),
                  onTap: () => showLanguagePickerSheet(context, ref),
                ),
              ],
            ),
          ),
        ),

        // Support
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 22, 20, 0),
          sliver: SliverToBoxAdapter(
            child: _MenuSection(
              title: 'Support'.tr,
              children: [
                _MenuTile(
                  icon: Icons.help_outline_rounded,
                  title: 'Help Center'.tr,
                  subtitle: 'Contact our support team'.tr,
                  onTap: () => _launchHelpEmail(context),
                ),
                _MenuTile(
                  icon: Icons.info_outline_rounded,
                  title: 'About Evtopia'.tr,
                  subtitle: 'Information about the platform'.tr,
                  onTap: () => Navigator.of(context).pushNamed('/about'),
                ),
                _MenuTile(
                  icon: Icons.description_outlined,
                  title: 'Terms & Conditions'.tr,
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => LegalPageScreen(
                        slug: 'terms-and-conditions',
                        title: 'Terms and Conditions'.tr,
                      ),
                    ),
                  ),
                ),
                _MenuTile(
                  icon: Icons.privacy_tip_outlined,
                  title: 'Privacy Policy'.tr,
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => LegalPageScreen(
                        slug: 'privacy-policy',
                        title: 'Privacy Policy'.tr,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),

        // Log out
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 26, 20, 0),
          sliver: SliverToBoxAdapter(
            child: _LogoutButton(onTap: () => _confirmLogout(context, ref)),
          ),
        ),

        // Version
        SliverToBoxAdapter(child: _VersionLabel(color: p.faint)),

        SliverToBoxAdapter(
          child: SizedBox(height: _mainShellBottomInset(context)),
        ),
      ],
    );
  }

  Future<void> _confirmLogout(BuildContext context, WidgetRef ref) async {
    final p = _Palette(context);
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: p.sheet,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Text('Log out of Evtopia?'.tr, style: TextStyle(color: p.text, fontWeight: FontWeight.w700)),
        content: Text(
          'Are you sure you want to log out of your account?'.tr,
          style: TextStyle(color: p.muted, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            style: TextButton.styleFrom(foregroundColor: p.text),
            child: Text('Cancel'.tr),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: _kRed,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text('Log Out'.tr),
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
        SnackBar(
          content: Text('Could not open email client'.tr),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }
}

// ─────────────────────────── Header ───────────────────────────

class _Header extends StatelessWidget {
  const _Header({required this.title, this.unread = 0, this.onNotifications, this.onEdit});

  final String title;
  final int unread;
  final VoidCallback? onNotifications;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    final p = _Palette(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 14, 20, 10),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: TextStyle(color: p.text, fontSize: 28, fontWeight: FontWeight.w700, letterSpacing: -0.6),
            ),
          ),
          if (onNotifications != null)
            _SquareButton(
              icon: Icons.notifications_none_rounded,
              tooltip: 'Notifications'.tr,
              badge: unread,
              onTap: onNotifications!,
            ),
          if (onEdit != null) ...[
            const SizedBox(width: 10),
            _SquareButton(icon: Icons.edit_outlined, tooltip: 'Edit profile'.tr, onTap: onEdit!),
          ],
        ],
      ),
    );
  }
}

class _SquareButton extends StatelessWidget {
  const _SquareButton({required this.icon, required this.tooltip, required this.onTap, this.badge = 0});

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final int badge;

  @override
  Widget build(BuildContext context) {
    final p = _Palette(context);
    return Tooltip(
      message: tooltip,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Material(
            color: p.card,
            shape: const CircleBorder(),
            child: InkWell(
              onTap: onTap,
              customBorder: const CircleBorder(),
              child: SizedBox(width: 48, height: 48, child: Icon(icon, size: 22, color: p.text)),
            ),
          ),
          if (badge > 0)
            Positioned(top: -3, right: -3, child: IgnorePointer(child: _CountBadge(count: badge))),
        ],
      ),
    );
  }
}

class _CountBadge extends StatelessWidget {
  const _CountBadge({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final p = _Palette(context);
    return Container(
      constraints: const BoxConstraints(minWidth: 18, minHeight: 18),
      padding: const EdgeInsets.symmetric(horizontal: 5),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: _kRed,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: p.bg, width: 2),
      ),
      child: Text(
        count > 99 ? '99+' : '$count',
        style: const TextStyle(color: Colors.white, fontSize: 9.5, fontWeight: FontWeight.w800, height: 1.2),
      ),
    );
  }
}

// ─────────────────────────── Membership card ───────────────────────────

class _Avatar extends StatelessWidget {
  const _Avatar({required this.name, this.profilePhoto, this.isGuest = false, this.size = 60});

  final String name;
  final String? profilePhoto;
  final bool isGuest;
  final double size;

  @override
  Widget build(BuildContext context) {
    final hasPhoto = !isGuest && profilePhoto != null && profilePhoto!.isNotEmpty;

    Widget child;
    if (hasPhoto) {
      child = CachedNetworkImage(
        imageUrl: imageUrl(profilePhoto!),
        width: size,
        height: size,
        fit: BoxFit.cover,
        placeholder: (_, __) => Container(color: Colors.white.withValues(alpha: 0.2)),
        errorWidget: (_, __, ___) => _initial(),
      );
    } else if (isGuest) {
      child = Container(
        color: Colors.white,
        padding: EdgeInsets.all(size * 0.12),
        child: Image.asset(
          kEvtopiaLogoAsset,
          fit: BoxFit.contain,
          errorBuilder: (_, __, ___) => Icon(Icons.person_rounded, size: size * 0.5, color: _kCardDeep),
        ),
      );
    } else {
      child = _initial();
    }

    return Container(
      width: size + 6,
      height: size + 6,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.white.withValues(alpha: 0.35),
      ),
      child: ClipOval(child: SizedBox(width: size, height: size, child: child)),
    );
  }

  Widget _initial() => Container(
        color: Colors.white,
        alignment: Alignment.center,
        child: Text(
          name.isNotEmpty ? name[0].toUpperCase() : '?',
          style: TextStyle(fontSize: size * 0.42, fontWeight: FontWeight.w800, color: _kCardDeep),
        ),
      );
}

const _kCardDeep = Color(0xFF0B3D24);
const _kCardMid = Color(0xFF13693D);
const _kCardBright = Color(0xFF1FA45F);

/// Green, wallet-style membership card at the top of the profile.
class _MemberCard extends StatelessWidget {
  const _MemberCard({
    required this.name,
    required this.subtitle,
    required this.verified,
    required this.onEdit,
    this.onVerify,
    this.profilePhoto,
    this.guest = false,
  });

  final String name;
  final String subtitle;
  final String? profilePhoto;
  final bool verified;
  final bool guest;
  final VoidCallback onEdit;
  final VoidCallback? onVerify;

  @override
  Widget build(BuildContext context) {
    final p = _Palette(context);

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        boxShadow: [
          BoxShadow(
            color: _kCardMid.withValues(alpha: p.isDark ? 0.25 : 0.28),
            blurRadius: 28,
            offset: const Offset(0, 14),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(28),
        child: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [_kCardDeep, _kCardMid, _kCardBright],
              stops: [0, 0.55, 1],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
          child: Stack(
            children: [
              // decorative rings
              Positioned(
                right: -60,
                top: -70,
                child: _Ring(size: 220, alpha: 0.10),
              ),
              Positioned(
                right: 30,
                top: -30,
                child: _Ring(size: 120, alpha: 0.08),
              ),
              Positioned(
                right: 16,
                bottom: 12,
                child: Icon(Icons.bolt_rounded, size: 76, color: Colors.white.withValues(alpha: 0.07)),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // top line
                    Row(
                      children: [
                        Text(
                          'EVTOPIA',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.9),
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 3,
                          ),
                        ),
                        const Spacer(),
                        Text(
                          guest ? 'GUEST'.tr : 'MEMBER'.tr,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.6),
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 2,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    Row(
                      children: [
                        _Avatar(name: name, profilePhoto: profilePhoto, isGuest: guest, size: 58),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 20,
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: -0.3,
                                      ),
                                    ),
                                  ),
                                  if (verified) ...[
                                    const SizedBox(width: 6),
                                    const Icon(Icons.verified_rounded, color: Colors.white, size: 18),
                                  ],
                                ],
                              ),
                              const SizedBox(height: 3),
                              Text(
                                subtitle,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(color: Colors.white.withValues(alpha: 0.75), fontSize: 13, height: 1.3),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    Row(
                      children: [
                        if (!guest)
                          Flexible(child: _CardChip(verified: verified, onVerify: verified ? null : onVerify)),
                        if (!guest) const Spacer(),
                        if (guest)
                          Expanded(child: _CardButton(label: 'Sign in'.tr, icon: Icons.login_rounded, onTap: onEdit, filled: true))
                        else
                          _CardButton(label: 'Edit profile'.tr, icon: Icons.edit_rounded, onTap: onEdit),
                      ],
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

class _Ring extends StatelessWidget {
  const _Ring({required this.size, required this.alpha});

  final double size;
  final double alpha;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white.withValues(alpha: alpha), width: 18),
      ),
    );
  }
}

class _CardChip extends StatelessWidget {
  const _CardChip({required this.verified, this.onVerify});

  final bool verified;
  final VoidCallback? onVerify;

  @override
  Widget build(BuildContext context) {
    final chip = Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: verified ? Colors.white.withValues(alpha: 0.16) : const Color(0xFFFFD27A).withValues(alpha: 0.95),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            verified ? Icons.check_circle_rounded : Icons.mark_email_unread_rounded,
            size: 14,
            color: verified ? Colors.white : const Color(0xFF5A3A00),
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              verified ? 'Verified member'.tr : 'Verify email'.tr,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: verified ? Colors.white : const Color(0xFF5A3A00),
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
    if (onVerify == null) return chip;
    return GestureDetector(onTap: onVerify, behavior: HitTestBehavior.opaque, child: chip);
  }
}

class _CardButton extends StatelessWidget {
  const _CardButton({required this.label, required this.icon, required this.onTap, this.filled = false});

  final String label;
  final IconData icon;
  final VoidCallback onTap;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final fg = filled ? _kCardDeep : Colors.white;
    return Material(
      color: filled ? Colors.white : Colors.white.withValues(alpha: 0.16),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: 14, vertical: filled ? 13 : 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 15, color: fg),
              const SizedBox(width: 6),
              Text(label, style: TextStyle(color: fg, fontSize: filled ? 14.5 : 12.5, fontWeight: FontWeight.w700)),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────── Quick actions ───────────────────────────

class _ActionTile extends StatelessWidget {
  const _ActionTile({
    required this.icon,
    required this.title,
    required this.caption,
    required this.onTap,
    this.highlight = false,
    this.badge = 0,
  });

  final IconData icon;
  final String title;
  final String caption;
  final VoidCallback onTap;
  final bool highlight;
  final int badge;

  @override
  Widget build(BuildContext context) {
    final p = _Palette(context);
    final bg = highlight ? p.accent.withValues(alpha: p.isDark ? 0.16 : 0.12) : p.card;

    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(22),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(22),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 12, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: highlight ? p.accent : p.accent.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: Icon(icon, size: 21, color: highlight ? p.onAccent : p.accent),
                  ),
                  const Spacer(),
                  if (badge > 0)
                    _CountBadge(count: badge)
                  else
                    Icon(Icons.arrow_outward_rounded, size: 17, color: p.faint),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: p.text, fontSize: 15, fontWeight: FontWeight.w700, letterSpacing: -0.2),
              ),
              const SizedBox(height: 2),
              Text(
                caption,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: p.muted, fontSize: 12),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────── Sell banner ───────────────────────────

class _SellCarPromo extends StatelessWidget {
  const _SellCarPromo({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = _Palette(context);
    final bg = p.isDark ? const Color(0xFF1B2229) : const Color(0xFF14191F);

    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(24),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Stack(
          children: [
            Positioned(
              right: -24,
              bottom: -30,
              child: Icon(
                Icons.directions_car_filled_rounded,
                size: 130,
                color: Colors.white.withValues(alpha: 0.06),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(18),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Sell your EV'.tr,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.2,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'List your vehicle and reach buyers'.tr,
                          style: TextStyle(color: Colors.white.withValues(alpha: 0.65), fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Container(
                    width: 48,
                    height: 48,
                    decoration: const BoxDecoration(color: _kGreen300, shape: BoxShape.circle),
                    child: const Icon(Icons.add_rounded, color: Color(0xFF04140A), size: 26),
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

// ─────────────────────────── Menu ───────────────────────────

class _MenuSection extends StatelessWidget {
  const _MenuSection({required this.title, required this.children});

  final String title;
  final List<_MenuTile> children;

  @override
  Widget build(BuildContext context) {
    final p = _Palette(context);
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      rows.add(children[i]);
      if (i < children.length - 1) {
        rows.add(Divider(height: 1, thickness: 1, indent: 68, endIndent: 16, color: p.divider));
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 10),
          child: Text(
            title,
            style: TextStyle(color: p.text, fontSize: 17, fontWeight: FontWeight.w700, letterSpacing: -0.2),
          ),
        ),
        Material(
          color: p.card,
          borderRadius: BorderRadius.circular(22),
          clipBehavior: Clip.antiAlias,
          child: Column(children: rows),
        ),
      ],
    );
  }
}

class _MenuTile extends StatelessWidget {
  const _MenuTile({
    required this.icon,
    required this.title,
    required this.onTap,
    this.subtitle,
    this.badge,
    this.badgeColor,
    this.tint,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final String? badge;
  final Color? badgeColor;
  final Color? tint;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = _Palette(context);
    final color = tint ?? p.accent;

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: color, size: 20),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(color: p.text, fontSize: 15, fontWeight: FontWeight.w600, letterSpacing: -0.1),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitle!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: p.muted, fontSize: 12.5),
                    ),
                  ],
                ],
              ),
            ),
            if (badge != null) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: badgeColor ?? _kRed,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  badge!,
                  style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700),
                ),
              ),
            ],
            const SizedBox(width: 6),
            Icon(Icons.chevron_right_rounded, color: p.faint, size: 20),
          ],
        ),
      ),
    );
  }
}

class _LogoutButton extends StatelessWidget {
  const _LogoutButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 54,
      child: OutlinedButton.icon(
        onPressed: onTap,
        style: OutlinedButton.styleFrom(
          foregroundColor: _kRed,
          side: BorderSide(color: _kRed.withValues(alpha: 0.4)),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        ),
        icon: const Icon(Icons.logout_rounded, size: 20),
        label: Text('Log Out'.tr, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
      ),
    );
  }
}

class _VersionLabel extends StatelessWidget {
  const _VersionLabel({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<PackageInfo>(
      future: PackageInfo.fromPlatform(),
      builder: (context, snapshot) {
        final version = snapshot.data?.version;
        return Padding(
          padding: const EdgeInsets.only(top: 18, bottom: 8),
          child: Center(
            child: Text(
              version != null ? 'Evtopia v$version' : 'Evtopia',
              style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w500),
            ),
          ),
        );
      },
    );
  }
}

// ─────────────────────────── Guest ───────────────────────────

class _GuestProfile extends StatelessWidget {
  const _GuestProfile({required this.onLogin});

  final VoidCallback onLogin;

  @override
  Widget build(BuildContext context) {
    final p = _Palette(context);

    return CustomScrollView(
      physics: const BouncingScrollPhysics(),
      slivers: [
        SliverToBoxAdapter(child: _Header(title: 'Account'.tr)),

        // Welcome card + sign in
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 6, 20, 0),
          sliver: SliverToBoxAdapter(
            child: _MemberCard(
              name: 'Welcome to Evtopia'.tr,
              subtitle: 'Sign in to save EVs, manage your car and book services'.tr,
              verified: false,
              guest: true,
              onEdit: onLogin,
            ).animate().fadeIn(duration: 400.ms).slideY(begin: 0.05, curve: Curves.easeOutCubic),
          ),
        ),

        // Explore
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 26, 20, 0),
          sliver: SliverToBoxAdapter(
            child: _MenuSection(
              title: 'Explore'.tr,
              children: [
                _MenuTile(
                  icon: Icons.apps_rounded,
                  title: 'Ecosystem Apps'.tr,
                  subtitle: 'Companion tools and charging apps'.tr,
                  onTap: () => Navigator.of(context).pushNamed('/apps'),
                ),
                _MenuTile(
                  icon: Icons.info_outline_rounded,
                  title: 'About Evtopia'.tr,
                  subtitle: 'About our platform and services'.tr,
                  onTap: () => Navigator.of(context).pushNamed('/about'),
                ),
                _MenuTile(
                  icon: Icons.description_outlined,
                  title: 'Terms & Conditions'.tr,
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => LegalPageScreen(
                        slug: 'terms-and-conditions',
                        title: 'Terms and Conditions'.tr,
                      ),
                    ),
                  ),
                ),
                _MenuTile(
                  icon: Icons.privacy_tip_outlined,
                  title: 'Privacy Policy'.tr,
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => LegalPageScreen(
                        slug: 'privacy-policy',
                        title: 'Privacy Policy'.tr,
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
            padding: const EdgeInsets.only(top: 28, bottom: 8),
            child: Text(
              'Browse EVs, compare specs, and explore dealers freely'.tr,
              textAlign: TextAlign.center,
              style: TextStyle(color: p.faint, fontSize: 12),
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

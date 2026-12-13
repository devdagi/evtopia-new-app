import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/navigation/root_navigator.dart';
import '../core/network/api_client.dart';
import '../models/app_update_model.dart';
import '../services/app_update_service.dart';
import 'app_update_prompt.dart';
import '../core/i18n/app_strings.dart';

final _appUpdateServiceProvider = Provider<AppUpdateService>(
  (ref) => AppUpdateService(ApiClient()),
);

/// Checks for a new app release on startup and shows an update prompt when needed.
class AppUpdateChecker extends ConsumerStatefulWidget {
  const AppUpdateChecker({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<AppUpdateChecker> createState() => _AppUpdateCheckerState();
}

class _AppUpdateCheckerState extends ConsumerState<AppUpdateChecker> {
  AppUpdateModel? _updateInfo;
  bool _dialogVisible = false;
  bool _bannerDismissed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_checkForUpdate()));
  }

  BuildContext? get _dialogContext => rootNavigatorKey.currentContext;

  Future<void> _checkForUpdate() async {
    final update = await ref.read(_appUpdateServiceProvider).checkForUpdate();
    if (!mounted || update == null || !update.updateAvailable) {
      if (kDebugMode && update != null && !update.updateAvailable) {
        debugPrint('App update check: already on latest (${update.currentVersion}).');
      }
      return;
    }

    setState(() => _updateInfo = update);
    await _showUpdateDialog(update);
  }

  Future<void> _showUpdateDialog(AppUpdateModel update) async {
    if (!mounted || _dialogVisible) return;

    final dialogContext = _dialogContext;
    if (dialogContext == null) {
      if (kDebugMode) {
        debugPrint('App update check: navigator not ready, retrying dialog...');
      }
      await Future<void>.delayed(const Duration(milliseconds: 500));
      if (!mounted) return;
      if (_dialogContext == null) {
        if (kDebugMode) {
          debugPrint('App update check: could not show dialog (no navigator).');
        }
        return;
      }
      return _showUpdateDialog(update);
    }

    _dialogVisible = true;

    try {
      await showGeneralDialog<void>(
        context: dialogContext,
        barrierDismissible: !update.forceUpdate,
        barrierLabel: 'Dismiss update prompt'.tr,
        barrierColor: Colors.black.withValues(alpha: 0.55),
        transitionDuration: const Duration(milliseconds: 320),
        pageBuilder: (builderContext, animation, secondaryAnimation) {
          return PopScope(
            canPop: !update.forceUpdate,
            child: AppUpdatePrompt(
              update: update,
              onLater: update.forceUpdate
                  ? null
                  : () => Navigator.of(builderContext).pop(),
            ),
          );
        },
        transitionBuilder: (context, animation, secondaryAnimation, child) {
          final curved = CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutCubic,
            reverseCurve: Curves.easeInCubic,
          );
          return FadeTransition(
            opacity: curved,
            child: ScaleTransition(
              scale: Tween<double>(begin: 0.94, end: 1).animate(curved),
              child: child,
            ),
          );
        },
      );
    } catch (e, st) {
      if (kDebugMode) {
        debugPrint('App update dialog failed: $e\n$st');
      }
    } finally {
      if (mounted) {
        setState(() => _dialogVisible = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final update = _updateInfo;
    final showBanner = update != null &&
        update.updateAvailable &&
        !update.forceUpdate &&
        !_dialogVisible &&
        !_bannerDismissed;

    return Stack(
      children: [
        widget.child,
        if (showBanner)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: AppUpdateBanner(
              update: update,
              onTap: () => _showUpdateDialog(update),
              onDismiss: () => setState(() => _bannerDismissed = true),
            ),
          ),
      ],
    );
  }
}

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/network/api_client.dart';
import '../models/app_update_model.dart';
import '../services/app_update_service.dart';
import '../utils/safe_url.dart';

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

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_checkForUpdate()));
  }

  Future<void> _checkForUpdate() async {
    final update = await ref.read(_appUpdateServiceProvider).checkForUpdate();
    if (!mounted || update == null || !update.updateAvailable) return;

    setState(() => _updateInfo = update);

    if (update.forceUpdate) {
      await _showUpdateDialog(update);
      return;
    }

    await _showUpdateDialog(update);
  }

  Future<void> _showUpdateDialog(AppUpdateModel update) async {
    if (!mounted || _dialogVisible) return;
    _dialogVisible = true;

    await showDialog<void>(
      context: context,
      barrierDismissible: !update.forceUpdate,
      builder: (dialogContext) {
        final latestLabel = update.latestVersion != null
            ? 'Version ${update.latestVersion}${update.latestBuild != null ? ' (${update.latestBuild})' : ''}'
            : null;

        return PopScope(
          canPop: !update.forceUpdate,
          child: AlertDialog(
            icon: const Icon(Icons.system_update_alt_rounded),
            title: const Text('Update This App'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(update.updateMessage),
                if (latestLabel != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    latestLabel,
                    style: Theme.of(dialogContext).textTheme.bodySmall?.copyWith(
                          color: Theme.of(dialogContext).colorScheme.primary,
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                ],
              ],
            ),
            actions: [
              if (!update.forceUpdate)
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: const Text('Later'),
                ),
              FilledButton(
                onPressed: () async {
                  final storeUrl = update.storeUrl;
                  if (storeUrl != null && storeUrl.isNotEmpty) {
                    await launchAllowedUrl(storeUrl);
                  }
                  if (!update.forceUpdate && dialogContext.mounted) {
                    Navigator.of(dialogContext).pop();
                  }
                },
                child: const Text('Update This App'),
              ),
            ],
          ),
        );
      },
    );

    if (mounted) {
      setState(() => _dialogVisible = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final update = _updateInfo;

    return Stack(
      children: [
        widget.child,
        if (update != null &&
            update.updateAvailable &&
            !update.forceUpdate &&
            !_dialogVisible)
          Positioned(
            left: 16,
            right: 16,
            bottom: 16,
            child: SafeArea(
              child: Material(
                elevation: 4,
                borderRadius: BorderRadius.circular(16),
                color: Theme.of(context).colorScheme.primaryContainer,
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () => _showUpdateDialog(update),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    child: Row(
                      children: [
                        Icon(
                          Icons.system_update_alt_rounded,
                          color: Theme.of(context).colorScheme.onPrimaryContainer,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            'Update this app',
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.onPrimaryContainer,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: () => _showUpdateDialog(update),
                          child: const Text('Update'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

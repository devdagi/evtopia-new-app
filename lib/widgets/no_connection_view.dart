import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:gap/gap.dart';

import '../providers/connectivity_provider.dart';
import '../core/i18n/app_strings.dart';

class NoConnectionView extends ConsumerStatefulWidget {
  const NoConnectionView({super.key});

  @override
  ConsumerState<NoConnectionView> createState() => _NoConnectionViewState();
}

class _NoConnectionViewState extends ConsumerState<NoConnectionView>
    with SingleTickerProviderStateMixin {
  late AnimationController _pulseController;
  bool _wasOffline = true;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isConnected = ref.watch(connectivityProvider);
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final primaryColor = theme.primaryColor;

    // Auto-dismiss when connection is restored
    if (isConnected && _wasOffline) {
      _wasOffline = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Navigator.of(context).maybePop();
      });
    }
    if (!isConnected) _wasOffline = true;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              // Animated icon
              AnimatedBuilder(
                animation: _pulseController,
                builder: (_, __) => Transform.scale(
                  scale: 0.92 + 0.08 * _pulseController.value,
                  child: Container(
                    width: 160,
                    height: 160,
                    decoration: BoxDecoration(
                      color: primaryColor.withValues(alpha: 0.08 + 0.04 * _pulseController.value),
                      shape: BoxShape.circle,
                    ),
                    child: Center(
                      child: Container(
                        width: 110,
                        height: 110,
                        decoration: BoxDecoration(
                          color: primaryColor.withValues(alpha: 0.12),
                          shape: BoxShape.circle,
                        ),
                        child: FaIcon(FontAwesomeIcons.wifi, size: 48, color: primaryColor),
                      ),
                    ),
                  ),
                ),
              ),

              const Gap(40),

              Text(
                'No Internet Connection'.tr,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: cs.onSurface,
                  letterSpacing: -0.5,
                ),
              ),

              const Gap(12),

              Text(
                'Please check your connection.\nThe app will automatically reload when you\'re back online.'.tr,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: cs.onSurfaceVariant,
                  height: 1.6,
                ),
              ),

              const Gap(32),

              // Live status indicator
              AnimatedContainer(
                duration: const Duration(milliseconds: 400),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                decoration: BoxDecoration(
                  color: isConnected
                      ? Colors.green.withValues(alpha: 0.1)
                      : Colors.red.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 400),
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: isConnected ? Colors.green : Colors.red,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const Gap(8),
                    Text(
                      isConnected ? 'Connected — reloading...'.tr : 'Waiting for connection...'.tr,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: isConnected ? Colors.green : Colors.red,
                      ),
                    ),
                  ],
                ),
              ),

              const Gap(40),

              Text(
                'EVTOPIA',
                style: TextStyle(
                  color: primaryColor.withValues(alpha: 0.25),
                  fontSize: 11,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 4,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

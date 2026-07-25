import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/auth_provider.dart';

/// Wraps a screen that requires a logged-in user with a valid id.
/// Guests are redirected to `/login` (intended route preserved in arguments).
class AuthRequired extends ConsumerStatefulWidget {
  const AuthRequired({
    super.key,
    required this.child,
    this.intendedRoute,
  });

  final Widget child;
  final String? intendedRoute;

  @override
  ConsumerState<AuthRequired> createState() => _AuthRequiredState();
}

class _AuthRequiredState extends ConsumerState<AuthRequired> {
  bool _redirectScheduled = false;

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authProvider);

    if (auth.isInitializing) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    if (auth.isAuthenticated) {
      return widget.child;
    }

    if (!_redirectScheduled) {
      _redirectScheduled = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        Navigator.of(context).pushReplacementNamed(
          '/login',
          arguments: widget.intendedRoute,
        );
      });
    }

    return const Scaffold(
      body: Center(child: CircularProgressIndicator()),
    );
  }
}

/// Returns true if the user may access an authenticated feature.
/// Otherwise navigates to login (optionally preserving [intendedRoute]).
bool requireAuth(
  BuildContext context,
  WidgetRef ref, {
  String? intendedRoute,
  bool pushReplacement = false,
}) {
  final auth = ref.read(authProvider);
  if (auth.isAuthenticated) return true;

  final nav = Navigator.of(context);
  if (pushReplacement) {
    nav.pushReplacementNamed('/login', arguments: intendedRoute);
  } else {
    nav.pushNamed('/login', arguments: intendedRoute);
  }
  return false;
}

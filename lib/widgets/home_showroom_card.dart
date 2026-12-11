import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../core/navigation/notification_router.dart';
import '../models/showroom_visit_model.dart';
import '../providers/my_car_provider.dart';

part 'home_showroom_cover.dart';

/// Live progress of the customer's car at the EVTOPIA showroom (checked in → ready →
/// paid → collected). While a visit is in progress, a panel slides down from the top of
/// Home and covers its header; X (or a swipe up) slides it away until the next step or
/// the app is opened again. Nothing is shown when no car is at the showroom.
class HomeShowroomCard extends ConsumerStatefulWidget {
  const HomeShowroomCard({super.key});

  @override
  ConsumerState<HomeShowroomCard> createState() => _HomeShowroomCardState();
}

class _HomeShowroomCardState extends ConsumerState<HomeShowroomCard> with WidgetsBindingObserver {
  Timer? _timer;
  int _every = 0;
  bool _visible = true;

  /// The visit step the customer closed the panel on (id|status). The panel comes back
  /// when the car moves to another step, or when the app is opened again.
  String? _closedFor;

  /// The X was tapped: the panel is sliding up.
  bool _closing = false;

  /// The app went to the background since the panel was closed.
  bool _wentAway = false;

  static String _stepKey(ShowroomVisit v) => '${v.id}|${v.status}';

  void _close() {
    HapticFeedback.lightImpact();
    setState(() => _closing = true);
  }

  void _closed(ShowroomVisit v) {
    if (!mounted) return;
    setState(() {
      _closing = false;
      _closedFor = _stepKey(v);
    });
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // A push about the visit (ready, paid…) shows here at once.
    NotificationRouter.showroomUpdates.addListener(_reload);
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    NotificationRouter.showroomUpdates.removeListener(_reload);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _visible = state == AppLifecycleState.resumed;
    if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) {
      _wentAway = true;
    }
    if (_visible) {
      if (_wentAway && _closedFor != null) {
        setState(() => _closedFor = null); // opened the app again: show the panel again
      }
      _wentAway = false;
      _reload();
    } else {
      _sync(null);
    }
  }

  void _reload() {
    if (mounted) ref.invalidate(showroomProvider);
  }

  /// Check again every few seconds only while a car is at the showroom and the app is open.
  void _sync(ShowroomData? data) {
    final live = _visible && data?.active != null;
    final every = data?.refreshSeconds ?? 15;
    if (!live) {
      _timer?.cancel();
      _timer = null;
      return;
    }
    if (_timer != null && every == _every) return;
    _timer?.cancel();
    _every = every;
    _timer = Timer.periodic(Duration(seconds: every), (_) => _reload());
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AsyncValue<ShowroomData>>(showroomProvider, (prev, next) {
      final data = next.valueOrNull;
      if (data != null) _sync(data);
      final before = prev?.valueOrNull?.active;
      final now = data?.active;
      if (before != null && now != null && before.id == now.id && before.status != now.status) {
        HapticFeedback.mediumImpact(); // the car moved to the next step
      }
    });

    final visit = ref.watch(showroomProvider).valueOrNull?.active;
    if (visit == null || _closedFor == _stepKey(visit)) return const SizedBox.shrink();
    // Light status bar icons over the colored panel.
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: _SlideDown(
        // A new step (ready, paid…) slides the panel down again.
        key: ValueKey(_stepKey(visit)),
        closing: _closing,
        onClosed: () => _closed(visit),
        // Grows from the top edge with its bottom showing first, so it reads as sliding
        // down from above the screen while the page below moves down with it.
        from: 0,
        fade: false,
        duration: const Duration(milliseconds: 850),
        child: SizedBox(width: double.infinity, child: _CoverPanel(visit: visit, onClose: _close)),
      ),
    );
  }
}

/// Slides the card down from under the greeting when the car arrives at the showroom.
class _SlideDown extends StatefulWidget {
  const _SlideDown({
    super.key,
    required this.child,
    this.from = -0.35,
    this.fade = true,
    this.duration = const Duration(milliseconds: 650),
    this.closing = false,
    this.onClosed,
  });

  /// Slide back up (reverse), then call [onClosed].
  final bool closing;
  final VoidCallback? onClosed;

  final Widget child;
  final Duration duration;

  /// Fade in while sliding (off for the covering panel: it slides down solid).
  final bool fade;

  /// Where it starts, as a share of its own height above its place (-1 = fully above).
  final double from;

  @override
  State<_SlideDown> createState() => _SlideDownState();
}

class _SlideDownState extends State<_SlideDown> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: widget.duration)..forward();
  late final Animation<double> _curve = CurvedAnimation(parent: _c, curve: Curves.easeOutQuart, reverseCurve: Curves.easeInCubic);

  @override
  void didUpdateWidget(covariant _SlideDown old) {
    super.didUpdateWidget(old);
    if (widget.closing && !old.closing) {
      _c.reverseDuration = const Duration(milliseconds: 450);
      _c.reverse().whenComplete(() {
        if (mounted && _c.isDismissed) widget.onClosed?.call();
      });
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ClipRect(
      child: SizeTransition(
        sizeFactor: _curve,
        alignment: Alignment.bottomCenter, // the card's bottom shows first, as if sliding down
        child: SlideTransition(
          position: Tween<Offset>(begin: Offset(0, widget.from), end: Offset.zero).animate(_curve),
          child: widget.fade ? FadeTransition(opacity: _curve, child: widget.child) : widget.child,
        ),
      ),
    );
  }
}

/// One row of the services panel dropping into place, a little after the row above it.
class _Drop extends StatelessWidget {
  const _Drop({required this.index, required this.child});

  final int index;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 320 + 55 * index.clamp(0, 8)),
      curve: Curves.easeOutCubic,
      child: child,
      builder: (_, v, c) => Opacity(
        opacity: v,
        child: Transform.translate(offset: Offset(0, -12 * (1 - v)), child: c),
      ),
    );
  }
}

/// One part of the covering panel dropping into place after the panel slides down,
/// each a little after the one above, with a small bounce. Plain child when [on] is false.
class _Enter extends StatelessWidget {
  const _Enter({required this.on, required this.order, required this.child});

  final bool on;
  final int order;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!on) return child;
    final start = (0.22 + 0.1 * order).clamp(0.0, 0.8);
    final end = (start + 0.42).clamp(0.0, 1.0);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 1250),
      curve: Interval(start, end, curve: Curves.easeOutBack),
      child: child,
      builder: (_, v, c) => Opacity(
        opacity: v.clamp(0.0, 1.0),
        child: Transform.translate(offset: Offset(0, -26 * (1 - v)), child: c),
      ),
    );
  }
}

/// The X on the covering panel (white, glass).
class _CloseButton extends StatelessWidget {
  const _CloseButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Close',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.18), shape: BoxShape.circle),
          child: const Icon(Icons.close_rounded, color: Colors.white, size: 20),
        ),
      ),
    );
  }
}

/// Small pulsing dot: the car is being worked on right now.
class _LiveDot extends StatefulWidget {
  const _LiveDot({required this.color});

  final Color color;

  @override
  State<_LiveDot> createState() => _LiveDotState();
}

class _LiveDotState extends State<_LiveDot> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: Tween<double>(begin: 0.35, end: 1).animate(_c),
      child: Container(width: 8, height: 8, decoration: BoxDecoration(color: widget.color, shape: BoxShape.circle)),
    );
  }
}

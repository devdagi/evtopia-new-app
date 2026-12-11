import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../core/navigation/notification_router.dart';
import '../models/showroom_visit_model.dart';
import '../providers/my_car_provider.dart';
import '../utils/image_url.dart';

/// Live progress of the customer's car at the EVTOPIA showroom, shown under
/// "Welcome back" on Home while a visit is in progress (checked in → ready →
/// paid → collected). Hidden when no car is at the showroom. Tapping opens My EV,
/// which has the full visit (services, bill, diagnose reports).
class HomeShowroomCard extends ConsumerStatefulWidget {
  const HomeShowroomCard({super.key, this.cover = false});

  /// Full-width panel that slides down from the top of the screen and covers the
  /// whole Home header (logo, bell, greeting) while the car is at the showroom.
  final bool cover;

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
    if (widget.cover) {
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
          child: SizedBox(width: double.infinity, child: _ProgressCard(visit: visit, cover: true, onClose: _close)),
        ),
      );
    }
    return AnimatedSize(
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: visit == null
          ? const SizedBox(width: double.infinity)
          : _SlideDown(
              key: ValueKey(visit.id),
              child: Padding(
                padding: const EdgeInsets.only(top: 14),
                child: _ProgressCard(visit: visit),
              ),
            ),
    );
  }
}

/// The look of each stage: in service (green), ready to pay (amber), paid (blue).
class _Stage {
  const _Stage(this.colors, this.icon, this.cta);

  final List<Color> colors;
  final IconData icon;
  final String cta;

  static _Stage of(ShowroomVisit v) {
    if (v.waitingForPayment) {
      return const _Stage([Color(0xFFB45309), Color(0xFFE2A21B)], Icons.payments_rounded, 'See bill');
    }
    if (v.paid) {
      return const _Stage([Color(0xFF0B4F7A), Color(0xFF1E88C8)], Icons.key_rounded, 'View receipt');
    }
    return const _Stage([Color(0xFF075E33), Color(0xFF16A05A)], Icons.electric_car_rounded, 'Track progress');
  }
}

class _ProgressCard extends StatefulWidget {
  const _ProgressCard({required this.visit, this.cover = false, this.onClose});

  final ShowroomVisit visit;

  /// The X on the covering panel.
  final VoidCallback? onClose;

  /// Edge to edge from the top of the screen (under the status bar), rounded only at the bottom.
  final bool cover;

  @override
  State<_ProgressCard> createState() => _ProgressCardState();
}

class _ProgressCardState extends State<_ProgressCard> {
  /// The services section is slid down (open).
  bool _open = false;

  ShowroomVisit get visit => widget.visit;

  void _toggle() {
    HapticFeedback.selectionClick();
    setState(() => _open = !_open);
  }

  void _openMyEv() {
    HapticFeedback.selectionClick();
    Navigator.of(context).pushNamed('/my-car');
  }

  /// "Just now", "25 min", "1 h 20 min", "2 days".
  static String _since(DateTime? t) {
    if (t == null) return '';
    final d = DateTime.now().difference(t.toLocal());
    if (d.inMinutes < 1) return 'Just now';
    if (d.inMinutes < 60) return '${d.inMinutes} min';
    if (d.inHours < 24) {
      final m = d.inMinutes % 60;
      return m == 0 ? '${d.inHours} h' : '${d.inHours} h $m min';
    }
    return d.inDays == 1 ? '1 day' : '${d.inDays} days';
  }

  @override
  Widget build(BuildContext context) {
    final stage = _Stage.of(visit);
    final carName = visit.vehicle?.name.isNotEmpty == true ? visit.vehicle!.name : visit.car;
    final plate = visit.vehicle?.plate?.isNotEmpty == true ? visit.vehicle!.plate! : visit.plate;
    final logo = imageUrl(visit.vehicle?.logoUrl);
    final since = _since(visit.checkedInAt);

    final chips = <Widget>[
      if (visit.inService && since.isNotEmpty) _Chip(Icons.schedule_rounded, since == 'Just now' ? 'Checked in just now' : '$since in service'),
      if (visit.items.isNotEmpty) _Chip(Icons.build_rounded, visit.items.length == 1 ? '1 service' : '${visit.items.length} services'),
      if (!visit.inService && visit.totalLabel.isNotEmpty) _Chip(Icons.receipt_long_rounded, visit.totalLabel),
      if (visit.reports.isNotEmpty)
        const _Chip(Icons.description_rounded, 'Report ready')
      else if (visit.reportsPending > 0)
        const _Chip(Icons.hourglass_top_rounded, 'Report coming'),
    ];

    return Semantics(
      button: true,
      label: '${visit.headline}. $carName $plate. ${_open ? 'Hide' : 'Show'} services',
      child: GestureDetector(
        onTap: _toggle,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 400),
          curve: Curves.easeOutCubic,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            borderRadius: widget.cover ? const BorderRadius.vertical(bottom: Radius.circular(30)) : BorderRadius.circular(24),
            gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: stage.colors),
            boxShadow: [
              BoxShadow(color: stage.colors.last.withValues(alpha: 0.28), blurRadius: 16, offset: const Offset(0, 6)),
            ],
          ),
          child: Stack(
            children: [
              // Soft decoration in the corner.
              Positioned(
                right: -28,
                top: -28,
                child: Container(
                  width: 120,
                  height: 120,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withValues(alpha: 0.08)),
                ),
              ),
              Positioned(
                right: -6,
                bottom: 54,
                child: Icon(stage.icon, size: 96, color: Colors.white.withValues(alpha: 0.07)),
              ),
              Padding(
                padding: widget.cover
                    ? EdgeInsets.fromLTRB(20, MediaQuery.paddingOf(context).top + 12, 20, 14)
                    : const EdgeInsets.fromLTRB(16, 14, 16, 12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // ── Where: EVTOPIA showroom + visit code ──
                    _Enter(
                      on: widget.cover,
                      order: 0,
                      child: Row(
                      children: [
                        if (visit.inService) ...[
                          const _LiveDot(color: Colors.white),
                          const SizedBox(width: 7),
                        ],
                        Text(
                          visit.inService ? 'LIVE · EVTOPIA SHOWROOM' : 'EVTOPIA SHOWROOM',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1.1,
                            color: Colors.white.withValues(alpha: 0.85),
                          ),
                        ),
                        const Spacer(),
                        if (visit.code != null)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(99),
                            ),
                            child: Text(
                              visit.code!,
                              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Colors.white, letterSpacing: 0.3),
                            ),
                          ),
                        // Close: slides the panel up until the next step or the app is opened again.
                        if (widget.cover && widget.onClose != null) ...[
                          const SizedBox(width: 8),
                          _CloseButton(onTap: widget.onClose!),
                        ],
                      ],
                    ),
                    ),
                    const SizedBox(height: 12),

                    // ── Car and status ──
                    _Enter(
                      on: widget.cover,
                      order: 1,
                      child: Row(
                      children: [
                        Container(
                          width: 50,
                          height: 50,
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.12), blurRadius: 8, offset: const Offset(0, 3))],
                          ),
                          child: logo.isEmpty
                              ? Icon(stage.icon, color: stage.colors.first, size: 26)
                              : Image.network(
                                  logo,
                                  fit: BoxFit.contain,
                                  errorBuilder: (_, __, ___) => Icon(stage.icon, color: stage.colors.first, size: 26),
                                ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              AnimatedSwitcher(
                                duration: const Duration(milliseconds: 300),
                                child: Text(
                                  visit.headline,
                                  key: ValueKey(visit.headline),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 18,
                                    height: 1.2,
                                    fontWeight: FontWeight.w800,
                                    color: Colors.white,
                                    letterSpacing: -0.2,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                [carName, plate].where((s) => s.trim().isNotEmpty).join('  ·  '),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: Colors.white.withValues(alpha: 0.82)),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    ),
                    const SizedBox(height: 16),

                    // ── Progress ──
                    if (visit.steps.isNotEmpty)
                      _Enter(on: widget.cover, order: 2, child: _Steps(steps: visit.steps, current: visit.currentStep)),

                    if (chips.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      _Enter(on: widget.cover, order: 3, child: Wrap(spacing: 6, runSpacing: 6, children: chips)),
                    ],
                    const SizedBox(height: 14),

                    // ── Message + action ──
                    _Enter(
                      on: widget.cover,
                      order: 4,
                      child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          child: Text(
                            visit.message,
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 12, height: 1.35, color: Colors.white.withValues(alpha: 0.85)),
                          ),
                        ),
                        const SizedBox(width: 10),
                        GestureDetector(
                          onTap: _openMyEv,
                          child: Container(
                            padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
                            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(99)),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  stage.cta,
                                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: stage.colors.first),
                                ),
                                const SizedBox(width: 2),
                                Icon(Icons.arrow_forward_rounded, size: 16, color: stage.colors.first),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),

                    ),

                    // ── Services: slides down when opened ──
                    AnimatedSize(
                      duration: const Duration(milliseconds: 380),
                      curve: Curves.easeOutCubic,
                      alignment: Alignment.topCenter,
                      child: _open
                          ? Padding(
                              padding: const EdgeInsets.only(top: 12),
                              child: _ServicesPanel(visit: visit, tone: stage.colors.first),
                            )
                          : const SizedBox(width: double.infinity),
                    ),

                    // ── Handle: show / hide services ──
                    const SizedBox(height: 8),
                    Center(
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            _open
                                ? 'Hide services'
                                : visit.items.isEmpty
                                    ? 'Service details'
                                    : 'View services (${visit.items.length})',
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Colors.white.withValues(alpha: 0.9)),
                          ),
                          const SizedBox(width: 2),
                          AnimatedRotation(
                            turns: _open ? 0.5 : 0,
                            duration: const Duration(milliseconds: 300),
                            curve: Curves.easeOutCubic,
                            child: Icon(Icons.keyboard_arrow_down_rounded, size: 20, color: Colors.white.withValues(alpha: 0.9)),
                          ),
                        ],
                      ),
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

/// The car's services, bill and arrival details, each row sliding down in turn.
class _ServicesPanel extends StatelessWidget {
  const _ServicesPanel({required this.visit, required this.tone});

  final ShowroomVisit visit;
  final Color tone;

  @override
  Widget build(BuildContext context) {
    const ink = Color(0xFF0F172A);
    const muted = Color(0xFF64748B);
    const line = Color(0xFFE2E8F0);
    final rows = <Widget>[];

    final facts = <(IconData, String)>[
      if (visit.checkedInAt != null) (Icons.login_rounded, 'In ${DateFormat('h:mm a').format(visit.checkedInAt!.toLocal())}'),
      if (visit.km != null) (Icons.speed_rounded, '${NumberFormat.decimalPattern().format(visit.km)} km'),
      if (visit.batteryPercent != null) (Icons.battery_charging_full_rounded, '${visit.batteryPercent}%'),
    ];
    if (facts.isNotEmpty) {
      rows.add(Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Row(
          children: [
            for (final f in facts)
              Expanded(
                child: Container(
                  margin: EdgeInsets.only(right: f == facts.last ? 0 : 6),
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  decoration: BoxDecoration(color: tone.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(12)),
                  child: Column(
                    children: [
                      Icon(f.$1, size: 16, color: tone),
                      const SizedBox(height: 3),
                      Text(f.$2, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: ink)),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ));
    }

    rows.add(const Padding(
      padding: EdgeInsets.only(bottom: 6),
      child: Text('SERVICES', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, letterSpacing: 1, color: muted)),
    ));
    if (visit.items.isEmpty) {
      rows.add(const Padding(
        padding: EdgeInsets.symmetric(vertical: 6),
        child: Text('The team will add the services here as they work on your car.', style: TextStyle(fontSize: 12.5, color: muted, height: 1.35)),
      ));
    } else {
      for (final item in visit.items) {
        rows.add(Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            children: [
              Container(
                width: 26,
                height: 26,
                decoration: BoxDecoration(color: tone.withValues(alpha: 0.1), shape: BoxShape.circle),
                child: Icon(Icons.build_rounded, size: 13, color: tone),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(item.name, maxLines: 2, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: ink)),
              ),
              const SizedBox(width: 8),
              Text(item.priceLabel, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: ink)),
            ],
          ),
        ));
      }
      rows.add(const Padding(padding: EdgeInsets.symmetric(vertical: 6), child: Divider(height: 1, color: line)));
      if (visit.discountLabel != null) {
        rows.add(_money('Subtotal', visit.subtotalLabel, muted));
        rows.add(_money('Discount', '− ${visit.discountLabel}', muted));
      }
      rows.add(Padding(
        padding: const EdgeInsets.only(top: 2),
        child: Row(
          children: [
            Text(visit.inService ? 'Total so far' : 'Total', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: ink)),
            const Spacer(),
            Text(visit.totalLabel, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: tone)),
          ],
        ),
      ));
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < rows.length; i++) _Drop(index: i, child: rows[i]),
        ],
      ),
    );
  }

  static Widget _money(String label, String value, Color color) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          children: [
            Text(label, style: TextStyle(fontSize: 12.5, color: color)),
            const Spacer(),
            Text(value, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: color)),
          ],
        ),
      );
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

/// Small glass chip: time in service, services, total, report.
class _Chip extends StatelessWidget {
  const _Chip(this.icon, this.label);

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: Colors.white),
          const SizedBox(width: 5),
          Text(label, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: Colors.white)),
        ],
      ),
    );
  }
}

/// Checked in ▬ Ready ▬ Paid ▬ Collected: a segmented bar with the current step glowing.
class _Steps extends StatelessWidget {
  const _Steps({required this.steps, required this.current});

  final List<ShowroomStep> steps;
  final int current;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < steps.length; i++) ...[
          if (i > 0) const SizedBox(width: 5),
          Expanded(child: _Segment(step: steps[i], isCurrent: !steps[i].done && i == current)),
        ],
      ],
    );
  }
}

class _Segment extends StatelessWidget {
  const _Segment({required this.step, required this.isCurrent});

  final ShowroomStep step;
  final bool isCurrent;

  @override
  Widget build(BuildContext context) {
    final bar = ClipRRect(
      borderRadius: BorderRadius.circular(99),
      child: SizedBox(
        height: 6,
        width: double.infinity,
        child: step.done
            ? const ColoredBox(color: Colors.white)
            : isCurrent
                ? const _Working()
                : ColoredBox(color: Colors.white.withValues(alpha: 0.22)),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        bar,
        const SizedBox(height: 6),
        Row(
          children: [
            if (step.done) ...[
              const Icon(Icons.check_circle_rounded, size: 12, color: Colors.white),
              const SizedBox(width: 3),
            ],
            Flexible(
              child: Text(
                step.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: step.done || isCurrent ? FontWeight.w800 : FontWeight.w600,
                  color: Colors.white.withValues(alpha: step.done || isCurrent ? 1 : 0.6),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// The current step's bar: a light that keeps sliding across, so it looks in progress.
class _Working extends StatefulWidget {
  const _Working();

  @override
  State<_Working> createState() => _WorkingState();
}

class _WorkingState extends State<_Working> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (_, __) {
        final x = -1.0 + 3.0 * _c.value;
        return DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment(x - 1, 0),
              end: Alignment(x + 1, 0),
              colors: [
                Colors.white.withValues(alpha: 0.35),
                Colors.white,
                Colors.white.withValues(alpha: 0.35),
              ],
            ),
          ),
        );
      },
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
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))..repeat(reverse: true);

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

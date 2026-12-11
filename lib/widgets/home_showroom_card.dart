import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/navigation/notification_router.dart';
import '../models/showroom_visit_model.dart';
import '../providers/my_car_provider.dart';
import '../utils/image_url.dart';

/// Live progress of the customer's car at the EVTOPIA showroom, shown under
/// "Welcome back" on Home while a visit is in progress (checked in → ready →
/// paid → collected). Hidden when no car is at the showroom. Tapping opens My EV,
/// which has the full visit (services, bill, diagnose reports).
class HomeShowroomCard extends ConsumerStatefulWidget {
  const HomeShowroomCard({super.key});

  @override
  ConsumerState<HomeShowroomCard> createState() => _HomeShowroomCardState();
}

class _HomeShowroomCardState extends ConsumerState<HomeShowroomCard> with WidgetsBindingObserver {
  Timer? _timer;
  int _every = 0;
  bool _visible = true;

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
    if (_visible) {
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
    return AnimatedSize(
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: visit == null
          ? const SizedBox(width: double.infinity)
          : Padding(
              padding: const EdgeInsets.only(top: 14),
              child: _ProgressCard(visit: visit),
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

class _ProgressCard extends StatelessWidget {
  const _ProgressCard({required this.visit});

  final ShowroomVisit visit;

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
      label: '${visit.headline}. $carName $plate. ${stage.cta}',
      child: GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          Navigator.of(context).pushNamed('/my-car');
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 400),
          curve: Curves.easeOutCubic,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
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
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // ── Where: EVTOPIA showroom + visit code ──
                    Row(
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
                      ],
                    ),
                    const SizedBox(height: 12),

                    // ── Car and status ──
                    Row(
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
                    const SizedBox(height: 16),

                    // ── Progress ──
                    if (visit.steps.isNotEmpty) _Steps(steps: visit.steps, current: visit.currentStep),

                    if (chips.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      Wrap(spacing: 6, runSpacing: 6, children: chips),
                    ],
                    const SizedBox(height: 14),

                    // ── Message + action ──
                    Row(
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
                        Container(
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

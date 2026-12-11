import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/navigation/notification_router.dart';
import '../models/showroom_visit_model.dart';
import '../providers/my_car_provider.dart';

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

class _ProgressCard extends StatelessWidget {
  const _ProgressCard({required this.visit});

  final ShowroomVisit visit;

  static const _green = Color(0xFF16A05A);
  static const _amber = Color(0xFFE2A21B);

  IconData get _icon {
    if (visit.waitingForPayment) return Icons.payments_rounded;
    if (visit.paid) return Icons.key_rounded;
    return Icons.build_circle_rounded;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final tone = visit.waitingForPayment ? _amber : _green;
    final text = isDark ? Colors.white : const Color(0xFF0F172A);
    final muted = isDark ? Colors.white70 : const Color(0xFF64748B);
    final carName = visit.vehicle?.name.isNotEmpty == true ? visit.vehicle!.name : visit.car;
    final plate = visit.vehicle?.plate?.isNotEmpty == true ? visit.vehicle!.plate! : visit.plate;
    final steps = visit.steps;
    final current = visit.currentStep;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () {
          HapticFeedback.selectionClick();
          Navigator.of(context).pushNamed('/my-car');
        },
        child: Ink(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                tone.withValues(alpha: isDark ? 0.22 : 0.12),
                tone.withValues(alpha: isDark ? 0.10 : 0.04),
              ],
            ),
            border: Border.all(color: tone.withValues(alpha: 0.35)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(color: tone, borderRadius: BorderRadius.circular(12)),
                    child: Icon(_icon, color: Colors.white, size: 22),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            if (visit.inService) ...[
                              _LiveDot(color: tone),
                              const SizedBox(width: 6),
                            ],
                            Flexible(
                              child: Text(
                                visit.headline,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: text),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          [carName, plate].where((s) => s.trim().isNotEmpty).join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: muted),
                        ),
                      ],
                    ),
                  ),
                  Icon(Icons.chevron_right_rounded, color: muted),
                ],
              ),
              if (steps.isNotEmpty) ...[
                const SizedBox(height: 14),
                _Steps(steps: steps, current: current, tone: tone, muted: muted, text: text, isDark: isDark),
              ],
              const SizedBox(height: 10),
              Text(
                visit.message,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12.5, height: 1.35, color: muted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Checked in ── Ready ── Paid ── Collected, with the done steps filled in.
class _Steps extends StatelessWidget {
  const _Steps({
    required this.steps,
    required this.current,
    required this.tone,
    required this.muted,
    required this.text,
    required this.isDark,
  });

  final List<ShowroomStep> steps;
  final int current;
  final Color tone;
  final Color muted;
  final Color text;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final track = isDark ? Colors.white24 : const Color(0xFFE2E8F0);
    final children = <Widget>[];
    for (var i = 0; i < steps.length; i++) {
      final s = steps[i];
      final isCurrent = !s.done && i == current;
      children.add(
        Expanded(
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: Container(height: 3, color: i == 0 ? Colors.transparent : (s.done || isCurrent ? tone : track)),
                  ),
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 300),
                    width: 18,
                    height: 18,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: s.done ? tone : (isDark ? const Color(0xFF1E293B) : Colors.white),
                      border: Border.all(color: s.done || isCurrent ? tone : track, width: 2),
                    ),
                    child: s.done
                        ? const Icon(Icons.check_rounded, size: 12, color: Colors.white)
                        : isCurrent
                            ? Center(
                                child: Container(
                                  width: 6,
                                  height: 6,
                                  decoration: BoxDecoration(color: tone, shape: BoxShape.circle),
                                ),
                              )
                            : null,
                  ),
                  Expanded(
                    child: Container(
                      height: 3,
                      color: i == steps.length - 1
                          ? Colors.transparent
                          : (steps[i + 1].done || (i + 1 == current) ? tone : track),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                s.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: s.done || isCurrent ? FontWeight.w700 : FontWeight.w500,
                  color: s.done || isCurrent ? text : muted,
                ),
              ),
            ],
          ),
        ),
      );
    }
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: children);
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

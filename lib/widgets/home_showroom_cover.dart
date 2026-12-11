part of 'home_showroom_card.dart';

// ─────────────────── The panel that covers the top of Home ───────────────────
//
// Dark, premium panel with one accent color per step (lime in service, amber
// ready to pay, sky blue paid): a progress ring with the key number, an icon
// timeline, glass stat tiles, a strong action button and a details section
// that slides down inside it. Swipe up on the handle (or tap X) to close.

/// Accent and wording for each step.
class _Look {
  const _Look(this.accent, this.glow, this.cta, this.icon);

  final Color accent;
  final Color glow;
  final String cta;
  final IconData icon;

  static _Look of(ShowroomVisit v) {
    if (v.waitingForPayment) {
      return const _Look(Color(0xFFFFC94D), Color(0xFFFF9F1C), 'See bill', Icons.payments_rounded);
    }
    if (v.paid) {
      return const _Look(Color(0xFF7DD3FC), Color(0xFF2E9BFF), 'View receipt', Icons.key_rounded);
    }
    return const _Look(Color(0xFFB8F36B), Color(0xFF22C55E), 'Track progress', Icons.electric_car_rounded);
  }
}

const _kInk = Color(0xFF0A0F0D);

class _CoverPanel extends StatefulWidget {
  const _CoverPanel({required this.visit, required this.onClose});

  final ShowroomVisit visit;
  final VoidCallback onClose;

  @override
  State<_CoverPanel> createState() => _CoverPanelState();
}

class _CoverPanelState extends State<_CoverPanel> {
  bool _open = false;

  ShowroomVisit get v => widget.visit;

  void _toggle() {
    HapticFeedback.selectionClick();
    setState(() => _open = !_open);
  }

  void _openMyEv() {
    HapticFeedback.selectionClick();
    Navigator.of(context).pushNamed('/my-car');
  }

  /// "47m", "1h 23m", "2d".
  static String _short(DateTime? t) {
    if (t == null) return '—';
    final d = DateTime.now().difference(t.toLocal());
    if (d.inMinutes < 1) return 'now';
    if (d.inMinutes < 60) return '${d.inMinutes}m';
    if (d.inHours < 24) return d.inMinutes % 60 == 0 ? '${d.inHours}h' : '${d.inHours}h ${d.inMinutes % 60}m';
    return '${d.inDays}d';
  }

  @override
  Widget build(BuildContext context) {
    final look = _Look.of(v);
    final top = MediaQuery.paddingOf(context).top;
    final carName = v.vehicle?.name.isNotEmpty == true ? v.vehicle!.name : v.car;
    final plate = v.vehicle?.plate?.isNotEmpty == true ? v.vehicle!.plate! : v.plate;
    final done = v.steps.where((s) => s.done).length;
    final progress = v.steps.isEmpty ? 0.0 : ((done + (done < v.steps.length ? 0.5 : 0)) / v.steps.length).clamp(0.0, 1.0);

    // Big number in the ring.
    final Widget ringCenter;
    if (v.waitingForPayment) {
      ringCenter = _RingText(value: v.totalLabel.replaceAll(RegExp(r'\s*ETB'), ''), label: 'ETB to pay');
    } else if (v.paid) {
      ringCenter = Column(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.check_rounded, color: look.accent, size: 30),
        const Text('Paid', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Colors.white60)),
      ]);
    } else {
      ringCenter = _RingText(value: _short(v.checkedInAt), label: 'in service');
    }

    final tiles = <Widget>[
      _Tile(
          icon: Icons.build_rounded,
          value: v.items.isEmpty ? '—' : '${v.items.length}',
          label: v.items.length == 1 ? 'Service' : 'Services',
          accent: look.accent),
      if (v.inService)
        _Tile(
          icon: Icons.login_rounded,
          value: v.checkedInAt == null ? '—' : DateFormat('h:mm').format(v.checkedInAt!.toLocal()),
          unit: v.checkedInAt == null ? null : DateFormat('a').format(v.checkedInAt!.toLocal()),
          label: 'Checked in',
          accent: look.accent,
        )
      else
        _Tile(
            icon: Icons.receipt_long_rounded,
            value: v.totalLabel.replaceAll(RegExp(r'\s*ETB'), ''),
            unit: 'ETB',
            label: 'Total',
            accent: look.accent),
      if (v.batteryPercent != null)
        _Tile(icon: Icons.battery_charging_full_rounded, value: '${v.batteryPercent}', unit: '%', label: 'Battery in', accent: look.accent)
      else if (v.reports.isNotEmpty || v.reportsPending > 0)
        _Tile(icon: Icons.description_rounded, value: v.reports.isNotEmpty ? 'Ready' : 'Soon', label: 'Report', accent: look.accent),
    ];

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(32)),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF07110C), Color(0xFF0F2119), Color(0xFF0A0F0D)],
        ),
      ),
      child: Stack(
        children: [
          // Soft accent glows.
          Positioned(top: -90, right: -70, child: _Glow(color: look.glow, size: 260, alpha: 0.42)),
          Positioned(bottom: -120, left: -90, child: _Glow(color: look.glow, size: 240, alpha: 0.14)),
          Padding(
            padding: EdgeInsets.fromLTRB(20, top + 10, 20, 6),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // ── Top line: code · close ──
                _Enter(
                  on: true,
                  order: 0,
                  child: Row(
                    children: [
                      const Spacer(),
                      if (v.code != null)
                        _Glass(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            radius: 99,
                            child: Text(v.code!,
                                style:
                                    const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Colors.white70, letterSpacing: 0.4))),
                      const SizedBox(width: 8),
                      _CloseButton(onTap: widget.onClose),
                    ],
                  ),
                ),
                const SizedBox(height: 18),

                // ── Hero: car, status, plate · progress ring ──
                _Enter(
                  on: true,
                  order: 1,
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              carName.toUpperCase(),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.6, color: Colors.white54),
                            ),
                            const SizedBox(height: 6),
                            AnimatedSwitcher(
                              duration: const Duration(milliseconds: 300),
                              child: Text(
                                v.headline,
                                key: ValueKey(v.headline),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    fontSize: 24, height: 1.12, fontWeight: FontWeight.w800, color: Colors.white, letterSpacing: -0.6),
                              ),
                            ),
                            if (plate.trim().isNotEmpty) ...[
                              const SizedBox(height: 12),
                              FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: _Plate(plate: plate)),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(width: 14),
                      _Ring(value: progress, accent: look.accent, child: ringCenter),
                    ],
                  ),
                ),
                const SizedBox(height: 22),

                // ── Timeline ──
                if (v.steps.isNotEmpty)
                  _Enter(on: true, order: 2, child: _Timeline(steps: v.steps, current: v.currentStep, accent: look.accent)),
                const SizedBox(height: 18),

                // ── Stat tiles ──
                _Enter(
                  on: true,
                  order: 3,
                  child: Row(
                    children: [
                      for (var i = 0; i < tiles.length; i++) ...[
                        if (i > 0) const SizedBox(width: 8),
                        Expanded(child: tiles[i]),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                // ── Message + actions ──
                _Enter(
                  on: true,
                  order: 4,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(v.message,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12.5, height: 1.4, color: Colors.white70)),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: _Press(
                              onTap: _openMyEv,
                              child: Container(
                                height: 48,
                                decoration: BoxDecoration(
                                  color: look.accent,
                                  borderRadius: BorderRadius.circular(16),
                                  boxShadow: [BoxShadow(color: look.accent.withValues(alpha: 0.18), blurRadius: 22, spreadRadius: -4, offset: const Offset(0, 6))],
                                ),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Text(look.cta, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: _kInk)),
                                    const SizedBox(width: 6),
                                    const Icon(Icons.arrow_forward_rounded, size: 18, color: _kInk),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          _Press(
                            onTap: _toggle,
                            child: _Glass(
                              radius: 16,
                              padding: const EdgeInsets.symmetric(horizontal: 14),
                              height: 48,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Text('Details', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: Colors.white)),
                                  const SizedBox(width: 2),
                                  AnimatedRotation(
                                    turns: _open ? 0.5 : 0,
                                    duration: const Duration(milliseconds: 300),
                                    curve: Curves.easeOutCubic,
                                    child: const Icon(Icons.keyboard_arrow_down_rounded, size: 20, color: Colors.white),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                // ── Details: slide down inside the panel ──
                AnimatedSize(
                  duration: const Duration(milliseconds: 380),
                  curve: Curves.easeOutCubic,
                  alignment: Alignment.topCenter,
                  child: _open
                      ? Padding(padding: const EdgeInsets.only(top: 12), child: _DarkDetails(visit: v, accent: look.accent))
                      : const SizedBox(width: double.infinity),
                ),

                // ── Handle: swipe up to close, tap for details ──
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _toggle,
                  onVerticalDragEnd: (d) {
                    if ((d.primaryVelocity ?? 0) < -200) widget.onClose();
                  },
                  child: Padding(
                    padding: const EdgeInsets.only(top: 12, bottom: 6),
                    child: Center(
                      child: Container(
                        width: 42,
                        height: 5,
                        decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(99)),
                      ),
                    ),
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

class _Glow extends StatelessWidget {
  const _Glow({required this.color, required this.size, required this.alpha});

  final Color color;
  final double size;
  final double alpha;

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(colors: [color.withValues(alpha: alpha), color.withValues(alpha: 0)]),
          ),
        ),
      );
}

/// Frosted glass box.
class _Glass extends StatelessWidget {
  const _Glass({required this.child, this.padding = EdgeInsets.zero, this.radius = 16, this.height});

  final Widget child;
  final EdgeInsets padding;
  final double radius;
  final double? height;

  @override
  Widget build(BuildContext context) => Container(
        height: height,
        padding: padding,
        alignment: height == null ? null : Alignment.center,
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.07),
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(color: Colors.white.withValues(alpha: 0.09)),
        ),
        child: child,
      );
}

/// Shrinks a little while pressed.
class _Press extends StatefulWidget {
  const _Press({required this.onTap, required this.child});

  final VoidCallback onTap;
  final Widget child;

  @override
  State<_Press> createState() => _PressState();
}

class _PressState extends State<_Press> {
  bool _down = false;

  @override
  Widget build(BuildContext context) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => _down = true),
        onTapCancel: () => setState(() => _down = false),
        onTapUp: (_) => setState(() => _down = false),
        onTap: widget.onTap,
        child: AnimatedScale(scale: _down ? 0.96 : 1, duration: const Duration(milliseconds: 120), child: widget.child),
      );
}

/// Number plate, drawn like a real Ethiopian plate: flag strip with ET, the code
/// number in its own box, the region above the number, an embossed white face
/// and two screws. A plate it cannot split ("ABC 123") is shown whole.
class _Plate extends StatelessWidget {
  const _Plate({required this.plate});

  final String plate;

  /// "AA 3 B95786" → (AA, 3, B95786); "AA-3-B95786" and "AA3B95786" too.
  static (String?, String?, String) _parts(String raw) {
    final p = raw.trim().toUpperCase();
    final m = RegExp(r'^([A-Z]{2,3})[\s\-]*([0-9])[\s\-]+([A-Z0-9][A-Z0-9\s\-]*)$').firstMatch(p) ??
        RegExp(r'^([A-Z]{2,3})[\s\-]*([0-9])([A-Z][A-Z0-9]*)$').firstMatch(p);
    if (m == null) return (null, null, p);
    return (m.group(1), m.group(2), m.group(3)!.replaceAll(RegExp(r'[\s\-]+'), ''));
  }

  @override
  Widget build(BuildContext context) {
    final (region, code, number) = _parts(plate);
    const face = TextStyle(
      fontSize: 15,
      height: 1,
      fontWeight: FontWeight.w900,
      color: _kInk,
      letterSpacing: 1.6,
      fontFeatures: [FontFeature.tabularFigures()],
    );

    Widget screw() => Container(
          width: 4,
          height: 4,
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(colors: [Color(0xFFCBD5E1), Color(0xFF64748B)]),
          ),
        );

    return Semantics(
      label: 'Plate $plate',
      child: Container(
        padding: const EdgeInsets.all(2),
        decoration: BoxDecoration(
          color: const Color(0xFF1F2937), // plate frame
          borderRadius: BorderRadius.circular(9),
          boxShadow: [
            BoxShadow(color: Colors.black.withValues(alpha: 0.35), blurRadius: 10, offset: const Offset(0, 4)),
          ],
        ),
        child: Container(
          height: 34,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(7),
            gradient: const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Colors.white, Color(0xFFE9EDF2)],
            ),
            border: Border.all(color: const Color(0xFFCBD5E1), width: 0.8),
          ),
          clipBehavior: Clip.antiAlias,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Flag strip: green, yellow, red, with ET.
              Container(
                width: 20,
                color: const Color(0xFF1E3A8A),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(1.5),
                      child: const SizedBox(
                        width: 12,
                        height: 9,
                        child: Column(
                          children: [
                            Expanded(child: ColoredBox(color: Color(0xFF078930), child: SizedBox.expand())),
                            Expanded(child: ColoredBox(color: Color(0xFFFCDD09), child: SizedBox.expand())),
                            Expanded(child: ColoredBox(color: Color(0xFFDA121A), child: SizedBox.expand())),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 3),
                    const Text('ET', style: TextStyle(fontSize: 7.5, height: 1, fontWeight: FontWeight.w900, color: Colors.white, letterSpacing: 0.4)),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              screw(),
              const SizedBox(width: 6),
              if (code != null) ...[
                // Code number in its own box.
                Container(
                  width: 22,
                  height: 24,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: _kInk,
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: Text(code, style: const TextStyle(fontSize: 14, height: 1, fontWeight: FontWeight.w900, color: Colors.white)),
                ),
                const SizedBox(width: 7),
              ],
              Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (region != null) ...[
                    Text(region, style: const TextStyle(fontSize: 7.5, height: 1, fontWeight: FontWeight.w900, color: Color(0xFF475569), letterSpacing: 1.2)),
                    const SizedBox(height: 2),
                  ],
                  Text(number, style: face),
                ],
              ),
              const SizedBox(width: 6),
              screw(),
              const SizedBox(width: 6),
            ],
          ),
        ),
      ),
    );
  }
}

class _RingText extends StatelessWidget {
  const _RingText({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(value,
                  style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: Colors.white, letterSpacing: -0.6, height: 1)),
            ),
            const SizedBox(height: 3),
            Text(label, maxLines: 1, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: Colors.white60)),
          ],
        ),
      );
}

/// Progress ring that fills to how far the visit has come.
class _Ring extends StatelessWidget {
  const _Ring({required this.value, required this.accent, required this.child});

  final double value;
  final Color accent;
  final Widget child;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 96,
        height: 96,
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: value),
          duration: const Duration(milliseconds: 1200),
          curve: Curves.easeOutCubic,
          builder: (_, t, c) => CustomPaint(painter: _RingPainter(value: t, accent: accent), child: c),
          child: Center(child: child),
        ),
      );
}

class _RingPainter extends CustomPainter {
  _RingPainter({required this.value, required this.accent});

  final double value;
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 8.0;
    final rect = Offset.zero & size;
    final r = rect.deflate(stroke / 2);
    canvas.drawCircle(rect.center, size.width / 2 - 14, Paint()..color = Colors.white.withValues(alpha: 0.04));
    canvas.drawArc(
        r,
        0,
        6.2832,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..color = Colors.white.withValues(alpha: 0.09));
    if (value <= 0) return;
    final sweep = 6.2832 * value;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..shader = SweepGradient(
        startAngle: 0,
        endAngle: 6.2832,
        colors: [accent.withValues(alpha: 0.55), accent, accent],
        stops: const [0, 0.5, 1],
        transform: const GradientRotation(-1.5708),
      ).createShader(r);
    canvas.drawArc(r, -1.5708, sweep, false, paint);
    // Glowing tip.
    final tip = Offset(r.center.dx + r.width / 2 * _cos(-1.5708 + sweep), r.center.dy + r.height / 2 * _sin(-1.5708 + sweep));
    canvas.drawCircle(tip, 7, Paint()..color = accent.withValues(alpha: 0.25));
    canvas.drawCircle(tip, 3.2, Paint()..color = Colors.white);
  }

  static double _cos(double a) => math.cos(a);
  static double _sin(double a) => math.sin(a);

  @override
  bool shouldRepaint(_RingPainter old) => old.value != value || old.accent != accent;
}

/// Checked in → Ready → Paid → Collected, as icons on a line.
class _Timeline extends StatelessWidget {
  const _Timeline({required this.steps, required this.current, required this.accent});

  final List<ShowroomStep> steps;
  final int current;
  final Color accent;

  static IconData _icon(String key) => switch (key) {
        'checked_in' => Icons.login_rounded,
        'ready' => Icons.task_alt_rounded,
        'paid' => Icons.payments_rounded,
        'collected' => Icons.key_rounded,
        _ => Icons.circle,
      };

  @override
  Widget build(BuildContext context) {
    final children = <Widget>[];
    for (var i = 0; i < steps.length; i++) {
      final s = steps[i];
      final isCurrent = !s.done && i == current;
      if (i > 0) {
        final lit = s.done || isCurrent;
        children.add(Expanded(
          child: Container(
            height: 2.5,
            margin: const EdgeInsets.only(bottom: 22),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(99),
              gradient: LinearGradient(
                colors: lit
                    ? [accent, isCurrent ? accent.withValues(alpha: 0.3) : accent]
                    : [Colors.white.withValues(alpha: 0.12), Colors.white.withValues(alpha: 0.12)],
              ),
            ),
          ),
        ));
      }
      children.add(_Node(icon: _icon(s.key), label: s.label, done: s.done, current: isCurrent, accent: accent));
    }
    return Row(crossAxisAlignment: CrossAxisAlignment.center, children: children);
  }
}

class _Node extends StatelessWidget {
  const _Node({required this.icon, required this.label, required this.done, required this.current, required this.accent});

  final IconData icon;
  final String label;
  final bool done;
  final bool current;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final circle = Container(
      width: 34,
      height: 34,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: done ? accent : (current ? _kInk : Colors.white.withValues(alpha: 0.06)),
        border: Border.all(color: done || current ? accent : Colors.white.withValues(alpha: 0.12), width: current ? 2 : 1),
      ),
      child: Icon(icon, size: 16, color: done ? _kInk : (current ? accent : Colors.white38)),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        current ? _Pulse(color: accent, child: circle) : circle,
        const SizedBox(height: 6),
        Text(
          label,
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: done || current ? FontWeight.w700 : FontWeight.w500,
            color: done || current ? Colors.white : Colors.white38,
          ),
        ),
      ],
    );
  }
}

/// A soft ring breathing around the current step.
class _Pulse extends StatefulWidget {
  const _Pulse({required this.color, required this.child});

  final Color color;
  final Widget child;

  @override
  State<_Pulse> createState() => _PulseState();
}

class _PulseState extends State<_Pulse> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        child: widget.child,
        builder: (_, c) => DecoratedBox(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: widget.color.withValues(alpha: 0.45 * (1 - _c.value)),
                blurRadius: 4,
                spreadRadius: 10 * _c.value,
              ),
            ],
          ),
          child: c,
        ),
      );
}

/// Glass stat tile: icon, big value, label.
class _Tile extends StatelessWidget {
  const _Tile({required this.icon, required this.value, required this.label, required this.accent, this.unit});

  final IconData icon;
  final String value;
  final String? unit;
  final String label;
  final Color accent;

  @override
  Widget build(BuildContext context) => _Glass(
        padding: const EdgeInsets.fromLTRB(12, 11, 10, 11),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 16, color: accent),
            const SizedBox(height: 8),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text.rich(
                TextSpan(children: [
                  TextSpan(
                      text: value,
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Colors.white, letterSpacing: -0.4)),
                  if (unit != null)
                    TextSpan(text: ' $unit', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Colors.white60)),
                ]),
                maxLines: 1,
              ),
            ),
            const SizedBox(height: 2),
            Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, color: Colors.white54)),
          ],
        ),
      );
}

/// Services and bill, on dark glass, rows dropping in one after another.
class _DarkDetails extends StatelessWidget {
  const _DarkDetails({required this.visit, required this.accent});

  final ShowroomVisit visit;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[
      const Padding(
        padding: EdgeInsets.only(bottom: 6),
        child: Text('SERVICES', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, letterSpacing: 1.4, color: Colors.white54)),
      ),
    ];
    if (visit.items.isEmpty) {
      rows.add(const Padding(
        padding: EdgeInsets.symmetric(vertical: 6),
        child: Text('The team will add the services here as they work on your car.',
            style: TextStyle(fontSize: 12.5, height: 1.4, color: Colors.white70)),
      ));
    } else {
      for (final item in visit.items) {
        rows.add(Padding(
          padding: const EdgeInsets.symmetric(vertical: 7),
          child: Row(
            children: [
              Container(width: 7, height: 7, decoration: BoxDecoration(color: accent, shape: BoxShape.circle)),
              const SizedBox(width: 10),
              Expanded(
                  child: Text(item.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Colors.white))),
              const SizedBox(width: 8),
              Text(item.priceLabel, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Colors.white)),
            ],
          ),
        ));
      }
      rows.add(Padding(
          padding: const EdgeInsets.symmetric(vertical: 6), child: Container(height: 1, color: Colors.white.withValues(alpha: 0.1))));
      if (visit.discountLabel != null) {
        rows.add(_line('Subtotal', visit.subtotalLabel));
        rows.add(_line('Discount', '− ${visit.discountLabel}'));
      }
      rows.add(Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Row(
          children: [
            Text(visit.inService ? 'Total so far' : 'Total',
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: Colors.white)),
            const Spacer(),
            Text(visit.totalLabel, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: accent, letterSpacing: -0.3)),
          ],
        ),
      ));
    }
    return _Glass(
      radius: 20,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [for (var i = 0; i < rows.length; i++) _Drop(index: i, child: rows[i])],
      ),
    );
  }

  static Widget _line(String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          children: [
            Text(label, style: const TextStyle(fontSize: 12.5, color: Colors.white60)),
            const Spacer(),
            Text(value, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: Colors.white70)),
          ],
        ),
      );
}

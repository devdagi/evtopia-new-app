part of 'my_car_screen.dart';

// ─────────────────────── At the EVTOPIA showroom ───────────────────────
//
// Live card at the top of My EV while the customer's car is at the showroom:
// where it is (checked in → ready → paid → collected), the bill, and what to pay.
// Past visits are listed further down the page.

const _kAmber = Color(0xFFE2A21B);

String _clock(DateTime t) {
  final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
  final m = t.minute.toString().padLeft(2, '0');
  return '$h:$m ${t.hour < 12 ? 'AM' : 'PM'}';
}

/// "9:41 AM" today, otherwise "Dec 4, 9:41 AM".
String _when(DateTime? t) {
  if (t == null) return '';
  final now = DateTime.now();
  final sameDay = t.year == now.year && t.month == now.month && t.day == now.day;
  if (sameDay) return _clock(t);
  return '${_monthDayYear(t.toIso8601String()).replaceAll(RegExp(r', \d{4}$'), '')}, ${_clock(t)}';
}

String _dayLabel(DateTime? t) => t == null ? '' : _monthDayYear(t.toIso8601String());

class _ShowroomCard extends StatefulWidget {
  const _ShowroomCard({super.key, required this.visit});

  final ShowroomVisit visit;

  @override
  State<_ShowroomCard> createState() => _ShowroomCardState();
}

class _ShowroomCardState extends State<_ShowroomCard> {
  /// The bill starts open when there is something to pay.
  late bool _billOpen = widget.visit.waitingForPayment;

  @override
  void didUpdateWidget(covariant _ShowroomCard old) {
    super.didUpdateWidget(old);
    // Open the bill when the car becomes ready to pay.
    if (!old.visit.waitingForPayment && widget.visit.waitingForPayment) _billOpen = true;
  }

  @override
  Widget build(BuildContext context) {
    final p = _Palette(context);
    final v = widget.visit;
    final tone = v.waitingForPayment ? _kAmber : p.accent;

    return Container(
      decoration: BoxDecoration(
        color: p.card,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: tone.withValues(alpha: p.isDark ? 0.45 : 0.35), width: 1.2),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ── Where the car is ──
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 0),
            child: Row(
              children: [
                _LiveDot(color: tone, live: !v.collected),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'At the EVTOPIA showroom',
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: p.muted),
                  ),
                ),
                _PlateChip(plate: v.plate),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 0),
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 350),
              transitionBuilder: (child, a) => FadeTransition(
                opacity: a,
                child: SlideTransition(
                  position: Tween<Offset>(begin: const Offset(0, 0.25), end: Offset.zero).animate(a),
                  child: child,
                ),
              ),
              child: Column(
                key: ValueKey(v.status),
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    v.headline,
                    style: TextStyle(
                      fontSize: 21,
                      fontWeight: FontWeight.w800,
                      color: p.text,
                      letterSpacing: -0.3,
                      height: 1.2,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    v.car.isEmpty ? v.message : '${v.car}${v.color == null ? '' : ' · ${v.color}'}',
                    style: TextStyle(fontSize: 13.5, color: p.muted, height: 1.35),
                  ),
                ],
              ),
            ),
          ),

          // ── Progress ──
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 20, 14, 0),
            child: _ShowroomSteps(visit: v, tone: tone),
          ),

          // ── What to do now ──
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 0),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
              decoration: BoxDecoration(
                color: tone.withValues(alpha: p.isDark ? 0.14 : 0.10),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    v.waitingForPayment
                        ? Icons.payments_rounded
                        : v.paid
                            ? Icons.key_rounded
                            : Icons.build_circle_rounded,
                    size: 20,
                    color: tone,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      v.message,
                      style: TextStyle(fontSize: 13.5, color: p.text, height: 1.4, fontWeight: FontWeight.w500),
                    ),
                  ),
                ],
              ),
            ),
          ),

          // ── Bill ──
          if (v.items.isNotEmpty) ...[
            const SizedBox(height: 6),
            InkWell(
              onTap: () => setState(() => _billOpen = !_billOpen),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 10, 18, 10),
                child: Row(
                  children: [
                    Text(
                      v.waitingForPayment ? 'To pay' : (v.paid ? 'Paid' : 'Bill so far'),
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: p.muted),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '${v.items.length} ${v.items.length == 1 ? 'service' : 'services'}',
                      style: TextStyle(fontSize: 12, color: p.faint),
                    ),
                    const Spacer(),
                    Text(
                      v.totalLabel,
                      style: TextStyle(
                        fontSize: v.waitingForPayment ? 19 : 16,
                        fontWeight: FontWeight.w800,
                        color: v.waitingForPayment ? tone : p.text,
                        letterSpacing: -0.2,
                      ),
                    ),
                    const SizedBox(width: 4),
                    AnimatedRotation(
                      turns: _billOpen ? 0.5 : 0,
                      duration: const Duration(milliseconds: 200),
                      child: Icon(Icons.keyboard_arrow_down_rounded, color: p.faint, size: 22),
                    ),
                  ],
                ),
              ),
            ),
            AnimatedCrossFade(
              duration: const Duration(milliseconds: 220),
              crossFadeState: _billOpen ? CrossFadeState.showSecond : CrossFadeState.showFirst,
              firstChild: const SizedBox(width: double.infinity),
              secondChild: Padding(
                padding: const EdgeInsets.fromLTRB(18, 0, 18, 4),
                child: _BillLines(visit: v),
              ),
            ),
          ],
          const SizedBox(height: 10),
        ],
      ),
    );
  }
}

/// What the customer reads under the step the car is at now.
String _nowCaption(ShowroomVisit v) {
  if (v.inService) return 'In progress';
  if (v.waitingForPayment) return 'Pay now';
  if (v.paid) return 'Pick it up';
  return '';
}

/// Checked in → Ready → Paid → Collected.
class _ShowroomSteps extends StatelessWidget {
  const _ShowroomSteps({required this.visit, required this.tone});

  final ShowroomVisit visit;
  final Color tone;

  @override
  Widget build(BuildContext context) {
    final p = _Palette(context);
    final steps = visit.steps;
    if (steps.isEmpty) return const SizedBox.shrink();
    final current = visit.collected ? steps.length : visit.currentStep;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < steps.length; i++)
          Expanded(
            child: Column(
              children: [
                SizedBox(
                  height: 30,
                  child: Row(
                    children: [
                      // line in from the previous step
                      Expanded(
                        child: i == 0
                            ? const SizedBox.shrink()
                            : AnimatedContainer(
                                duration: const Duration(milliseconds: 400),
                                height: 3,
                                decoration: BoxDecoration(
                                  color: i <= current ? tone : p.cardAlt,
                                  borderRadius: BorderRadius.circular(2),
                                ),
                              ),
                      ),
                      _StepDot(
                        done: steps[i].done,
                        current: i == current,
                        tone: tone,
                      ),
                      // line out to the next step
                      Expanded(
                        child: i == steps.length - 1
                            ? const SizedBox.shrink()
                            : AnimatedContainer(
                                duration: const Duration(milliseconds: 400),
                                height: 3,
                                decoration: BoxDecoration(
                                  color: i < current ? tone : p.cardAlt,
                                  borderRadius: BorderRadius.circular(2),
                                ),
                              ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 7),
                Text(
                  steps[i].label,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: i == current || steps[i].done ? FontWeight.w800 : FontWeight.w600,
                    color: steps[i].done || i == current ? p.text : p.faint,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  steps[i].done ? _when(steps[i].at) : (i == current ? _nowCaption(visit) : ''),
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 10.5, color: i == current && !steps[i].done ? tone : p.faint),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _StepDot extends StatelessWidget {
  const _StepDot({required this.done, required this.current, required this.tone});

  final bool done;
  final bool current;
  final Color tone;

  @override
  Widget build(BuildContext context) {
    final p = _Palette(context);
    final dot = AnimatedContainer(
      duration: const Duration(milliseconds: 350),
      width: 26,
      height: 26,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: done ? tone : (current ? p.card : p.cardAlt),
        border: current && !done ? Border.all(color: tone, width: 3) : null,
      ),
      child: done
          ? Icon(Icons.check_rounded, size: 16, color: p.isDark ? const Color(0xFF04140A) : Colors.white)
          : null,
    );
    if (!current || done) return dot;
    // The step the car is at now gently pulses.
    return dot
        .animate(onPlay: (c) => c.repeat(reverse: true))
        .scaleXY(begin: 1, end: 1.12, duration: 900.ms, curve: Curves.easeInOut);
  }
}

class _LiveDot extends StatelessWidget {
  const _LiveDot({required this.color, required this.live});

  final Color color;
  final bool live;

  @override
  Widget build(BuildContext context) {
    final dot = Container(
      width: 8,
      height: 8,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
    if (!live) return dot;
    return dot.animate(onPlay: (c) => c.repeat(reverse: true)).fade(begin: 1, end: 0.25, duration: 800.ms);
  }
}

class _PlateChip extends StatelessWidget {
  const _PlateChip({required this.plate});

  final String plate;

  @override
  Widget build(BuildContext context) {
    final p = _Palette(context);
    if (plate.isEmpty) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: p.sheet,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: p.border, width: 1.2),
      ),
      child: Text(
        plate,
        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: p.text, letterSpacing: 0.6),
      ),
    );
  }
}

/// Services with prices, then discount and total.
class _BillLines extends StatelessWidget {
  const _BillLines({required this.visit});

  final ShowroomVisit visit;

  @override
  Widget build(BuildContext context) {
    final p = _Palette(context);
    final v = visit;
    Widget line(String a, String b, {Color? color, bool bold = false}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  a,
                  style: TextStyle(fontSize: 13.5, color: color ?? p.text, fontWeight: bold ? FontWeight.w800 : FontWeight.w500),
                ),
              ),
              const SizedBox(width: 12),
              Text(
                b,
                style: TextStyle(fontSize: 13.5, color: color ?? p.text, fontWeight: bold ? FontWeight.w800 : FontWeight.w600),
              ),
            ],
          ),
        );

    return Column(
      children: [
        for (final item in v.items) line(item.name, item.priceLabel),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Divider(height: 1, color: p.border),
        ),
        if (v.discountLabel != null) ...[
          line('Subtotal', v.subtotalLabel, color: p.muted),
          line('Discount', '− ${v.discountLabel}', color: p.accent),
        ],
        line('Total', v.totalLabel, bold: true),
        if (v.paymentLabel != null) line('Paid by', v.paymentLabel!, color: p.muted),
      ],
    );
  }
}

/// One past visit (tap for the bill).
class _ShowroomHistoryTile extends StatelessWidget {
  const _ShowroomHistoryTile({required this.visit, required this.onTap});

  final ShowroomVisit visit;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = _Palette(context);
    final v = visit;
    final names = v.items.map((i) => i.name).join(', ');
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: p.card,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(18),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
            child: Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: p.accent.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: Icon(Icons.car_repair_rounded, color: p.accent, size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _dayLabel(v.collectedAt ?? v.checkedInAt),
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: p.text),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        names.isEmpty ? '${v.car} · ${v.plate}' : names,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12.5, color: p.muted),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  v.totalLabel,
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: p.text),
                ),
                Icon(Icons.chevron_right_rounded, color: p.faint),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Bill of a past visit, in a bottom sheet.
void _showShowroomVisit(BuildContext context, ShowroomVisit v) {
  final p = _Palette(context);
  showModalBottomSheet<void>(
    context: context,
    backgroundColor: p.sheet,
    isScrollControlled: true,
    showDragHandle: true,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (ctx) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.8),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(22, 0, 22, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Showroom visit',
                      style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: p.text),
                    ),
                  ),
                  _PlateChip(plate: v.plate),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                [
                  if (v.car.isNotEmpty) v.car,
                  if (v.checkedInAt != null) 'Checked in ${_when(v.checkedInAt)}',
                  if (v.collectedAt != null) 'collected ${_when(v.collectedAt)}',
                ].join(' · '),
                style: TextStyle(fontSize: 13, color: p.muted, height: 1.4),
              ),
              const SizedBox(height: 16),
              _BillLines(visit: v),
              if (v.code != null) ...[
                const SizedBox(height: 14),
                Text('Receipt ${v.code}', style: TextStyle(fontSize: 12, color: p.faint)),
              ],
            ],
          ),
        ),
      ),
    ),
  );
}

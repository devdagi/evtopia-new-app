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
          // ── Details ──
          InkWell(
            onTap: () => _openShowroomVisit(context, v),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 10, 14, 14),
              child: Row(
                children: [
                  Icon(Icons.receipt_long_rounded, size: 18, color: p.accent),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      v.reports.isNotEmpty ? 'Details, timeline and reports' : 'Visit details and timeline',
                      style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: p.accent),
                    ),
                  ),
                  Icon(Icons.chevron_right_rounded, color: p.accent),
                ],
              ),
            ),
          ),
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
    final names = [
      if (v.reports.isNotEmpty) '${v.reports.length} ${v.reports.length == 1 ? 'report' : 'reports'}',
      v.items.map((i) => i.name).join(', '),
    ].where((s) => s.isNotEmpty).join(' · ');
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

// ─────────────────────────── Visit details page ───────────────────────────
//
// Opened by tapping a showroom visit: which car, when each step happened, the
// bill, diagnose reports from the visit, and the receipt. Stays live while the
// visit is in progress (it reads the same data My EV refreshes).

void _openShowroomVisit(BuildContext context, ShowroomVisit visit) {
  HapticFeedback.selectionClick();
  Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => _ShowroomVisitPage(visit: visit)),
  );
}

class _ShowroomVisitPage extends ConsumerWidget {
  const _ShowroomVisitPage({required this.visit});

  final ShowroomVisit visit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = _Palette(context);
    // The latest copy of this visit (it may move on while the page is open).
    final data = ref.watch(showroomProvider).valueOrNull;
    final v = [if (data?.active != null) data!.active!, ...?data?.history]
            .where((x) => x.id == visit.id)
            .firstOrNull ??
        visit;
    final tone = v.waitingForPayment ? _kAmber : p.accent;
    final carName = v.vehicle?.name.isNotEmpty == true ? v.vehicle!.name : v.car;
    final logo = imageUrl(v.vehicle?.logoUrl);

    Widget section(String title, Widget child, {Widget? trailing}) => Padding(
          padding: const EdgeInsets.only(top: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(title, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: p.text, letterSpacing: -0.2)),
                  ),
                  if (trailing != null) trailing,
                ],
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(color: p.card, borderRadius: BorderRadius.circular(20)),
                child: child,
              ),
            ],
          ),
        );

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: p.isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: p.bg,
        bottomNavigationBar: v.receiptUrl == null
            ? null
            : Container(
                decoration: BoxDecoration(color: p.bg, border: Border(top: BorderSide(color: p.border))),
                padding: EdgeInsets.fromLTRB(20, 12, 20, 12 + MediaQuery.paddingOf(context).bottom),
                child: SizedBox(
                  height: 54,
                  child: FilledButton.icon(
                    onPressed: () => openLinkInApp(context, v.receiptUrl!, title: 'Receipt ${v.code ?? ''}'.trim()),
                    style: FilledButton.styleFrom(
                      backgroundColor: p.accent,
                      foregroundColor: p.onAccent,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                    ),
                    icon: const Icon(Icons.receipt_long_rounded),
                    label: const Text('View receipt'),
                  ),
                ),
              ),
        body: SafeArea(
          bottom: false,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
            physics: const BouncingScrollPhysics(),
            children: [
              // ── Top bar ──
              Row(
                children: [
                  _SquareButton(icon: Icons.arrow_back_rounded, tooltip: 'Back', onTap: () => Navigator.of(context).maybePop()),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Showroom visit', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: p.text)),
                        if (v.code != null) Text(v.code!, style: TextStyle(fontSize: 13, color: p.muted, fontWeight: FontWeight.w600)),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),

              // ── Car and status ──
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: p.card,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: tone.withValues(alpha: p.isDark ? 0.4 : 0.3)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 56,
                          height: 56,
                          padding: EdgeInsets.all(logo.isEmpty ? 0 : 9),
                          decoration: BoxDecoration(
                            color: logo.isEmpty ? p.accent.withValues(alpha: 0.14) : Colors.white,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: logo.isEmpty
                              ? Icon(Icons.electric_car_rounded, color: p.accent, size: 28)
                              : BrandLogoImage(url: logo, width: 38, height: 38, fit: BoxFit.contain),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(carName.isEmpty ? 'Your EV' : carName,
                                  style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800, color: p.text, letterSpacing: -0.3)),
                              const SizedBox(height: 6),
                              Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                                _PlateChip(plate: v.plate),
                                if (v.color != null) Text(v.color!, style: TextStyle(fontSize: 13, color: p.muted)),
                              ]),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        _LiveDot(color: tone, live: !v.collected),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(v.headline, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: p.text)),
                        ),
                      ],
                    ),
                    if (!v.collected) ...[
                      const SizedBox(height: 4),
                      Text(v.message, style: TextStyle(fontSize: 13.5, color: p.muted, height: 1.4)),
                    ],
                    if (v.vehicle != null) ...[
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Icon(Icons.verified_rounded, size: 16, color: p.accent),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text('Saved in your My EV garage',
                                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: p.accent)),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),

              // ── On arrival ──
              if (v.km != null || v.batteryPercent != null)
                section(
                  'When it arrived',
                  Row(
                    children: [
                      if (v.batteryPercent != null)
                        Expanded(child: _Fact(icon: Icons.battery_charging_full_rounded, label: 'Battery', value: '${v.batteryPercent}%')),
                      if (v.km != null)
                        Expanded(child: _Fact(icon: Icons.speed_rounded, label: 'Odometer', value: '${_thousands(v.km!)} km')),
                    ],
                  ),
                ),

              // ── Timeline ──
              section(
                'Timeline',
                Column(
                  children: [
                    for (var i = 0; i < v.steps.length; i++)
                      _TimelineRow(
                        step: v.steps[i],
                        current: !v.collected && i == v.currentStep,
                        last: i == v.steps.length - 1,
                        tone: tone,
                        caption: v.steps[i].done ? _whenFull(v.steps[i].at) : (!v.collected && i == v.currentStep ? _nowCaption(v) : ''),
                      ),
                  ],
                ),
              ),

              // ── Diagnose reports ──
              if (v.reports.isNotEmpty || v.reportsPending > 0)
                section(
                  'Diagnose reports',
                  Column(
                    children: [
                      for (final r in v.reports)
                        _VisitReportTile(
                          report: r,
                          onTap: () => _openVisitPdf(context, r.pdfUrl, r.title),
                        ),
                      if (v.reportsPending > 0)
                        Padding(
                          padding: EdgeInsets.only(top: v.reports.isEmpty ? 0 : 8),
                          child: Row(
                            children: [
                              Icon(Icons.hourglass_top_rounded, size: 18, color: _kAmber),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  v.reportsPending == 1
                                      ? 'A report from this visit is being checked by EVTOPIA. You will get a notification when it is ready.'
                                      : '${v.reportsPending} reports from this visit are being checked by EVTOPIA. You will get a notification when they are ready.',
                                  style: TextStyle(fontSize: 13.5, color: p.muted, height: 1.4),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),

              // ── Bill ──
              if (v.items.isNotEmpty)
                section(
                  v.paid || v.collected ? 'Bill (paid)' : 'Bill',
                  _BillLines(visit: v),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

String _thousands(int n) => n.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');

/// "Dec 4, 2026 · 9:41 AM"
String _whenFull(DateTime? t) => t == null ? '' : '${_monthDayYear(t.toIso8601String())} · ${_clock(t)}';

/// Opens a diagnose report PDF in the app's report viewer (used from Home too).
void openDiagnoseReportPdf(BuildContext context, String? url, String? title) => _openVisitPdf(context, url, title);

void _openVisitPdf(BuildContext context, String? url, String? title) {
  if (url == null || url.trim().isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('This report PDF is not available yet.')));
    return;
  }
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => _InAppReportViewerScreen(url: url, title: title?.trim().isNotEmpty == true ? title! : 'Diagnostic Report'),
    ),
  );
}

class _Fact extends StatelessWidget {
  const _Fact({required this.icon, required this.label, required this.value});

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final p = _Palette(context);
    return Row(
      children: [
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(color: p.accent.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(12)),
          child: Icon(icon, size: 20, color: p.accent),
        ),
        const SizedBox(width: 10),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: TextStyle(fontSize: 12, color: p.muted)),
            Text(value, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: p.text)),
          ],
        ),
      ],
    );
  }
}

class _TimelineRow extends StatelessWidget {
  const _TimelineRow({
    required this.step,
    required this.current,
    required this.last,
    required this.tone,
    required this.caption,
  });

  final ShowroomStep step;
  final bool current;
  final bool last;
  final Color tone;
  final String caption;

  @override
  Widget build(BuildContext context) {
    final p = _Palette(context);
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 26,
            child: Column(
              children: [
                _StepDot(done: step.done, current: current, tone: tone),
                if (!last)
                  Expanded(
                    child: Container(
                      width: 3,
                      margin: const EdgeInsets.symmetric(vertical: 4),
                      decoration: BoxDecoration(
                        color: step.done ? tone : p.cardAlt,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(top: 3, bottom: last ? 0 : 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    step.label,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: step.done || current ? FontWeight.w800 : FontWeight.w600,
                      color: step.done || current ? p.text : p.faint,
                    ),
                  ),
                  if (caption.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(caption, style: TextStyle(fontSize: 12.5, color: current && !step.done ? tone : p.muted)),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _VisitReportTile extends StatelessWidget {
  const _VisitReportTile({required this.report, required this.onTap});

  final DiagnoseReportModel report;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = _Palette(context);
    final title = report.title?.trim().isNotEmpty == true ? report.title!.trim() : 'Diagnose report';
    final meta = [
      if (report.batteryHealth != null) 'Battery ${report.batteryHealth}%',
      _monthDayYear(report.diagnoseDate),
    ].where((s) => s.isNotEmpty).join(' · ');
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: p.cardAlt,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 8, 12),
            child: Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(colors: [_kGreen500, _kGreen700], begin: Alignment.topLeft, end: Alignment.bottomRight),
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: const Icon(Icons.picture_as_pdf_rounded, color: Colors.white, size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: p.text)),
                      if (meta.isNotEmpty) Text(meta, style: TextStyle(fontSize: 12.5, color: p.muted)),
                    ],
                  ),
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

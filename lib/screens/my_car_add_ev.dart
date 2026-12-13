part of 'my_car_screen.dart';

// ───────────────────────────── Add / edit an EV ─────────────────────────────
//
// Three short pages that slide: brand (tap a logo) → model (type or tap a
// popular one) → year (tap a chip). A preview card on top fills in live and
// its Brand / Model / Year bar jumps back to a page. Continue / Save sit in a
// bar pinned to the bottom of the screen.

/// Popular models per brand, shown as one-tap suggestions.
Map<String, List<String>> _kPopularModels = {
  'byd': ['Atto 3', 'Seal'.tr, 'Dolphin'.tr, 'Seagull'.tr, 'Han'.tr, 'Song Plus'.tr, 'Tang'.tr, 'Yuan Plus'.tr],
  'tesla': ['Model 3', 'Model Y'.tr, 'Model S'.tr, 'Model X'.tr],
  'volkswagen': ['ID.4', 'ID.6', 'ID.3', 'ID. Unyx'.tr, 'e-Golf'],
  'vw': ['ID.4', 'ID.6', 'ID.3', 'ID. Unyx'.tr, 'e-Golf'],
  'toyota': ['bZ4X', 'bZ3', 'C-HR EV'.tr],
  'hyundai': ['Ioniq 5', 'Ioniq 6'.tr, 'Kona Electric'.tr],
  'kia': ['EV6', 'EV5', 'EV9', 'Niro EV'.tr],
  'nissan': ['Leaf', 'Ariya'.tr],
  'geely': ['Geometry C', 'Geometry A'.tr, 'Galaxy E8'.tr, 'Panda'.tr],
  'changan': ['Deepal S7', 'Deepal SL03'.tr, 'Lumin'.tr, 'Eado EV'.tr],
  'chery': ['eQ1', 'eQ7', 'Tiggo e'.tr],
  'mg': ['MG4', 'ZS EV'.tr, 'Marvel R'.tr],
  'mercedes': ['EQA', 'EQB', 'EQC', 'EQE', 'EQS'],
  'bmw': ['iX3', 'i3', 'i4', 'iX'],
  'audi': ['Q4 e-tron', 'e-tron', 'Q8 e-tron'.tr],
  'honda': ['e:NS1', 'e:NP1'],
  'neta': ['Neta V', 'Neta U'.tr, 'Aya'.tr],
  'xpeng': ['P7', 'G6', 'G9'],
  'nio': ['ES6', 'ET5', 'ES8'],
  'zeekr': ['001', 'X', '007'],
  'leapmotor': ['C11', 'T03', 'C10'],
  'gwm': ['Ora Good Cat', 'Ora 03'.tr],
  'ora': ['Good Cat', '03'],
  'wuling': ['Mini EV', 'Bingo'.tr],
  'dongfeng': ['Aeolus E70', 'Nammi 01'.tr],
  'jac': ['E-JS1', 'iEV7S'],
  'lynk': ['01', '06', '08', 'Z10'],
  'li auto': ['L6', 'L7', 'L9', 'Mega'.tr],
  'hongqi': ['E-HS9', 'E-QM5', 'EH7'],
  'jetour': ['Shanhai L7', 'Shanhai T2'.tr],
  'haval': ['H6 Hybrid', 'Jolion Hybrid'.tr],
  'avatr': ['11', '12', '07'],
  'aito': ['M5', 'M7', 'M9'],
  'voyah': ['Free', 'Dreamer'.tr, 'Courage'.tr],
  'polestar': ['2', '3', '4'],
  'baic': ['EU5', 'Arcfox Alpha S'.tr],
  'volvo': ['EX30', 'EX40', 'EC40', 'EX90'],
  'ford': ['Mustang Mach-E', 'F-150 Lightning'.tr, 'Explorer EV'.tr],
  'porsche': ['Taycan', 'Macan Electric'.tr],
  'jaguar': ['I-Pace'],
  'lexus': ['RZ', 'UX 300e'.tr],
};

/// Most common EV brands in Ethiopia first (the folded grid shows only the first few).
const List<String> _kBrandOrder = [
  'byd', 'toyota', 'volkswagen', 'tesla', 'hyundai', 'geely', 'changan', 'nissan', 'kia', 'chery', 'mercedes-benz',
  'bmw', 'audi', 'mg', 'honda', 'xpeng', 'nio', 'zeekr', 'leapmotor', 'jetour', 'dongfeng', 'haval', 'ora',
];

List<BrandLogoModel> _ordered(List<BrandLogoModel> logos) {
  int rank(BrandLogoModel l) {
    final i = _kBrandOrder.indexOf(l.name.trim().toLowerCase());
    return i == -1 ? _kBrandOrder.length : i;
  }

  final list = [...logos];
  list.sort((a, b) {
    final r = rank(a).compareTo(rank(b));
    return r != 0 ? r : a.name.toLowerCase().compareTo(b.name.toLowerCase());
  });
  return list;
}

List<String> _popularModelsFor(String brand) {
  final b = brand.trim().toLowerCase();
  if (b.isEmpty) return const [];
  for (final e in _kPopularModels.entries) {
    if (b == e.key || b.startsWith('${e.key} ') || (e.key.length > 2 && b.contains(e.key))) {
      return e.value;
    }
  }
  return const [];
}

// ───────────────────────────── Live preview ─────────────────────────────

class _EVPreviewCard extends StatelessWidget {
  const _EVPreviewCard({
    required this.title,
    required this.make,
    required this.model,
    required this.year,
    required this.logoUrl,
    required this.step,
    required this.onStepTap,
  });

  final String title;
  final String make;
  final String model;
  final String year;
  final String? logoUrl;
  final int step;
  final ValueChanged<int> onStepTap;

  @override
  Widget build(BuildContext context) {
    final p = _Palette(context);
    final name = [make, model].where((s) => s.isNotEmpty).join(' ');
    final url = imageUrl(logoUrl);
    final steps = [make.isNotEmpty, model.isNotEmpty, year.isNotEmpty];

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: p.isDark
              ? const [Color(0xFF15301F), Color(0xFF171B20)]
              : const [Color(0xFFDDF3E6), Color(0xFFF8F9FA)],
        ),
        border: Border.all(color: p.accent.withValues(alpha: p.isDark ? 0.22 : 0.3)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          // Faint car mark in the corner.
          Positioned(
            right: -18,
            bottom: -26,
            child: Icon(
              Icons.electric_car_rounded,
              size: 150,
              color: p.accent.withValues(alpha: p.isDark ? 0.07 : 0.09),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    // Brand logo, or a bolt until a brand is chosen.
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 280),
                      transitionBuilder: (c, a) => ScaleTransition(scale: a, child: FadeTransition(opacity: a, child: c)),
                      child: Container(
                        key: ValueKey(url.isEmpty ? 'bolt-${make.isEmpty}' : url),
                        width: 62,
                        height: 62,
                        padding: EdgeInsets.all(url.isEmpty ? 0 : 10),
                        decoration: BoxDecoration(
                          color: url.isEmpty ? p.accent.withValues(alpha: 0.16) : Colors.white,
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: url.isEmpty
                            ? (make.isEmpty
                                ? Icon(Icons.bolt_rounded, color: p.accent, size: 32)
                                : Center(
                                    child: Text(
                                      make.characters.first.toUpperCase(),
                                      style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: p.accent),
                                    ),
                                  ))
                            : BrandLogoImage(url: url, fit: BoxFit.contain),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: p.accent),
                          ),
                          const SizedBox(height: 3),
                          AnimatedSwitcher(
                            duration: const Duration(milliseconds: 200),
                            child: Text(
                              name.isEmpty ? 'Your EV'.tr : name,
                              key: ValueKey(name),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 23,
                                height: 1.15,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.4,
                                color: name.isEmpty ? p.faint : p.text,
                              ),
                            ),
                          ),
                          if (year.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(year, style: TextStyle(fontSize: 13, color: p.muted, fontWeight: FontWeight.w600)),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                // Brand · Model · Year: where you are; tap to go back.
                Row(
                  children: [
                    for (var i = 0; i < 3; i++) ...[
                      if (i > 0) const SizedBox(width: 6),
                      Expanded(
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => onStepTap(i),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              AnimatedContainer(
                                duration: const Duration(milliseconds: 300),
                                height: i == step ? 5 : 4,
                                decoration: BoxDecoration(
                                  color: i == step
                                      ? p.accent
                                      : steps[i]
                                          ? p.accent.withValues(alpha: 0.5)
                                          : p.text.withValues(alpha: 0.1),
                                  borderRadius: BorderRadius.circular(3),
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                ['Brand'.tr, 'Model'.tr, 'Year'.tr][i],
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: i == step ? FontWeight.w800 : FontWeight.w600,
                                  color: i == step ? p.text : (steps[i] ? p.muted : p.faint),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ───────────────────────────── The form ─────────────────────────────

class _EVForm extends StatefulWidget {
  const _EVForm({
    super.key,
    required this.formKey,
    required this.makeController,
    required this.modelController,
    required this.yearController,
    required this.logos,
    required this.selectedLogoId,
    required this.step,
    required this.onBrandPicked,
    required this.onChanged,
  });

  final GlobalKey<FormState> formKey;
  final TextEditingController makeController;
  final TextEditingController modelController;
  final TextEditingController yearController;
  final List<BrandLogoModel> logos;
  final int? selectedLogoId;

  /// Page shown: 0 brand, 1 model, 2 year.
  final int step;

  /// A brand logo was tapped (null = "Other", type the brand).
  final ValueChanged<BrandLogoModel?> onBrandPicked;

  /// Any field changed (the preview and the bottom button follow).
  final VoidCallback onChanged;

  @override
  State<_EVForm> createState() => _EVFormState();
}

class _EVFormState extends State<_EVForm> {
  static const _collapsedCount = 11; // + "Other" = three rows of four

  late bool _otherBrand;
  late bool _otherYear;
  bool _showAllBrands = false;
  bool _forward = true;
  String _query = '';

  int get _yearNow => DateTime.now().year;
  List<int> get _yearChoices => [for (var y = _yearNow + 1; y >= _yearNow - 10; y--) y];

  @override
  void initState() {
    super.initState();
    final make = widget.makeController.text.trim().toLowerCase();
    _otherBrand = make.isNotEmpty && !widget.logos.any((l) => l.name.trim().toLowerCase() == make);
    final y = int.tryParse(widget.yearController.text.trim());
    _otherYear = y != null && !_yearChoices.contains(y);
  }

  @override
  void didUpdateWidget(covariant _EVForm old) {
    super.didUpdateWidget(old);
    if (old.step != widget.step) _forward = widget.step > old.step;
    // Logos arrive after the form opens: re-check whether the brand is a known one.
    if (old.logos.isEmpty && widget.logos.isNotEmpty) {
      final make = widget.makeController.text.trim().toLowerCase();
      _otherBrand = make.isNotEmpty && !widget.logos.any((l) => l.name.trim().toLowerCase() == make);
    }
  }

  InputDecoration _decoration(_Palette p, {required String hint, required IconData icon, Widget? suffix}) {
    OutlineInputBorder b(Color c, [double w = 1]) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: c, width: w),
        );
    return InputDecoration(
      hintText: hint,
      hintStyle: TextStyle(color: p.faint, fontSize: 15, fontWeight: FontWeight.w500),
      prefixIcon: Icon(icon, size: 20, color: p.muted),
      suffixIcon: suffix,
      filled: true,
      fillColor: p.cardAlt,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 17),
      border: b(Colors.transparent),
      enabledBorder: b(Colors.transparent),
      focusedBorder: b(p.accent, 1.6),
      errorBorder: b(p.cs.error.withValues(alpha: 0.6)),
      focusedErrorBorder: b(p.cs.error, 1.6),
    );
  }

  void _pickBrand(BrandLogoModel? logo) {
    HapticFeedback.selectionClick();
    setState(() {
      _otherBrand = logo == null;
      _query = '';
    });
    widget.onBrandPicked(logo);
  }

  void _pickYear(int year) {
    HapticFeedback.selectionClick();
    // Tapping the chosen year again clears it (the year is optional).
    final current = widget.yearController.text.trim();
    widget.yearController.text = current == '$year' ? '' : '$year';
    setState(() => _otherYear = false);
    widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final p = _Palette(context);
    final page = switch (widget.step) {
      0 => _brandPage(p),
      1 => _modelPage(p),
      _ => _yearPage(p),
    };
    final currentKey = ValueKey('ev-step-${widget.step}');

    return Form(
      key: widget.formKey,
      child: ClipRect(
        child: AnimatedSize(
          duration: const Duration(milliseconds: 320),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 380),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            layoutBuilder: (current, previous) => Stack(
              alignment: Alignment.topCenter,
              children: [...previous, if (current != null) current],
            ),
            // Continue: the new page comes in from the right, the old one leaves to the left.
            // Back: the other way round.
            transitionBuilder: (child, animation) {
              final incoming = child.key == currentKey;
              final dir = _forward ? 1.0 : -1.0;
              return SlideTransition(
                position: Tween<Offset>(
                  begin: Offset(incoming ? dir : -dir, 0),
                  end: Offset.zero,
                ).animate(animation),
                child: FadeTransition(opacity: animation, child: child),
              );
            },
            child: KeyedSubtree(key: currentKey, child: page),
          ),
        ),
      ),
    );
  }

  Widget _pageTitle(_Palette p, String title, String subtitle) => Padding(
        padding: const EdgeInsets.only(bottom: 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: p.text, letterSpacing: -0.5, height: 1.15),
            ),
            const SizedBox(height: 5),
            Text(subtitle, style: TextStyle(fontSize: 14, color: p.muted, height: 1.35)),
          ],
        ),
      );

  // ── Page 1: brand ──
  Widget _brandPage(_Palette p) {
    final make = widget.makeController.text.trim();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _pageTitle(p, 'Which brand is your EV?'.tr, 'Tap its logo, then Continue.'.tr),
        if (widget.logos.isNotEmpty) _buildBrandGrid(p),
        AnimatedSize(
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: _otherBrand || widget.logos.isEmpty
              ? Padding(
                  padding: EdgeInsets.only(top: widget.logos.isEmpty ? 0 : 14),
                  child: TextFormField(
                    controller: widget.makeController,
                    autofocus: make.isEmpty,
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: p.text),
                    decoration: _decoration(p, hint: 'Type the brand, e.g. Jetour'.tr, icon: Icons.edit_rounded),
                    textCapitalization: TextCapitalization.words,
                    textInputAction: TextInputAction.done,
                    validator: (v) => (v == null || v.trim().isEmpty) ? 'Enter the brand'.tr : null,
                  ),
                )
              : const SizedBox(width: double.infinity),
        ),
      ],
    );
  }

  // ── Page 2: model ──
  Widget _modelPage(_Palette p) {
    final make = widget.makeController.text.trim();
    final model = widget.modelController.text.trim();
    final suggestions = _popularModelsFor(make);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _pageTitle(
          p,
          make.isEmpty ? 'Which model?'.tr : 'Which {make} model?'.trf({'make': make}),
          suggestions.isEmpty ? 'Type the model name.'.tr : 'Type it, or tap one below.'.tr,
        ),
        TextFormField(
          controller: widget.modelController,
          autofocus: model.isEmpty,
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: p.text),
          decoration: _decoration(
            p,
            hint: suggestions.isNotEmpty ? 'e.g. ${suggestions.first}' : 'e.g. Atto 3, Model Y, ID.4'.tr,
            icon: Icons.directions_car_rounded,
            suffix: model.isEmpty
                ? null
                : IconButton(
                    icon: Icon(Icons.close_rounded, size: 18, color: p.faint),
                    onPressed: () {
                      widget.modelController.clear();
                      widget.onChanged();
                    },
                  ),
          ),
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.done,
          onChanged: (_) => widget.onChanged(),
          validator: (v) => (v == null || v.trim().isEmpty) ? 'Enter the model'.tr : null,
        ),
        if (suggestions.isNotEmpty) ...[
          const SizedBox(height: 22),
          Text('Popular {make} models'.trf({'make': make}), style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: p.muted)),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (var i = 0; i < suggestions.length; i++)
                _Pill(
                  label: suggestions[i],
                  selected: model.toLowerCase() == suggestions[i].toLowerCase(),
                  onTap: () {
                    HapticFeedback.selectionClick();
                    widget.modelController.text = suggestions[i];
                    FocusScope.of(context).unfocus();
                    widget.onChanged();
                  },
                ).animate(delay: (40 * i).ms).fadeIn(duration: 220.ms).scaleXY(begin: 0.9, curve: Curves.easeOut),
            ],
          ),
        ],
      ],
    );
  }

  // ── Page 3: year ──
  Widget _yearPage(_Palette p) {
    final year = widget.yearController.text.trim();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _pageTitle(p, 'What year is it?'.tr, 'Optional. Not sure? Just tap Save.'.tr),
        LayoutBuilder(
          builder: (context, c) {
            const cols = 4;
            const gap = 8.0;
            final w = (c.maxWidth - gap * (cols - 1)) / cols;
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                for (final y in _yearChoices)
                  SizedBox(
                    width: w,
                    height: 48,
                    child: _Pill(
                      label: '$y',
                      expand: true,
                      selected: !_otherYear && year == '$y',
                      onTap: () => _pickYear(y),
                    ),
                  ),
                SizedBox(
                  width: w,
                  height: 48,
                  child: _Pill(
                    label: 'Older'.tr,
                    expand: true,
                    selected: _otherYear,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setState(() => _otherYear = true);
                    },
                  ),
                ),
              ],
            );
          },
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: !_otherYear
              ? const SizedBox(width: double.infinity)
              : Padding(
                  padding: const EdgeInsets.only(top: 14),
                  child: TextFormField(
                    controller: widget.yearController,
                    autofocus: true,
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: p.text),
                    decoration: _decoration(p, hint: 'e.g. ${_yearNow - 14}', icon: Icons.calendar_today_rounded),
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(4)],
                    onChanged: (_) => widget.onChanged(),
                    validator: (v) {
                      if (v == null || v.trim().isEmpty) return null;
                      final y = int.tryParse(v.trim());
                      if (y == null || y < 1990 || y > _yearNow + 1) {
                        return 'Enter a year between 1990 and {y}'.trf({'y': _yearNow + 1});
                      }
                      return null;
                    },
                  ),
                ),
        ),
      ],
    );
  }

  Widget _buildBrandGrid(_Palette p) {
    final logos = _ordered(widget.logos);
    final q = _query.trim().toLowerCase();
    final selectedId = _otherBrand ? null : widget.selectedLogoId;

    List<BrandLogoModel> shown;
    if (q.isNotEmpty) {
      shown = logos.where((l) => l.name.toLowerCase().contains(q)).toList();
    } else if (_showAllBrands || logos.length <= _collapsedCount + 1) {
      shown = logos;
    } else {
      // Keep the chosen brand visible when the grid is folded.
      final picked = logos.where((l) => l.id == selectedId).toList();
      shown = [...picked, ...logos.where((l) => l.id != selectedId)].take(_collapsedCount).toList();
    }
    final canFold = q.isEmpty && logos.length > _collapsedCount + 1;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (logos.length > 8) ...[
          TextField(
            onChanged: (v) => setState(() => _query = v),
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: p.text),
            decoration: _decoration(p, hint: 'Search {n} brands'.trf({'n': logos.length}), icon: Icons.search_rounded).copyWith(
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            ),
          ),
          const SizedBox(height: 14),
        ],
        LayoutBuilder(
          builder: (context, c) {
            const cols = 4;
            const gap = 10.0;
            final w = (c.maxWidth - gap * (cols - 1)) / cols;
            return Wrap(
              spacing: gap,
              runSpacing: 14,
              children: [
                for (final l in shown)
                  SizedBox(
                    width: w,
                    child: _BrandTile(
                      label: l.name,
                      logoUrl: imageUrl(l.logoUrl),
                      selected: l.id == selectedId,
                      onTap: () => _pickBrand(l),
                    ),
                  ),
                SizedBox(
                  width: w,
                  child: _BrandTile(
                    label: 'Other'.tr,
                    icon: Icons.edit_rounded,
                    selected: _otherBrand,
                    onTap: () => _pickBrand(null),
                  ),
                ),
              ],
            );
          },
        ),
        if (q.isNotEmpty && shown.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(
              'No brand called "{q}". Tap Other to type it.'.trf({'q': _query.trim()}),
              style: TextStyle(fontSize: 13, color: p.muted),
            ),
          ),
        if (canFold)
          Align(
            alignment: Alignment.center,
            child: TextButton.icon(
              onPressed: () => setState(() => _showAllBrands = !_showAllBrands),
              style: TextButton.styleFrom(foregroundColor: p.accent),
              icon: AnimatedRotation(
                turns: _showAllBrands ? 0.5 : 0,
                duration: const Duration(milliseconds: 200),
                child: const Icon(Icons.keyboard_arrow_down_rounded, size: 20),
              ),
              label: Text(
                _showAllBrands ? 'Show fewer brands'.tr : 'Show all {n} brands'.trf({'n': logos.length}),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ),
      ],
    );
  }
}

class _BrandTile extends StatelessWidget {
  const _BrandTile({
    required this.label,
    required this.selected,
    required this.onTap,
    this.logoUrl = '',
    this.icon,
  });

  final String label;
  final String logoUrl;
  final IconData? icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = _Palette(context);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Column(
        children: [
          AspectRatio(
            aspectRatio: 1,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned.fill(
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: selected ? p.accent : Colors.transparent, width: 2.2),
                    ),
                    child: AnimatedScale(
                      scale: selected ? 0.94 : 1,
                      duration: const Duration(milliseconds: 180),
                      child: Container(
                        padding: EdgeInsets.all(icon == null ? 12 : 0),
                        decoration: BoxDecoration(
                          color: icon == null ? Colors.white : p.cardAlt,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: icon != null
                            ? Icon(icon, color: selected ? p.accent : p.muted, size: 24)
                            : (logoUrl.isEmpty
                                ? Center(
                                    child: Text(
                                      label.isEmpty ? '?' : label.characters.first.toUpperCase(),
                                      style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: Color(0xFF111418)),
                                    ),
                                  )
                                : BrandLogoImage(url: logoUrl, fit: BoxFit.contain)),
                      ),
                    ),
                  ),
                ),
                if (selected)
                  Positioned(
                    top: -4,
                    right: -4,
                    child: Container(
                      width: 20,
                      height: 20,
                      decoration: BoxDecoration(
                        color: p.accent,
                        shape: BoxShape.circle,
                        border: Border.all(color: p.bg, width: 2),
                      ),
                      child: Icon(Icons.check_rounded, size: 12, color: p.onAccent),
                    ).animate().scale(duration: 200.ms, curve: Curves.easeOutBack),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12,
              fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
              color: selected ? p.text : p.muted,
            ),
          ),
        ],
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.label, required this.selected, required this.onTap, this.expand = false});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  /// Fill the box it is given, text centred (year grid).
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final p = _Palette(context);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(expand ? 14 : 22),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          alignment: expand ? Alignment.center : null,
          decoration: BoxDecoration(
            color: selected ? p.accent : p.cardAlt,
            borderRadius: BorderRadius.circular(expand ? 14 : 22),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 14,
              fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
              color: selected ? p.onAccent : p.text,
            ),
          ),
        ),
      ),
    );
  }
}

/// Bottom bar while adding or editing an EV: Back / Cancel and Continue / Save.
class _SaveBar extends StatelessWidget {
  const _SaveBar({
    required this.step,
    required this.ready,
    required this.saving,
    required this.onNext,
    this.onBack,
    this.onCancel,
  });

  final int step;

  /// The current page is filled in (brand, model; the year is optional).
  final bool ready;
  final bool saving;
  final VoidCallback onNext;
  final VoidCallback? onBack;
  final VoidCallback? onCancel;

  @override
  Widget build(BuildContext context) {
    final p = _Palette(context);
    final last = step >= 2;
    final label = ready
        ? (last ? 'Save to my garage'.tr : 'Continue'.tr)
        : (step == 0 ? 'Choose a brand'.tr : 'Enter the model'.tr);

    return Container(
      decoration: BoxDecoration(
        color: p.bg,
        border: Border(top: BorderSide(color: p.border)),
      ),
      padding: EdgeInsets.fromLTRB(20, 12, 20, 12 + MediaQuery.of(context).padding.bottom),
      // Fixed height: the bar must never grow (the Back button's size animation
      // would otherwise stretch to the whole screen height).
      child: SizedBox(
        height: 54,
        child: Row(
        children: [
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 220),
            transitionBuilder: (c, a) => SizeTransition(
              sizeFactor: a,
              axis: Axis.horizontal,
              axisAlignment: -1,
              child: FadeTransition(opacity: a, child: c),
            ),
            child: onBack != null
                ? Padding(
                    key: const ValueKey('back'),
                    padding: const EdgeInsets.only(right: 10),
                    child: SizedBox(
                      width: 54,
                      height: 54,
                      child: IconButton.filledTonal(
                        onPressed: saving ? null : onBack,
                        style: IconButton.styleFrom(
                          backgroundColor: p.cardAlt,
                          foregroundColor: p.text,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                        ),
                        icon: const Icon(Icons.arrow_back_rounded),
                        tooltip: 'Back'.tr,
                      ),
                    ),
                  )
                : onCancel != null
                    ? Padding(
                        key: const ValueKey('cancel'),
                        padding: const EdgeInsets.only(right: 8),
                        child: SizedBox(
                          height: 54,
                          child: TextButton(
                            onPressed: saving ? null : onCancel,
                            style: TextButton.styleFrom(
                              foregroundColor: p.muted,
                              padding: const EdgeInsets.symmetric(horizontal: 16),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                            ),
                            child: Text('Cancel'.tr, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                          ),
                        ),
                      )
                    : const SizedBox.shrink(key: ValueKey('none')),
          ),
          Expanded(
            child: SizedBox(
              height: 54,
              child: FilledButton(
                onPressed: ready && !saving ? onNext : null,
                style: FilledButton.styleFrom(
                  backgroundColor: p.accent,
                  foregroundColor: p.onAccent,
                  disabledBackgroundColor: p.cardAlt,
                  disabledForegroundColor: p.faint,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  elevation: 0,
                  textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                ),
                child: saving
                    ? SizedBox(
                        height: 22,
                        width: 22,
                        child: CircularProgressIndicator(strokeWidth: 2.5, color: p.onAccent),
                      )
                    : AnimatedSwitcher(
                        duration: const Duration(milliseconds: 200),
                        child: Row(
                          key: ValueKey(label),
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(label),
                            if (ready) ...[
                              const SizedBox(width: 8),
                              Icon(last ? Icons.check_rounded : Icons.arrow_forward_rounded, size: 20),
                            ],
                          ],
                        ),
                      ),
              ),
            ),
          ),
        ],
      ),
      ),
    );
  }
}

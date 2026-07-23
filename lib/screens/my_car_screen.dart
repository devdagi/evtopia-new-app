import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:syncfusion_flutter_pdfviewer/pdfviewer.dart';

import '../models/my_car_model.dart';
import '../models/user_model.dart';
import '../providers/auth_provider.dart';
import '../providers/my_car_provider.dart';
import '../utils/image_url.dart';
import '../widgets/auth_ui_common.dart';
import '../widgets/brand_logo_image.dart';
import '../widgets/skeleton_loader.dart';

/// Profile → My Car: add/edit EV, brand logo, diagnose reports.
class MyCarScreen extends ConsumerStatefulWidget {
  const MyCarScreen({super.key});

  @override
  ConsumerState<MyCarScreen> createState() => _MyCarScreenState();
}

class _MyCarScreenState extends ConsumerState<MyCarScreen> {
  static const _primaryGreen = Color(0xFF2E7D32);

  bool _editing = false;
  bool _saving = false;
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _makeController;
  late final TextEditingController _modelController;
  late final TextEditingController _yearController;

  int? _selectedLogoId;
  /// True when user picked from dropdown (don't overwrite until brand changes).
  bool _logoPickedManually = false;
  List<BrandLogoModel> _logos = const [];

  @override
  void initState() {
    super.initState();
    _makeController = TextEditingController();
    _modelController = TextEditingController();
    _yearController = TextEditingController();
    _makeController.addListener(_onBrandChanged);
  }

  @override
  void dispose() {
    _makeController.removeListener(_onBrandChanged);
    _makeController.dispose();
    _modelController.dispose();
    _yearController.dispose();
    super.dispose();
  }

  void _syncLogos(List<BrandLogoModel> logos) {
    if (_logos.length == logos.length &&
        (_logos.isEmpty ||
            (_logos.first.id == logos.first.id &&
                _logos.last.id == logos.last.id))) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() => _logos = logos);
      _autoMatchBrandLogo();
    });
  }

  void _onBrandChanged() {
    if (_logoPickedManually) {
      // Re-enable auto-match when brand text changes after a manual pick
      _logoPickedManually = false;
    }
    _autoMatchBrandLogo();
  }

  void _autoMatchBrandLogo() {
    final brand = _makeController.text.trim().toLowerCase();
    if (brand.isEmpty || _logos.isEmpty) {
      if (!_logoPickedManually && _selectedLogoId != null && brand.isEmpty) {
        setState(() => _selectedLogoId = null);
      }
      return;
    }
    if (_logoPickedManually) return;

    BrandLogoModel? match;
    for (final logo in _logos) {
      if (logo.name.trim().toLowerCase() == brand) {
        match = logo;
        break;
      }
    }
    if (match == null) {
      for (final logo in _logos) {
        final n = logo.name.trim().toLowerCase();
        if (brand.contains(n) || n.contains(brand)) {
          match = logo;
          break;
        }
      }
    }

    final newId = match?.id;
    if (newId != _selectedLogoId) {
      setState(() => _selectedLogoId = newId);
    }
  }

  void _fillForm(VehicleInfo? vehicle) {
    _makeController.removeListener(_onBrandChanged);
    _makeController.text = vehicle?.make ?? '';
    _modelController.text = vehicle?.model ?? '';
    // MySQL YEAR may arrive as "2024" or a date-like string
    final rawYear = vehicle?.year?.trim() ?? '';
    final yearMatch = RegExp(r'(\d{4})').firstMatch(rawYear);
    _yearController.text = yearMatch?.group(1) ?? rawYear;
    _makeController.addListener(_onBrandChanged);
    _selectedLogoId = vehicle?.brandLogoId;
    _logoPickedManually = vehicle?.brandLogoId != null;
  }

  BrandLogoModel? get _selectedLogo {
    if (_selectedLogoId == null) return null;
    for (final l in _logos) {
      if (l.id == _selectedLogoId) return l;
    }
    return null;
  }

  String? get _previewLogoUrl {
    final selected = _selectedLogo?.logoUrl;
    if (selected != null && selected.isNotEmpty) return selected;
    return null;
  }

  Future<void> _saveVehicle() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      final vehicle = await ref.read(myCarServiceProvider).saveVehicle(
            make: _makeController.text.trim(),
            model: _modelController.text.trim(),
            year: _yearController.text.trim(),
            brandLogoId: _selectedLogoId,
            clearLogo: _selectedLogoId == null,
          );

      final auth = ref.read(authProvider);
      final user = auth.user;
      if (user != null) {
        final updated = UserModel(
          id: user.id,
          name: user.name,
          email: user.email,
          phone: user.phone,
          profilePhoto: user.profilePhoto,
          gender: user.gender,
          dateOfBirth: user.dateOfBirth,
          country: user.country,
          phoneCode: user.phoneCode,
          vehicle: VehicleModel(
            make: vehicle.make,
            model: vehicle.model,
            year: vehicle.year,
            serviceDate: vehicle.serviceDate,
          ),
          emailVerified: user.emailVerified,
          profileIncomplete: user.profileIncomplete,
        );
        ref.read(authProvider.notifier).setUser(updated);
      }

      ref.invalidate(myCarProvider);
      if (mounted) {
        setState(() {
          _editing = false;
          _saving = false;
          _logoPickedManually = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('My EV saved successfully'),
            backgroundColor: AuthUiCommon.primaryGreen,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.toString().replaceFirst('Exception: ', '')),
            backgroundColor: Colors.red.shade700,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  void _openPdf(String? url, [String? title]) {
    if (url == null || url.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Report PDF document is unavailable.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => _InAppReportViewerScreen(
          url: url,
          title: title ?? 'Diagnostic Report',
        ),
      ),
    );
  }

  String _formatDate(String? raw) {
    if (raw == null || raw.isEmpty) return '';
    final dt = DateTime.tryParse(raw);
    if (dt == null) return raw;
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    return '${months[dt.month - 1]} ${dt.day}, ${dt.year}';
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(myCarProvider);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: colorScheme.surface,
      appBar: AppBar(
        title: const Text('My EV', style: TextStyle(fontWeight: FontWeight.w700, letterSpacing: 0.5)),
        centerTitle: true,
        backgroundColor: Colors.transparent,
        elevation: 0,
        foregroundColor: colorScheme.onSurface,
        flexibleSpace: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                _primaryGreen.withValues(alpha: 0.15),
                colorScheme.surface.withValues(alpha: 0.0),
              ],
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
            ),
          ),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8.0),
            child: IconButton(
              icon: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: isDark ? colorScheme.surfaceContainerHighest : Colors.white,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.05),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: const Icon(Icons.sync_rounded, color: _primaryGreen, size: 20),
              ),
              onPressed: () => ref.invalidate(myCarProvider),
              tooltip: 'Refresh',
            ),
          ),
        ],
      ),
      body: async.when(
        loading: () => Center(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: SkeletonBox(
              height: 200,
              borderRadius: BorderRadius.circular(24),
            ),
          ),
        ),
        error: (err, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.warning_rounded, size: 48, color: colorScheme.error),
                const SizedBox(height: 16),
                Text(
                  'Could not load My EV.',
                  style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 24),
                FilledButton.icon(
                  onPressed: () => ref.invalidate(myCarProvider),
                  style: FilledButton.styleFrom(
                    backgroundColor: _primaryGreen,
                    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  ),
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Try Again'),
                ),
              ],
            ),
          ),
        ),
        data: (myCar) {
          _syncLogos(myCar.brandLogos);
          final showForm = !myCar.hasVehicle || _editing;

          return RefreshIndicator(
            color: _primaryGreen,
            backgroundColor: colorScheme.surface,
            onRefresh: () async => ref.invalidate(myCarProvider),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 40),
              physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
              children: [
                if (showForm) ...[
                  _LogoHero(
                    logoUrl: _previewLogoUrl,
                    title: _makeController.text.trim().isEmpty
                        ? 'Your EV'
                        : [
                            _makeController.text.trim(),
                            if (_modelController.text.trim().isNotEmpty)
                              _modelController.text.trim(),
                          ].join(' '),
                  ),
                  const SizedBox(height: 32),
                  _SectionTitle(
                    title: myCar.hasVehicle ? 'Edit Vehicle Details' : 'Add New Vehicle',
                    subtitle: myCar.hasVehicle
                        ? 'Keep your EV information up to date'
                        : 'Unlock diagnostic reports by adding your EV',
                  ),
                  const SizedBox(height: 24),
                  _VehicleForm(
                    formKey: _formKey,
                    makeController: _makeController,
                    modelController: _modelController,
                    yearController: _yearController,
                    logos: _logos,
                    selectedLogoId: _selectedLogoId,
                    onLogoChanged: (id) {
                      setState(() {
                        _selectedLogoId = id;
                        _logoPickedManually = true;
                      });
                    },
                    onModelChanged: () => setState(() {}),
                    saving: _saving,
                    onSave: _saveVehicle,
                    onCancel: myCar.hasVehicle
                        ? () => setState(() {
                              _editing = false;
                              _logoPickedManually = false;
                            })
                        : null,
                  ),
                ] else ...[
                  _VehicleCard(
                    vehicle: myCar.vehicle!,
                    onEdit: () {
                      setState(() {
                        _fillForm(myCar.vehicle);
                        _editing = true;
                      });
                    },
                  ),
                  const SizedBox(height: 32),
                  _SectionTitle(
                    title: 'Diagnostic Reports',
                    subtitle: myCar.latestReport == null
                        ? 'Your vehicle health updates will appear here'
                        : 'Your most recent vehicle health scan',
                  ),
                  const SizedBox(height: 16),
                  if (myCar.latestReport != null)
                    _ReportTile(
                      report: myCar.latestReport!,
                      highlight: true,
                      dateLabel: _formatDate(myCar.latestReport!.diagnoseDate),
                      onOpen: () => _openPdf(myCar.latestReport!.pdfUrl, myCar.latestReport!.title),
                    )
                  else
                    const _EmptyBox(
                      icon: Icons.health_and_safety_outlined,
                      title: 'No reports found',
                      subtitle: 'We will notify you when a new diagnostic report is available.',
                    ),
                  if (myCar.diagnoseHistory.isNotEmpty) ...[
                    const SizedBox(height: 32),
                    const _SectionTitle(
                      title: 'History',
                      subtitle: 'Past diagnostic scans',
                    ),
                    const SizedBox(height: 16),
                    ...myCar.diagnoseHistory.map(
                      (r) => Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: _ReportTile(
                          report: r,
                          highlight: false,
                          dateLabel: _formatDate(r.diagnoseDate),
                          onOpen: () => _openPdf(r.pdfUrl, r.title),
                        ),
                      ),
                    ),
                  ],
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

class _LogoHero extends StatelessWidget {
  const _LogoHero({this.logoUrl, required this.title});

  final String? logoUrl;
  final String title;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final url = imageUrl(logoUrl);

    final heroGradients = isDark
        ? const [Color(0xFF0F2027), Color(0xFF1B5E20), Color(0xFF203A43)]
        : const [Color(0xFF1B5E20), Color(0xFF2E7D32), Color(0xFF388E3C)];

    return Container(
      width: double.infinity,
      height: 180,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: (isDark ? Colors.black : const Color(0xFF2E7D32)).withValues(alpha: 0.25),
            blurRadius: 20,
            offset: const Offset(0, 10),
          ),
        ],
        gradient: LinearGradient(
          colors: heroGradients,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned(
            right: -30,
            top: -30,
            child: Icon(Icons.electric_car_rounded, size: 180, color: Colors.white.withValues(alpha: 0.06)),
          ),
          if (url.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 40),
              child: BrandLogoImage(
                url: url,
                width: 140,
                height: 90,
                fit: BoxFit.contain,
              ),
            )
          else
            const Icon(Icons.directions_car_filled_rounded, size: 72, color: Colors.white70),
          Positioned(
            left: 20,
            right: 20,
            bottom: 16,
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.25),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.white.withValues(alpha: 0.15)),
              ),
              child: Text(
                title,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                  fontSize: 16,
                  letterSpacing: 0.5,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.title, this.subtitle});

  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 4,
              height: 20,
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF4CAF50) : const Color(0xFF2E7D32),
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              title,
              style: theme.textTheme.titleLarge?.copyWith(
                color: theme.colorScheme.onSurface,
                fontWeight: FontWeight.w900,
                letterSpacing: 0.2,
              ),
            ),
          ],
        ),
        if (subtitle != null) ...[
          const SizedBox(height: 6),
          Padding(
            padding: const EdgeInsets.only(left: 12),
            child: Text(
              subtitle!,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                height: 1.4,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _VehicleCard extends StatelessWidget {
  const _VehicleCard({required this.vehicle, required this.onEdit});

  final VehicleInfo vehicle;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final logo = imageUrl(vehicle.logoUrl);

    final cardGradients = isDark
        ? const [Color(0xFF0F2027), Color(0xFF1B5E20), Color(0xFF203A43)]
        : const [Color(0xFF1B5E20), Color(0xFF2E7D32), Color(0xFF388E3C)];

    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: cardGradients,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: (isDark ? Colors.black : const Color(0xFF2E7D32)).withValues(alpha: 0.3),
            blurRadius: 20,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (logo.isNotEmpty)
                Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.15),
                        blurRadius: 8,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  padding: const EdgeInsets.all(8),
                  child: BrandLogoImage(
                    url: logo,
                    width: 48,
                    height: 48,
                    fit: BoxFit.contain,
                  ),
                )
              else
                Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
                  ),
                  child: const Icon(Icons.electric_car_rounded, color: Colors.white, size: 32),
                ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (vehicle.make != null && vehicle.make!.trim().isNotEmpty) ...[
                      Text(
                        vehicle.make!,
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: Colors.white.withValues(alpha: 0.8),
                          fontWeight: FontWeight.w600,
                          letterSpacing: 1.2,
                        ),
                      ),
                      const SizedBox(height: 4),
                    ],
                    Text(
                      vehicle.model?.trim().isNotEmpty == true
                          ? vehicle.model!
                          : vehicle.displayName,
                      style: theme.textTheme.headlineSmall?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w900,
                        height: 1.1,
                      ),
                    ),
                  ],
                ),
              ),
              Material(
                color: Colors.white.withValues(alpha: 0.18),
                shape: const CircleBorder(),
                child: InkWell(
                  onTap: onEdit,
                  customBorder: const CircleBorder(),
                  child: const Padding(
                    padding: EdgeInsets.all(10),
                    child: Icon(Icons.edit_rounded, color: Colors.white, size: 20),
                  ),
                ),
              ),
            ],
          ),
          if (vehicle.year != null && vehicle.year!.isNotEmpty) ...[
            const SizedBox(height: 24),
            Row(
              children: [
                _MetaChip(icon: Icons.calendar_today_rounded, label: 'Model Year', value: vehicle.year!),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: const Color(0xFF00C853).withValues(alpha: 0.2),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.eco_rounded, color: Color(0xFF69F0AE), size: 24),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _MetaChip extends StatelessWidget {
  const _MetaChip({required this.icon, required this.label, required this.value});

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.25),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: Colors.white70, size: 16),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label.toUpperCase(),
                style: const TextStyle(color: Colors.white60, fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 0.5),
              ),
              Text(
                value,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                  fontSize: 15,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _VehicleForm extends StatelessWidget {
  const _VehicleForm({
    required this.formKey,
    required this.makeController,
    required this.modelController,
    required this.yearController,
    required this.logos,
    required this.selectedLogoId,
    required this.onLogoChanged,
    required this.onModelChanged,
    required this.saving,
    required this.onSave,
    this.onCancel,
  });

  final GlobalKey<FormState> formKey;
  final TextEditingController makeController;
  final TextEditingController modelController;
  final TextEditingController yearController;
  final List<BrandLogoModel> logos;
  final int? selectedLogoId;
  final ValueChanged<int?> onLogoChanged;
  final VoidCallback onModelChanged;
  final bool saving;
  final VoidCallback onSave;
  final VoidCallback? onCancel;

  @override
  Widget build(BuildContext context) {
    final yearNow = DateTime.now().year;
    final showLogoDropdown = logos.isNotEmpty;
    final safeLogoId = logos.any((l) => l.id == selectedLogoId) ? selectedLogoId : null;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Form(
      key: formKey,
      child: Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: isDark
              ? theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.5)
              : Colors.white,
          borderRadius: BorderRadius.circular(24),
          boxShadow: [
            if (!isDark)
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.04),
                blurRadius: 20,
                offset: const Offset(0, 10),
              ),
          ],
          border: Border.all(
            color: isDark
                ? Colors.white.withValues(alpha: 0.1)
                : theme.dividerColor.withValues(alpha: 0.3),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextFormField(
              controller: makeController,
              decoration: AuthUiCommon.inputDecoration(
                context,
                labelText: 'Brand',
                hintText: 'e.g. BYD, Tesla',
              ).copyWith(
                prefixIcon: const Icon(Icons.branding_watermark_rounded),
              ),
              textCapitalization: TextCapitalization.words,
              validator: (v) => (v == null || v.trim().isEmpty) ? 'Brand is required' : null,
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: modelController,
              decoration: AuthUiCommon.inputDecoration(
                context,
                labelText: 'Model',
                hintText: 'e.g. Atto 3',
              ).copyWith(
                prefixIcon: const Icon(Icons.directions_car_rounded),
              ),
              textCapitalization: TextCapitalization.words,
              onChanged: (_) => onModelChanged(),
              validator: (v) => (v == null || v.trim().isEmpty) ? 'Model is required' : null,
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: yearController,
              decoration: AuthUiCommon.inputDecoration(
                context,
                labelText: 'Year',
                hintText: '$yearNow',
              ).copyWith(
                prefixIcon: const Icon(Icons.calendar_today_rounded),
              ),
              keyboardType: TextInputType.number,
              validator: (v) {
                if (v == null || v.trim().isEmpty) return null;
                final y = int.tryParse(v.trim());
                if (y == null || y < 1990 || y > yearNow + 1) {
                  return 'Enter a valid year';
                }
                return null;
              },
            ),
            if (showLogoDropdown) ...[
              const SizedBox(height: 16),
              DropdownButtonFormField<int?>(
                initialValue: safeLogoId,
                isExpanded: true,
                dropdownColor: isDark ? theme.colorScheme.surfaceContainerHigh : Colors.white,
                decoration: AuthUiCommon.inputDecoration(
                  context,
                  labelText: 'Brand logo (optional)',
                ).copyWith(
                  prefixIcon: const Icon(Icons.image_rounded),
                ),
                items: [
                  const DropdownMenuItem<int?>(
                    value: null,
                    child: Text('No logo'),
                  ),
                  ...logos.map(
                    (l) => DropdownMenuItem<int?>(
                      value: l.id,
                      child: Row(
                        children: [
                          if (l.logoUrl != null && l.logoUrl!.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(right: 12),
                              child: BrandLogoImage(
                                url: imageUrl(l.logoUrl),
                                width: 24,
                                height: 24,
                                fit: BoxFit.contain,
                              ),
                            ),
                          Expanded(
                            child: Text(
                              l.name,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontWeight: FontWeight.w600),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                onChanged: onLogoChanged,
              ),
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.only(left: 4),
                child: Text(
                  safeLogoId == null
                      ? 'No matching logo — you can choose one or save without a logo.'
                      : 'Logo selected. Change Brand to auto-match, or pick another.',
                  style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        height: 1.3,
                      ),
                ),
              ),
            ],
            const SizedBox(height: 32),
            SizedBox(
              width: double.infinity,
              height: 52,
              child: FilledButton(
                onPressed: saving ? null : onSave,
                style: FilledButton.styleFrom(
                  backgroundColor: isDark ? const Color(0xFF4CAF50) : const Color(0xFF2E7D32),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  elevation: 0,
                ),
                child: saving
                    ? const SizedBox(
                        height: 24,
                        width: 24,
                        child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white),
                      )
                    : const Text(
                        'Save Vehicle Profile',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, letterSpacing: 0.5),
                      ),
              ),
            ),
            if (onCancel != null) ...[
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                height: 52,
                child: TextButton(
                  onPressed: saving ? null : onCancel,
                  style: TextButton.styleFrom(
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  ),
                  child: Text(
                    'Cancel',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: theme.colorScheme.onSurfaceVariant),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ReportTile extends StatelessWidget {
  const _ReportTile({
    required this.report,
    required this.highlight,
    required this.dateLabel,
    required this.onOpen,
  });

  final DiagnoseReportModel report;
  final bool highlight;
  final String dateLabel;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Container(
      decoration: BoxDecoration(
        color: highlight
            ? (isDark ? const Color(0xFF1B5E20).withValues(alpha: 0.25) : const Color(0xFFE8F5E9))
            : (isDark ? theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.45) : Colors.white),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: highlight
              ? (isDark ? const Color(0xFF4CAF50).withValues(alpha: 0.5) : const Color(0xFF2E7D32).withValues(alpha: 0.4))
              : (isDark ? Colors.white.withValues(alpha: 0.08) : theme.dividerColor.withValues(alpha: 0.3)),
          width: highlight ? 1.5 : 1,
        ),
        boxShadow: [
          if (!isDark)
            BoxShadow(
              color: highlight ? const Color(0xFF2E7D32).withValues(alpha: 0.1) : Colors.black.withValues(alpha: 0.03),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onOpen,
          borderRadius: BorderRadius.circular(20),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: highlight
                          ? [const Color(0xFF4CAF50), const Color(0xFF2E7D32)]
                          : [Colors.redAccent.shade100, Colors.redAccent.shade700],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(14),
                    boxShadow: [
                      BoxShadow(
                        color: (highlight ? const Color(0xFF4CAF50) : Colors.redAccent).withValues(alpha: 0.3),
                        blurRadius: 8,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: Icon(
                    highlight ? Icons.verified_user_rounded : Icons.picture_as_pdf_rounded,
                    color: Colors.white,
                    size: 24,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        report.title?.isNotEmpty == true ? report.title! : 'Diagnostic Scan Report',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: highlight
                              ? (isDark ? const Color(0xFF81C784) : const Color(0xFF1B5E20))
                              : theme.colorScheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Icon(Icons.access_time_rounded, size: 14, color: theme.colorScheme.onSurfaceVariant),
                          const SizedBox(width: 4),
                          Text(
                            dateLabel.isNotEmpty ? dateLabel : 'Unknown Date',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                      if (report.notes != null && report.notes!.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text(
                          report.notes!,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            height: 1.3,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: isDark ? theme.colorScheme.surfaceContainerHigh : theme.colorScheme.surface,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.arrow_forward_ios_rounded,
                    size: 14,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _EmptyBox extends StatelessWidget {
  const _EmptyBox({required this.icon, required this.title, required this.subtitle});

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 24),
      decoration: BoxDecoration(
        color: isDark
            ? theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.3)
            : const Color(0xFFF8F9FA),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark ? Colors.white.withValues(alpha: 0.08) : theme.dividerColor.withValues(alpha: 0.4),
          style: BorderStyle.solid,
        ),
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: isDark ? theme.colorScheme.surfaceContainerHigh : theme.colorScheme.surface,
              shape: BoxShape.circle,
              boxShadow: [
                if (!isDark)
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.05),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
              ],
            ),
            child: Icon(icon, size: 40, color: isDark ? const Color(0xFF81C784) : const Color(0xFF2E7D32)),
          ),
          const SizedBox(height: 16),
          Text(
            title,
            style: theme.textTheme.titleMedium?.copyWith(
              color: theme.colorScheme.onSurface,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }
}

class _InAppReportViewerScreen extends StatefulWidget {
  final String url;
  final String title;

  const _InAppReportViewerScreen({
    required this.url,
    required this.title,
  });

  @override
  State<_InAppReportViewerScreen> createState() => _InAppReportViewerScreenState();
}

class _InAppReportViewerScreenState extends State<_InAppReportViewerScreen> {
  final PdfViewerController _pdfViewerController = PdfViewerController();
  bool _isLoading = true;
  bool _hasError = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              widget.title,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
            Text(
              'EVtopia In-App Document Viewer',
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.7),
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.zoom_in_rounded),
            tooltip: 'Zoom In',
            onPressed: () => _pdfViewerController.zoomLevel = (_pdfViewerController.zoomLevel + 0.25).clamp(1.0, 3.0),
          ),
          IconButton(
            icon: const Icon(Icons.zoom_out_rounded),
            tooltip: 'Zoom Out',
            onPressed: () => _pdfViewerController.zoomLevel = (_pdfViewerController.zoomLevel - 0.25).clamp(1.0, 3.0),
          ),
          IconButton(
            icon: const Icon(Icons.open_in_browser_rounded),
            tooltip: 'Open in Browser',
            onPressed: () async {
              final uri = Uri.tryParse(widget.url);
              if (uri != null && await canLaunchUrl(uri)) {
                await launchUrl(uri, mode: LaunchMode.externalApplication);
              }
            },
          ),
        ],
      ),
      body: Stack(
        children: [
          SfPdfViewer.network(
            widget.url,
            controller: _pdfViewerController,
            onDocumentLoaded: (_) {
              if (mounted) setState(() => _isLoading = false);
            },
            onDocumentLoadFailed: (_) {
              if (mounted) {
                setState(() {
                  _isLoading = false;
                  _hasError = true;
                });
              }
            },
          ),
          if (_isLoading)
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(
                    color: isDark ? const Color(0xFF81C784) : const Color(0xFF2E7D32),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Loading Diagnostic Report...',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          if (_hasError)
            Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.picture_as_pdf_outlined,
                      size: 64,
                      color: theme.colorScheme.error,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Could not render PDF in-app',
                      style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Tap below to open the report using your device browser or PDF viewer.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                    ),
                    const SizedBox(height: 20),
                    FilledButton.icon(
                      onPressed: () async {
                        final uri = Uri.tryParse(widget.url);
                        if (uri != null && await canLaunchUrl(uri)) {
                          await launchUrl(uri, mode: LaunchMode.externalApplication);
                        }
                      },
                      icon: const Icon(Icons.open_in_new_rounded),
                      label: const Text('Open External Browser'),
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF2E7D32),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

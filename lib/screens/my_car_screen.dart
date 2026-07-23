import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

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

  Future<void> _openPdf(String? url) async {
    if (url == null || url.trim().isEmpty) return;
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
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

    return Scaffold(
      backgroundColor: colorScheme.surface,
      appBar: AppBar(
        title: const Text('My Car'),
        backgroundColor: _primaryGreen,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_outlined),
            onPressed: () => ref.invalidate(myCarProvider),
            tooltip: 'Refresh',
          ),
        ],
      ),
      body: async.when(
        loading: () => Center(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: SkeletonBox(
              height: 180,
              borderRadius: BorderRadius.circular(16),
            ),
          ),
        ),
        error: (err, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Could not load My Car.',
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: () => ref.invalidate(myCarProvider),
                  style: AuthUiCommon.primaryButtonStyle(),
                  child: const Text('Retry'),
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
            onRefresh: () async => ref.invalidate(myCarProvider),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 40),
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
                  const SizedBox(height: 20),
                  _SectionTitle(
                    title: myCar.hasVehicle ? 'Edit My EV' : 'Add My EV',
                    subtitle: myCar.hasVehicle
                        ? 'Update your electric vehicle details'
                        : 'Add your EV first to receive diagnose reports',
                  ),
                  const SizedBox(height: 16),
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
                  const SizedBox(height: 28),
                  _SectionTitle(
                    title: 'Diagnose Report',
                    subtitle: myCar.latestReport == null
                        ? 'No report yet — you’ll be notified when one is added'
                        : 'Latest report from Evtopia',
                  ),
                  const SizedBox(height: 12),
                  if (myCar.latestReport != null)
                    _ReportTile(
                      report: myCar.latestReport!,
                      highlight: true,
                      dateLabel: _formatDate(myCar.latestReport!.diagnoseDate),
                      onOpen: () => _openPdf(myCar.latestReport!.pdfUrl),
                    )
                  else
                    const _EmptyBox(
                      icon: Icons.description_outlined,
                      text: 'No diagnose report yet',
                    ),
                  if (myCar.diagnoseHistory.isNotEmpty) ...[
                    const SizedBox(height: 28),
                    const _SectionTitle(
                      title: 'Diagnose History',
                      subtitle: 'Previous diagnose reports',
                    ),
                    const SizedBox(height: 12),
                    ...myCar.diagnoseHistory.map(
                      (r) => Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: _ReportTile(
                          report: r,
                          highlight: false,
                          dateLabel: _formatDate(r.diagnoseDate),
                          onOpen: () => _openPdf(r.pdfUrl),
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
    final url = imageUrl(logoUrl);
    return Container(
      width: double.infinity,
      height: 160,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: const LinearGradient(
          colors: [Color(0xFF1B5E20), Color(0xFF2E7D32)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          if (url.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 40),
              child: BrandLogoImage(
                url: url,
                width: 160,
                height: 100,
                fit: BoxFit.contain,
              ),
            )
          else
            const Icon(Icons.electric_car_rounded, size: 64, color: Colors.white54),
          Positioned(
            left: 16,
            right: 16,
            bottom: 12,
            child: Text(
              title,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w800,
                fontSize: 16,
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
        if (subtitle != null) ...[
          const SizedBox(height: 4),
          Text(
            subtitle!,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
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
    final logo = imageUrl(vehicle.logoUrl);
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF1B5E20), Color(0xFF2E7D32)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (logo.isNotEmpty)
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    width: 56,
                    height: 56,
                    color: Colors.white,
                    padding: const EdgeInsets.all(6),
                    child: BrandLogoImage(
                      url: logo,
                      width: 44,
                      height: 44,
                      fit: BoxFit.contain,
                    ),
                  ),
                )
              else
                const Icon(Icons.electric_car_rounded, color: Colors.white, size: 28),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  vehicle.displayName,
                  style: theme.textTheme.titleLarge?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              IconButton(
                onPressed: onEdit,
                icon: const Icon(Icons.edit_outlined, color: Colors.white),
                tooltip: 'Edit EV',
              ),
            ],
          ),
          if (vehicle.year != null && vehicle.year!.isNotEmpty) ...[
            const SizedBox(height: 16),
            _MetaChip(label: 'Year', value: vehicle.year!),
          ],
        ],
      ),
    );
  }
}

class _MetaChip extends StatelessWidget {
  const _MetaChip({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(color: Colors.white70, fontSize: 11),
          ),
          Text(
            value,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w700,
              fontSize: 14,
            ),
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
    // Avoid Dropdown assert when selected id is not yet in items
    final safeLogoId =
        logos.any((l) => l.id == selectedLogoId) ? selectedLogoId : null;

    return Form(
      key: formKey,
      child: Column(
        children: [
          TextFormField(
            controller: makeController,
            decoration: AuthUiCommon.inputDecoration(
              context,
              labelText: 'Brand',
              hintText: 'e.g. BYD, Tesla',
            ),
            textCapitalization: TextCapitalization.words,
            validator: (v) =>
                (v == null || v.trim().isEmpty) ? 'Brand is required' : null,
          ),
          const SizedBox(height: 14),
          TextFormField(
            controller: modelController,
            decoration: AuthUiCommon.inputDecoration(
              context,
              labelText: 'Model',
              hintText: 'e.g. Atto 3',
            ),
            textCapitalization: TextCapitalization.words,
            onChanged: (_) => onModelChanged(),
            validator: (v) =>
                (v == null || v.trim().isEmpty) ? 'Model is required' : null,
          ),
          const SizedBox(height: 14),
          TextFormField(
            controller: yearController,
            decoration: AuthUiCommon.inputDecoration(
              context,
              labelText: 'Year',
              hintText: '$yearNow',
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
            const SizedBox(height: 14),
            DropdownButtonFormField<int?>(
              value: safeLogoId,
              isExpanded: true,
              decoration: AuthUiCommon.inputDecoration(
                context,
                labelText: 'Brand logo (optional)',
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
                            padding: const EdgeInsets.only(right: 10),
                            child: BrandLogoImage(
                              url: imageUrl(l.logoUrl),
                              width: 28,
                              height: 28,
                              fit: BoxFit.contain,
                            ),
                          ),
                        Expanded(
                          child: Text(
                            l.name,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
              onChanged: onLogoChanged,
            ),
            const SizedBox(height: 6),
            Text(
              safeLogoId == null
                  ? 'No matching logo — you can choose one or save without a logo.'
                  : 'Logo selected. Change Brand to auto-match, or pick another.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
            ),
          ],
          const SizedBox(height: 22),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: saving ? null : onSave,
              style: AuthUiCommon.primaryButtonStyle(),
              child: saving
                  ? const SizedBox(
                      height: 22,
                      width: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Text('Save My EV'),
            ),
          ),
          if (onCancel != null) ...[
            const SizedBox(height: 10),
            TextButton(
              onPressed: saving ? null : onCancel,
              child: const Text('Cancel'),
            ),
          ],
        ],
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
    return Material(
      color: highlight
          ? const Color(0xFF2E7D32).withValues(alpha: 0.08)
          : theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.45),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onOpen,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.redAccent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.picture_as_pdf_rounded,
                  color: Colors.redAccent,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      report.title?.isNotEmpty == true
                          ? report.title!
                          : 'Diagnose Report',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (dateLabel.isNotEmpty)
                      Text(
                        dateLabel,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    if (report.notes != null && report.notes!.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          report.notes!,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                  ],
                ),
              ),
              const Icon(Icons.open_in_new_rounded, size: 18),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyBox extends StatelessWidget {
  const _EmptyBox({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: theme.dividerColor.withValues(alpha: 0.4)),
      ),
      child: Column(
        children: [
          Icon(icon, size: 36, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(height: 8),
          Text(
            text,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

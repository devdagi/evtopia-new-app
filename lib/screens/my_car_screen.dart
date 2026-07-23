import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/my_car_model.dart';
import '../models/user_model.dart';
import '../providers/auth_provider.dart';
import '../providers/my_car_provider.dart';
import '../widgets/auth_ui_common.dart';
import '../widgets/skeleton_loader.dart';

/// Profile → My Car: add/edit EV, latest diagnose report, diagnose history.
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

  @override
  void initState() {
    super.initState();
    _makeController = TextEditingController();
    _modelController = TextEditingController();
    _yearController = TextEditingController();
  }

  @override
  void dispose() {
    _makeController.dispose();
    _modelController.dispose();
    _yearController.dispose();
    super.dispose();
  }

  void _fillForm(VehicleInfo? vehicle) {
    _makeController.text = vehicle?.make ?? '';
    _modelController.text = vehicle?.model ?? '';
    _yearController.text = vehicle?.year ?? '';
  }

  Future<void> _saveVehicle() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      final vehicle = await ref.read(myCarServiceProvider).saveVehicle(
            make: _makeController.text.trim(),
            model: _modelController.text.trim(),
            year: _yearController.text.trim(),
          );

      // Keep auth user.vehicle in sync for profile display.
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
          final showForm = !myCar.hasVehicle || _editing;

          return RefreshIndicator(
            color: _primaryGreen,
            onRefresh: () async => ref.invalidate(myCarProvider),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 40),
              children: [
                if (showForm) ...[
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
                    saving: _saving,
                    onSave: _saveVehicle,
                    onCancel: myCar.hasVehicle
                        ? () => setState(() => _editing = false)
                        : null,
                  ),
                ] else ...[
                  _VehicleCard(
                    vehicle: myCar.vehicle!,
                    onEdit: () {
                      _fillForm(myCar.vehicle);
                      setState(() => _editing = true);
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
                    _EmptyBox(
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
              const Icon(Icons.electric_car_rounded, color: Colors.white, size: 28),
              const SizedBox(width: 10),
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
          const SizedBox(height: 16),
          Wrap(
            spacing: 16,
            runSpacing: 8,
            children: [
              if (vehicle.year != null && vehicle.year!.isNotEmpty)
                _MetaChip(label: 'Year', value: vehicle.year!),
            ],
          ),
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
    required this.saving,
    required this.onSave,
    this.onCancel,
  });

  final GlobalKey<FormState> formKey;
  final TextEditingController makeController;
  final TextEditingController modelController;
  final TextEditingController yearController;
  final bool saving;
  final VoidCallback onSave;
  final VoidCallback? onCancel;

  @override
  Widget build(BuildContext context) {
    final yearNow = DateTime.now().year;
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
            TextButton(onPressed: saving ? null : onCancel, child: const Text('Cancel')),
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

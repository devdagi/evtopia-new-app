import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:syncfusion_flutter_pdfviewer/pdfviewer.dart';

import '../models/my_car_model.dart';
import '../models/user_model.dart';
import '../providers/auth_provider.dart';
import '../providers/my_car_provider.dart';
import '../utils/force_refresh.dart';
import '../utils/image_url.dart';
import '../utils/safe_url.dart';
import '../widgets/brand_logo_image.dart';
import '../widgets/skeleton_loader.dart';
import 'our_service_screen.dart';
import 'service_request_sheet.dart';
import 'service_requests_status_screen.dart';

// ─────────────────────────── Design System Tokens ───────────────────────────
const _kGreen900 = Color(0xFF0D2313);
const _kGreen700 = Color(0xFF1B5E20);
const _kGreen500 = Color(0xFF2E7D32);
const _kGreen300 = Color(0xFF4ADE80);
const _kGreenAccent = Color(0xFF00E676);
const _kDarkBackground = Color(0xFF0B1015);
const _kDarkSurface = Color(0xFF131920);

/// Upgrade My EV Page: Digital Twin Header, EV Quick Action Dock, Service Health Tracker,
/// Diagnostic Scan Center, Real-time Visual Form & PDF Report Inspector.
class MyCarScreen extends ConsumerStatefulWidget {
  const MyCarScreen({super.key});

  @override
  ConsumerState<MyCarScreen> createState() => _MyCarScreenState();
}

class _MyCarScreenState extends ConsumerState<MyCarScreen>
    with SingleTickerProviderStateMixin {
  bool _editing = false;
  bool _saving = false;
  int _selectedVehicleIndex = 0;
  final _formKey = GlobalKey<FormState>();
  final _reportsKey = GlobalKey();
  final ScrollController _scrollController = ScrollController();

  late final TextEditingController _makeController;
  late final TextEditingController _modelController;
  late final TextEditingController _yearController;

  int? _selectedLogoId;
  bool _logoPickedManually = false;
  List<BrandLogoModel> _logos = const [];

  late final AnimationController _pulseController;

  @override
  void initState() {
    super.initState();
    _makeController = TextEditingController();
    _modelController = TextEditingController();
    _yearController = TextEditingController();
    _makeController.addListener(_onBrandChanged);

    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _pulseController.dispose();
    _makeController.removeListener(_onBrandChanged);
    _makeController.dispose();
    _modelController.dispose();
    _yearController.dispose();
    _scrollController.dispose();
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
    if (_logoPickedManually) _logoPickedManually = false;
    _autoMatchBrandLogo();
    if (mounted) setState(() {});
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
    if (newId != _selectedLogoId) setState(() => _selectedLogoId = newId);
  }

  void _fillForm(VehicleInfo? vehicle) {
    _makeController.removeListener(_onBrandChanged);
    _makeController.text = vehicle?.make ?? '';
    _modelController.text = vehicle?.model ?? '';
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

  Future<void> _saveVehicle(List<VehicleInfo> vehicles) async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      final currentVehicleId = (_selectedVehicleIndex >= 0 && _selectedVehicleIndex < vehicles.length)
          ? vehicles[_selectedVehicleIndex].id
          : null;

      final vehicle = await ref.read(myCarServiceProvider).saveVehicle(
            vehicleId: currentVehicleId,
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
          _selectedVehicleIndex = 0;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Row(
              children: [
                Icon(Icons.check_circle_rounded, color: Colors.white, size: 20),
                SizedBox(width: 12),
                Text('EV saved to garage successfully',
                    style: TextStyle(fontWeight: FontWeight.w600)),
              ],
            ),
            backgroundColor: _kGreen700,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16)),
            margin: const EdgeInsets.all(16),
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
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16)),
            margin: const EdgeInsets.all(16),
          ),
        );
      }
    }
  }

  Future<void> _deleteVehicle(int vehicleId) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remove EV from Garage'),
        content: const Text('Are you sure you want to remove this vehicle from your EVTOPIA garage?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Remove'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      await ref.read(myCarServiceProvider).deleteVehicle(vehicleId);
      ref.invalidate(myCarProvider);
      if (mounted) {
        setState(() {
          _selectedVehicleIndex = 0;
          _editing = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Vehicle removed from garage'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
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
        SnackBar(
          content: const Text('Report PDF document is unavailable.'),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16)),
          margin: const EdgeInsets.all(16),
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

  void _scrollToReports() {
    if (_reportsKey.currentContext != null) {
      Scrollable.ensureVisible(
        _reportsKey.currentContext!,
        duration: const Duration(milliseconds: 500),
        curve: Curves.easeInOutCubic,
      );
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

  int? _daysUntilService(String? serviceDate) {
    if (serviceDate == null || serviceDate.isEmpty) return null;
    final dt = DateTime.tryParse(serviceDate);
    if (dt == null) return null;
    return dt.difference(DateTime.now()).inDays;
  }

  void _openTransferSheet(List<VehicleInfo> vehicles, VehicleInfo? activeVehicle) {
    if (vehicles.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No vehicles available to transfer.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _TransferEVSheet(
        vehicles: vehicles,
        initialVehicle: activeVehicle ?? vehicles.first,
      ),
    );
  }

  Future<void> _handleTransferResponse(int transferId, String action) async {
    try {
      final success = await ref.read(myCarServiceProvider).respondTransferRequest(
            transferId: transferId,
            action: action,
          );
      ref.invalidate(myCarProvider);
      if (mounted && success) {
        final message = action == 'accept'
            ? 'EV Transfer Accepted! Vehicle & scan history added to your garage.'
            : 'EV Transfer Request declined.';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                Icon(
                  action == 'accept' ? Icons.check_circle_rounded : Icons.info_outline_rounded,
                  color: Colors.white,
                  size: 20,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    message,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
            backgroundColor: action == 'accept' ? _kGreen700 : Colors.red.shade700,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            margin: const EdgeInsets.all(16),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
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

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(myCarProvider);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: isDark ? _kDarkBackground : colorScheme.surface,
      extendBodyBehindAppBar: true,
      appBar: _MyEVAppBar(
        isDark: isDark,
        colorScheme: colorScheme,
        onAddEV: () {
          setState(() {
            _selectedVehicleIndex = -1;
            _editing = true;
            _logoPickedManually = false;
            _fillForm(null);
          });
        },
        onTransferEV: () {
          final myCarData = async.asData?.value;
          if (myCarData != null) {
            final vehicles = myCarData.vehicles;
            VehicleInfo? activeVehicle;
            if (_selectedVehicleIndex >= 0 && _selectedVehicleIndex < vehicles.length) {
              activeVehicle = vehicles[_selectedVehicleIndex];
            } else if (vehicles.isNotEmpty) {
              activeVehicle = vehicles.first;
            }
            _openTransferSheet(vehicles, activeVehicle);
          }
        },
        onRefresh: () async {
          await ForceRefresh.clearImageCaches();
          ref.invalidate(myCarProvider);
        },
      ),
      body: async.when(
        loading: () => _buildSkeleton(context, isDark),
        error: (err, _) => _buildError(context, theme, colorScheme, err),
        data: (myCar) {
          _syncLogos(myCar.brandLogos);
          final vehicles = myCar.vehicles;
          VehicleInfo? activeVehicle;
          if (_selectedVehicleIndex == -1) {
            activeVehicle = null;
          } else if (_selectedVehicleIndex >= 0 &&
              _selectedVehicleIndex < vehicles.length) {
            activeVehicle = vehicles[_selectedVehicleIndex];
          } else if (vehicles.isNotEmpty) {
            activeVehicle = vehicles.first;
          } else {
            activeVehicle = myCar.vehicle;
          }

          final showForm = activeVehicle == null || _editing;

          // Filter reports specifically for the active vehicle
          final activeVehicleId = activeVehicle?.id;
          final vehicleReports = myCar.diagnoseHistory.where((r) {
            if (r.customerVehicleId != null) {
              return r.customerVehicleId == activeVehicleId;
            }
            return true;
          }).toList();

          final DiagnoseReportModel? activeLatestReport =
              vehicleReports.isNotEmpty ? vehicleReports.first : null;
          final List<DiagnoseReportModel> activeHistory =
              vehicleReports.length > 1 ? vehicleReports.sublist(1) : const [];

          return RefreshIndicator(
            color: _kGreen300,
            backgroundColor: isDark ? _kDarkSurface : colorScheme.surface,
            onRefresh: () async {
              await ForceRefresh.clearImageCaches();
              ref.invalidate(myCarProvider);
              await ref.read(myCarProvider.future);
            },
            child: CustomScrollView(
              controller: _scrollController,
              physics: const AlwaysScrollableScrollPhysics(
                  parent: BouncingScrollPhysics()),
              slivers: [
                const SliverToBoxAdapter(child: SizedBox(height: 105)),

                if (myCar.pendingTransfer != null) ...[
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                      child: _PendingTransferHeroCard(
                        pendingTransfer: myCar.pendingTransfer!,
                        isDark: isDark,
                        onAccept: () => _handleTransferResponse(myCar.pendingTransfer!.id, 'accept'),
                        onDecline: () => _handleTransferResponse(myCar.pendingTransfer!.id, 'decline'),
                      ),
                    ),
                  ),
                ],

                if (myCar.hasVehicle || vehicles.isNotEmpty) ...[
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: _GarageVehicleSelectorBar(
                        vehicles: vehicles,
                        selectedIndex: _selectedVehicleIndex,
                        onSelectVehicle: (idx) {
                          setState(() {
                            _selectedVehicleIndex = idx;
                            _editing = false;
                            _logoPickedManually = false;
                            if (idx >= 0 && idx < vehicles.length) {
                              _fillForm(vehicles[idx]);
                            }
                          });
                        },
                        onAddVehicle: () {
                          setState(() {
                            _selectedVehicleIndex = -1;
                            _editing = true;
                            _logoPickedManually = false;
                            _fillForm(null);
                          });
                        },
                        isDark: isDark,
                      ),
                    ),
                  ),
                  const SliverToBoxAdapter(child: SizedBox(height: 16)),
                ],

                if (showForm) ...[
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _LiveVehiclePreviewCanvas(
                            logoUrl: _previewLogoUrl,
                            make: _makeController.text.trim(),
                            model: _modelController.text.trim(),
                            year: _yearController.text.trim(),
                            pulseController: _pulseController,
                            isDark: isDark,
                          ),
                          const SizedBox(height: 28),
                          _SectionHeader(
                            icon: myCar.hasVehicle
                                ? Icons.edit_note_rounded
                                : Icons.directions_car_rounded,
                            title: _selectedVehicleIndex == -1
                                ? 'Register Additional EV'
                                : (myCar.hasVehicle
                                    ? 'Update EV Specification'
                                    : 'Register Your EV'),
                            subtitle: myCar.hasVehicle
                                ? 'Keep your EV details synced for accurate diagnostics'
                                : 'Add your electric vehicle to unlock diagnostic reports',
                            isDark: isDark,
                          ),
                          const SizedBox(height: 18),
                          _EVRegistrationFormCard(
                            formKey: _formKey,
                            makeController: _makeController,
                            modelController: _modelController,
                            yearController: _yearController,
                            logos: _logos,
                            selectedLogoId: _selectedLogoId,
                            onLogoChanged: (id) => setState(() {
                              _selectedLogoId = id;
                              _logoPickedManually = true;
                            }),
                            onModelChanged: () => setState(() {}),
                            saving: _saving,
                            onSave: () => _saveVehicle(vehicles),
                            onCancel: myCar.hasVehicle
                                ? () => setState(() {
                                      _editing = false;
                                      _logoPickedManually = false;
                                      _selectedVehicleIndex = 0;
                                    })
                                : null,
                            isDark: isDark,
                          ),
                        ],
                      ),
                    ),
                  ),
                ] else ...[
                  // ── EV Digital Twin Hero Card ──
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: _EVGarageHeaderCard(
                        vehicle: activeVehicle,
                        pulseController: _pulseController,
                        daysUntilService:
                            _daysUntilService(activeVehicle.serviceDate),
                        onEdit: () => setState(() {
                          _fillForm(activeVehicle);
                          _editing = true;
                        }),
                        onDelete: (vehicles.length > 1 &&
                                activeVehicle.id != null)
                            ? () => _deleteVehicle(activeVehicle!.id!)
                            : null,
                        isDark: isDark,
                      ),
                    ),
                  ),

                  // ── Quick Actions Dock ──
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
                      child: _EVQuickActionsDock(
                        isDark: isDark,
                        onBookService: () => ServiceRequestSheet.show(
                          context,
                          carModel: myCar.vehicle?.displayName,
                        ),
                        onOpenDiagnostics: _scrollToReports,
                        onOpenServices: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) => const OurServiceScreen()),
                        ),
                        onOpenStatus: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) =>
                                  const ServiceRequestsStatusScreen()),
                        ),
                      ),
                    ),
                  ),

                  // ── Smart Service Health Hub ──
                  if (myCar.vehicle?.serviceDate != null)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
                        child: _EVHealthTrackerCard(
                          serviceDate: myCar.vehicle!.serviceDate!,
                          isDark: isDark,
                          onBookService: () => ServiceRequestSheet.show(
                            context,
                            carModel: myCar.vehicle?.displayName,
                          ),
                        ),
                      ),
                    ),

                  // ── Diagnostic Scan Center Section ──
                  SliverToBoxAdapter(
                    key: _reportsKey,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 32, 20, 0),
                      child: _SectionHeader(
                        icon: Icons.health_and_safety_rounded,
                        title: 'Diagnostic Scan Reports',
                        subtitle: activeLatestReport == null
                            ? 'Vehicle health updates and PDF reports appear here'
                            : 'Official EV health & battery diagnostic scans',
                        isDark: isDark,
                      ),
                    ),
                  ),

                  // ── Featured Latest Scan Report ──
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                      child: activeLatestReport != null
                          ? _LatestReportCard(
                              report: activeLatestReport,
                              dateLabel:
                                  _formatDate(activeLatestReport.diagnoseDate),
                              onOpen: () => _openPdf(
                                activeLatestReport.pdfUrl,
                                activeLatestReport.title,
                              ),
                              onShare: () => _openTransferSheet(vehicles, activeVehicle),
                              isDark: isDark,
                            )
                          : _EmptyState(
                              icon: Icons.health_and_safety_outlined,
                              title: 'No Diagnostic Scans Yet',
                              subtitle:
                                  'Schedule an EV service check-up to receive full diagnostic health reports.',
                              isDark: isDark,
                              onAction: () => ServiceRequestSheet.show(
                                context,
                                carModel: myCar.vehicle?.displayName,
                              ),
                            ),
                    ),
                  ),

                  // ── Scan History Timeline ──
                  if (activeHistory.isNotEmpty) ...[
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(20, 30, 20, 0),
                        child: _SectionHeader(
                          icon: Icons.history_toggle_off_rounded,
                          title: 'Scan History',
                          subtitle: 'Previous diagnostic PDF reports',
                          isDark: isDark,
                        ),
                      ),
                    ),
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
                      sliver: SliverList.separated(
                        itemCount: activeHistory.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 10),
                        itemBuilder: (_, i) {
                          final r = activeHistory[i];
                          return _HistoryReportTile(
                            report: r,
                            index: i,
                            dateLabel: _formatDate(r.diagnoseDate),
                            onOpen: () => _openPdf(r.pdfUrl, r.title),
                            onShare: () => _openTransferSheet(vehicles, activeVehicle),
                            isDark: isDark,
                          )
                              .animate(delay: Duration(milliseconds: 50 * i))
                              .fadeIn(duration: 350.ms)
                              .slideY(begin: 0.1, curve: Curves.easeOut);
                        },
                      ),
                    ),
                  ],
                ],

                const SliverToBoxAdapter(child: SizedBox(height: 60)),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildSkeleton(BuildContext context, bool isDark) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 120, 20, 40),
      children: [
        SkeletonBox(height: 230, borderRadius: BorderRadius.circular(28)),
        const SizedBox(height: 20),
        SkeletonBox(height: 110, borderRadius: BorderRadius.circular(20)),
        const SizedBox(height: 20),
        SkeletonBox(height: 160, borderRadius: BorderRadius.circular(20)),
      ],
    );
  }

  Widget _buildError(
      BuildContext context, ThemeData theme, ColorScheme colorScheme, Object err) {
    final isLockedOut = err.toString().contains('ACCOUNT_LOCKED');

    if (isLockedOut) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: Colors.red.shade900.withValues(alpha: 0.25),
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.red.shade400, width: 2),
                ),
                child: const Icon(Icons.gpp_bad_rounded, size: 54, color: Colors.redAccent),
              ),
              const SizedBox(height: 24),
              Text(
                'ACCOUNT ACCESS SUSPENDED',
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.2,
                  color: Colors.redAccent,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Your account has been temporarily locked out due to security violations (excessive failed lookup requests).\n\nAccess to your EV Garage is blocked for 1 hour for your safety.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 28),
              FilledButton.icon(
                onPressed: () async {
                  await ForceRefresh.clearImageCaches();
                  ref.invalidate(myCarProvider);
                },
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.red.shade800,
                  padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                ),
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Check Lock Status', style: TextStyle(fontWeight: FontWeight.bold)),
              ),
            ],
          ),
        ),
      );
    }

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: colorScheme.errorContainer.withValues(alpha: 0.3),
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.cloud_off_rounded,
                  size: 48, color: colorScheme.error),
            ),
            const SizedBox(height: 20),
            Text(
              'Could not load My EV',
              style: theme.textTheme.titleLarge
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            Text(
              'Check your internet connection and try again.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                  color: colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: 28),
            FilledButton.icon(
              onPressed: () async {
                await ForceRefresh.clearImageCaches();
                ref.invalidate(myCarProvider);
              },
              style: FilledButton.styleFrom(
                backgroundColor: _kGreen700,
                padding: const EdgeInsets.symmetric(
                    horizontal: 32, vertical: 14),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16)),
              ),
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Try Again',
                  style: TextStyle(fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────── Glassmorphic AppBar ───────────────────────────

class _MyEVAppBar extends StatelessWidget implements PreferredSizeWidget {
  const _MyEVAppBar({
    required this.isDark,
    required this.colorScheme,
    required this.onAddEV,
    required this.onTransferEV,
    required this.onRefresh,
  });

  final bool isDark;
  final ColorScheme colorScheme;
  final VoidCallback onAddEV;
  final VoidCallback onTransferEV;
  final VoidCallback onRefresh;

  @override
  Size get preferredSize => const Size.fromHeight(60);

  @override
  Widget build(BuildContext context) {
    return AppBar(
      centerTitle: true,
      backgroundColor: Colors.transparent,
      elevation: 0,
      foregroundColor: colorScheme.onSurface,
      title: Column(
        children: [
          Text(
            'MY EV',
            style: TextStyle(
              fontWeight: FontWeight.w900,
              fontSize: 16,
              letterSpacing: 2.0,
              color: isDark ? Colors.white : colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: 2),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 6,
                height: 6,
                decoration: const BoxDecoration(
                  color: _kGreenAccent,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 5),
              Text(
                'Digital Twin Hub',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: isDark ? _kGreen300 : _kGreen700,
                  letterSpacing: 0.5,
                ),
              ),
            ],
          ),
        ],
      ),
      flexibleSpace: ClipRect(
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
          child: Container(
            color: (isDark ? _kDarkBackground : Colors.white)
                .withValues(alpha: 0.82),
          ),
        ),
      ),
      actions: [
        IconButton(
          icon: const Icon(Icons.add_circle_outline_rounded, size: 22),
          color: colorScheme.onSurface.withValues(alpha: 0.85),
          tooltip: 'Add Another EV',
          onPressed: onAddEV,
        ),
        IconButton(
          icon: const Icon(Icons.ios_share_rounded, size: 20),
          color: _kGreen300,
          tooltip: 'Transfer / Share EV Data',
          onPressed: onTransferEV,
        ),
        IconButton(
          icon: const Icon(Icons.refresh_rounded, size: 20),
          color: colorScheme.onSurface.withValues(alpha: 0.5),
          tooltip: 'Refresh EV Data',
          onPressed: onRefresh,
        ),
        const SizedBox(width: 6),
      ],
    );
  }
}

// ─────────────────────────── Digital Twin Hero Card ───────────────────────────

class _EVGarageHeaderCard extends StatelessWidget {
  const _EVGarageHeaderCard({
    required this.vehicle,
    required this.pulseController,
    required this.onEdit,
    this.onDelete,
    required this.isDark,
    this.daysUntilService,
  });

  final VehicleInfo vehicle;
  final AnimationController pulseController;
  final VoidCallback onEdit;
  final VoidCallback? onDelete;
  final bool isDark;
  final int? daysUntilService;

  @override
  Widget build(BuildContext context) {
    final logo = imageUrl(vehicle.logoUrl);

    return AnimatedBuilder(
      animation: pulseController,
      builder: (context, child) {
        final glow = pulseController.value;
        return Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: isDark
                  ? [
                      const Color(0xFF09160D),
                      const Color(0xFF103318),
                      const Color(0xFF0B1F2D),
                    ]
                  : [_kGreen900, _kGreen700, const Color(0xFF2E7D32)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(28),
            border: Border.all(
              color: isDark
                  ? _kGreen300.withValues(alpha: 0.2 + glow * 0.15)
                  : Colors.white.withValues(alpha: 0.25),
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: _kGreen700.withValues(alpha: 0.3 + glow * 0.15),
                blurRadius: 28 + glow * 8,
                offset: const Offset(0, 10),
                spreadRadius: glow * 1,
              ),
            ],
          ),
          child: child,
        );
      },
      child: ClipRRect(
        borderRadius: BorderRadius.circular(28),
        child: Stack(
          children: [
            // Background grid visual & icon illustration
            Positioned(
              right: -40,
              bottom: -40,
              child: Icon(
                Icons.electric_car_rounded,
                size: 250,
                color: Colors.white.withValues(alpha: 0.05),
              ),
            ),
            Positioned(
              left: -30,
              top: -30,
              child: Container(
                width: 120,
                height: 120,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: _kGreenAccent.withValues(alpha: 0.06),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Top Status Pill Row + Edit button
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: _kGreenAccent.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                              color: _kGreenAccent.withValues(alpha: 0.35)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.verified_rounded,
                                color: _kGreenAccent, size: 13),
                            const SizedBox(width: 5),
                            Text(
                              'EVTOPIA',
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.95),
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 1.2,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (onDelete != null) ...[
                            Material(
                              color: Colors.red.withValues(alpha: 0.25),
                              borderRadius: BorderRadius.circular(12),
                              child: InkWell(
                                onTap: onDelete,
                                borderRadius: BorderRadius.circular(12),
                                child: const Padding(
                                  padding: EdgeInsets.all(7),
                                  child: Icon(Icons.delete_outline_rounded,
                                      color: Colors.white, size: 15),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                          ],
                          Material(
                            color: Colors.white.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(12),
                            child: InkWell(
                              onTap: onEdit,
                              borderRadius: BorderRadius.circular(12),
                              child: const Padding(
                                padding: EdgeInsets.symmetric(
                                    horizontal: 12, vertical: 7),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.edit_outlined,
                                        color: Colors.white, size: 14),
                                    SizedBox(width: 5),
                                    Text(
                                      'Edit Spec',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.w700,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),

                  const SizedBox(height: 20),

                  // Middle Row: Logo + Make/Model Title
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      if (logo.isNotEmpty)
                        Container(
                          width: 64,
                          height: 64,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(18),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.25),
                                blurRadius: 12,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          padding: const EdgeInsets.all(7),
                          child: BrandLogoImage(
                            url: logo,
                            width: 50,
                            height: 50,
                            fit: BoxFit.contain,
                          ),
                        )
                      else
                        Container(
                          width: 64,
                          height: 64,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(
                                color: Colors.white.withValues(alpha: 0.2)),
                          ),
                          child: const Icon(Icons.electric_car_rounded,
                              color: Colors.white70, size: 32),
                        ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (vehicle.make?.trim().isNotEmpty == true)
                              Text(
                                vehicle.make!.toUpperCase(),
                                style: const TextStyle(
                                  color: _kGreen300,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 1.8,
                                ),
                              ),
                            const SizedBox(height: 2),
                            Text(
                              vehicle.model?.trim().isNotEmpty == true
                                  ? vehicle.model!
                                  : vehicle.displayName,
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w900,
                                fontSize: 23,
                                height: 1.15,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 22),
                  Container(
                    height: 1,
                    color: Colors.white.withValues(alpha: 0.12),
                  ),
                  const SizedBox(height: 18),

                  // Bottom Metrics Row
                  Row(
                    children: [
                      if (vehicle.year?.isNotEmpty == true)
                        Expanded(
                          child: _CardStat(
                            icon: Icons.calendar_today_rounded,
                            label: 'Model Year',
                            value: vehicle.year!,
                          ),
                        ),
                      if (vehicle.year?.isNotEmpty == true &&
                          vehicle.serviceDate?.isNotEmpty == true)
                        Container(
                          width: 1,
                          height: 38,
                          color: Colors.white.withValues(alpha: 0.15),
                          margin: const EdgeInsets.symmetric(horizontal: 14),
                        ),
                      if (vehicle.serviceDate?.isNotEmpty == true)
                        Expanded(
                          child: _CardStat(
                            icon: Icons.build_circle_rounded,
                            label: 'Next Service',
                            value: _formatServiceDate(vehicle.serviceDate),
                          ),
                        ),
                      const Spacer(),
                      Container(
                        padding: const EdgeInsets.all(9),
                        decoration: BoxDecoration(
                          color: _kGreenAccent.withValues(alpha: 0.18),
                          shape: BoxShape.circle,
                          border: Border.all(
                              color: _kGreenAccent.withValues(alpha: 0.35)),
                        ),
                        child: const Icon(Icons.bolt_rounded,
                            color: _kGreenAccent, size: 20),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    )
        .animate()
        .fadeIn(duration: 450.ms)
        .slideY(begin: 0.06, curve: Curves.easeOut);
  }

  String _formatServiceDate(String? raw) {
    if (raw == null || raw.isEmpty) return '—';
    final dt = DateTime.tryParse(raw);
    if (dt == null) return raw;
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    return '${months[dt.month - 1]} ${dt.year}';
  }
}

class _CardStat extends StatelessWidget {
  const _CardStat({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, color: Colors.white60, size: 12),
            const SizedBox(width: 4),
            Text(
              label.toUpperCase(),
              style: const TextStyle(
                color: Colors.white60,
                fontSize: 9.5,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.8,
              ),
            ),
          ],
        ),
        const SizedBox(height: 3),
        Text(
          value,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w800,
            fontSize: 15,
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────── Quick Actions Dock ───────────────────────────

class _EVQuickActionsDock extends StatelessWidget {
  const _EVQuickActionsDock({
    required this.isDark,
    required this.onBookService,
    required this.onOpenDiagnostics,
    required this.onOpenServices,
    required this.onOpenStatus,
  });

  final bool isDark;
  final VoidCallback onBookService;
  final VoidCallback onOpenDiagnostics;
  final VoidCallback onOpenServices;
  final VoidCallback onOpenStatus;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _QuickTile(
            icon: Icons.build_circle_rounded,
            label: 'Book Service',
            color: const Color(0xFF10B981),
            onTap: onBookService,
            isDark: isDark,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _QuickTile(
            icon: Icons.health_and_safety_rounded,
            label: 'Diagnostics',
            color: const Color(0xFF06B6D4),
            onTap: onOpenDiagnostics,
            isDark: isDark,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _QuickTile(
            icon: Icons.assignment_turned_in_rounded,
            label: 'Service Status',
            color: const Color(0xFF8B5CF6),
            onTap: onOpenStatus,
            isDark: isDark,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _QuickTile(
            icon: Icons.miscellaneous_services_rounded,
            label: 'EV Services',
            color: const Color(0xFFF59E0B),
            onTap: onOpenServices,
            isDark: isDark,
          ),
        ),
      ],
    )
        .animate()
        .fadeIn(delay: 150.ms, duration: 400.ms)
        .slideY(begin: 0.08, curve: Curves.easeOut);
  }
}

class _QuickTile extends StatelessWidget {
  const _QuickTile({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
    required this.isDark,
  });

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Ink(
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
          decoration: BoxDecoration(
            color: isDark
                ? _kDarkSurface
                : Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.08)
                  : color.withValues(alpha: 0.2),
            ),
            boxShadow: [
              BoxShadow(
                color: isDark
                    ? Colors.black.withValues(alpha: 0.3)
                    : color.withValues(alpha: 0.08),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: isDark ? 0.18 : 0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: color, size: 20),
              ),
              const SizedBox(height: 8),
              Text(
                label,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: isDark ? Colors.white70 : Colors.black87,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────── Smart Health Tracker Card ───────────────────────────

class _EVHealthTrackerCard extends StatelessWidget {
  const _EVHealthTrackerCard({
    required this.serviceDate,
    required this.isDark,
    required this.onBookService,
  });

  final String serviceDate;
  final bool isDark;
  final VoidCallback onBookService;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dt = DateTime.tryParse(serviceDate);
    if (dt == null) return const SizedBox.shrink();

    final now = DateTime.now();
    final days = dt.difference(now).inDays;
    final isOverdue = days < 0;
    final isUrgent = days >= 0 && days <= 30;

    final Color statusColor;
    final Color bgColor;
    final IconData statusIcon;
    final String statusHeader;
    final String statusDesc;

    if (isOverdue) {
      statusColor = Colors.red.shade400;
      bgColor = Colors.red.withValues(alpha: isDark ? 0.16 : 0.07);
      statusIcon = Icons.warning_amber_rounded;
      statusHeader = 'Service Overdue by ${(-days)} Days';
      statusDesc = 'Schedule your EV diagnostic inspection now to maintain optimal performance.';
    } else if (isUrgent) {
      statusColor = Colors.amber.shade400;
      bgColor = Colors.amber.withValues(alpha: isDark ? 0.16 : 0.07);
      statusIcon = Icons.schedule_rounded;
      statusHeader = 'Service Due in $days Days';
      statusDesc = 'Your routine maintenance check is coming up soon.';
    } else {
      statusColor = _kGreen300;
      bgColor = _kGreen700.withValues(alpha: isDark ? 0.18 : 0.07);
      statusIcon = Icons.check_circle_outline_rounded;
      statusHeader = 'Next Service in $days Days';
      statusDesc = 'EV systems in good standing. No urgent maintenance required.';
    }

    final progress = (days.clamp(0, 180) / 180.0).clamp(0.0, 1.0);

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: isDark ? _kDarkSurface : bgColor,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: statusColor.withValues(alpha: 0.35),
          width: 1.2,
        ),
        boxShadow: [
          if (!isDark)
            BoxShadow(
              color: statusColor.withValues(alpha: 0.08),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                child: Icon(statusIcon, color: statusColor, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      statusHeader,
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: isDark ? Colors.white : statusColor,
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      statusDesc,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        fontSize: 11.5,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: progress,
                    minHeight: 7,
                    backgroundColor:
                        statusColor.withValues(alpha: isDark ? 0.2 : 0.15),
                    valueColor: AlwaysStoppedAnimation<Color>(statusColor),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              GestureDetector(
                onTap: onBookService,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                        color: statusColor.withValues(alpha: 0.4)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Book Check-up',
                        style: TextStyle(
                          color: statusColor,
                          fontWeight: FontWeight.w700,
                          fontSize: 11,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(Icons.arrow_forward_rounded,
                          size: 12, color: statusColor),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    )
        .animate()
        .fadeIn(delay: 200.ms, duration: 400.ms)
        .slideY(begin: 0.08, curve: Curves.easeOut);
  }
}

// ─────────────────────────── Section Header ───────────────────────────

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.isDark,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: (isDark ? _kGreen300 : _kGreen700).withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon,
              size: 20, color: isDark ? _kGreen300 : _kGreen700),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  fontSize: 18,
                  color: isDark ? Colors.white : theme.colorScheme.onSurface,
                  letterSpacing: -0.2,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────── Featured Latest Report Card ───────────────────────────

class _LatestReportCard extends StatelessWidget {
  const _LatestReportCard({
    required this.report,
    required this.dateLabel,
    required this.onOpen,
    this.onShare,
    required this.isDark,
  });

  final DiagnoseReportModel report;
  final String dateLabel;
  final VoidCallback onOpen;
  final VoidCallback? onShare;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onOpen,
        borderRadius: BorderRadius.circular(24),
        child: Ink(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: isDark
                  ? [
                      const Color(0xFF0F2616),
                      const Color(0xFF0C1E26),
                    ]
                  : [
                      const Color(0xFFE8F5E9),
                      const Color(0xFFE0F2FE),
                    ],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: isDark
                  ? _kGreen300.withValues(alpha: 0.35)
                  : _kGreen700.withValues(alpha: 0.3),
              width: 1.5,
            ),
            boxShadow: [
              BoxShadow(
                color: isDark
                    ? _kGreen300.withValues(alpha: 0.08)
                    : _kGreen700.withValues(alpha: 0.1),
                blurRadius: 18,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Row(
              children: [
                // PDF Icon Graphic
                Container(
                  width: 58,
                  height: 58,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [_kGreen500, _kGreen700],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(18),
                    boxShadow: [
                      BoxShadow(
                        color: _kGreen700.withValues(alpha: 0.35),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: const Icon(Icons.picture_as_pdf_rounded,
                      color: Colors.white, size: 28),
                ),
                const SizedBox(width: 16),
                // Report Info
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: _kGreen700.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          'LATEST SCAN REPORT',
                          style: TextStyle(
                            color: isDark ? _kGreen300 : _kGreen700,
                            fontSize: 9.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.8,
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        report.title?.isNotEmpty == true
                            ? report.title!
                            : 'EV Diagnostic Health Scan',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: isDark ? Colors.white : _kGreen900,
                          fontSize: 15,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Icon(Icons.calendar_today_rounded,
                              size: 12,
                              color: theme.colorScheme.onSurfaceVariant),
                          const SizedBox(width: 4),
                          Text(
                            dateLabel.isNotEmpty ? dateLabel : 'Recent Scan',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                              fontWeight: FontWeight.w600,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                      if (report.notes?.isNotEmpty == true) ...[
                        const SizedBox(height: 6),
                        Text(
                          report.notes!,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            height: 1.35,
                            fontSize: 11.5,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (onShare != null)
                      IconButton(
                        icon: const Icon(Icons.share_rounded, size: 20),
                        color: isDark ? _kGreen300 : _kGreen700,
                        tooltip: 'Share / Transfer Report & EV',
                        onPressed: onShare,
                      ),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: (isDark ? _kGreen300 : _kGreen700)
                            .withValues(alpha: 0.15),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(Icons.open_in_new_rounded,
                          size: 18,
                          color: isDark ? _kGreen300 : _kGreen700),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    )
        .animate()
        .fadeIn(delay: 100.ms, duration: 450.ms)
        .slideY(begin: 0.08, curve: Curves.easeOut);
  }
}

// ─────────────────────────── History Report Tile ───────────────────────────

class _HistoryReportTile extends StatelessWidget {
  const _HistoryReportTile({
    required this.report,
    required this.index,
    required this.dateLabel,
    required this.onOpen,
    this.onShare,
    required this.isDark,
  });

  final DiagnoseReportModel report;
  final int index;
  final String dateLabel;
  final VoidCallback onOpen;
  final VoidCallback? onShare;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onOpen,
        borderRadius: BorderRadius.circular(18),
        child: Ink(
          decoration: BoxDecoration(
            color: isDark
                ? _kDarkSurface
                : Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.08)
                  : theme.dividerColor.withValues(alpha: 0.3),
            ),
            boxShadow: [
              if (!isDark)
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.03),
                  blurRadius: 8,
                  offset: const Offset(0, 3),
                ),
            ],
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: Colors.blueGrey.withValues(alpha: isDark ? 0.2 : 0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(Icons.picture_as_pdf_outlined,
                      color: Colors.blueGrey, size: 20),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        report.title?.isNotEmpty == true
                            ? report.title!
                            : 'Scan Report #${index + 1}',
                        style: theme.textTheme.bodyLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                          color: isDark ? Colors.white : theme.colorScheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Row(
                        children: [
                          Icon(Icons.calendar_today_rounded,
                              size: 11,
                              color: theme.colorScheme.onSurfaceVariant),
                          const SizedBox(width: 4),
                          Text(
                            dateLabel.isNotEmpty ? dateLabel : 'Previous Scan',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                              fontSize: 11.5,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                if (onShare != null)
                  IconButton(
                    icon: const Icon(Icons.share_rounded, size: 18),
                    color: isDark ? _kGreen300 : _kGreen700,
                    tooltip: 'Share / Transfer Report & EV',
                    onPressed: onShare,
                  ),
                Icon(Icons.chevron_right_rounded,
                    size: 20,
                    color: theme.colorScheme.onSurfaceVariant),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────── Empty State ───────────────────────────

class _EmptyState extends StatelessWidget {
  const _EmptyState({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.isDark,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool isDark;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 24),
      decoration: BoxDecoration(
        color: isDark
            ? _kDarkSurface
            : const Color(0xFFF8FAF8),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.08)
              : theme.dividerColor.withValues(alpha: 0.3),
        ),
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: (isDark ? _kGreen300 : _kGreen700).withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: Icon(icon,
                size: 34,
                color: isDark ? _kGreen300 : _kGreen700),
          )
              .animate(onPlay: (c) => c.repeat(reverse: true))
              .scaleXY(end: 1.05, duration: 2000.ms, curve: Curves.easeInOut),
          const SizedBox(height: 14),
          Text(
            title,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
              color: isDark ? Colors.white : theme.colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              height: 1.45,
            ),
          ),
          if (onAction != null) ...[
            const SizedBox(height: 20),
            OutlinedButton.icon(
              onPressed: onAction,
              style: OutlinedButton.styleFrom(
                side: BorderSide(color: isDark ? _kGreen300 : _kGreen700),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14)),
              ),
              icon: Icon(Icons.build_circle_rounded,
                  size: 18, color: isDark ? _kGreen300 : _kGreen700),
              label: Text(
                'Request EV Inspection',
                style: TextStyle(
                  color: isDark ? _kGreen300 : _kGreen700,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ],
      ),
    )
        .animate()
        .fadeIn(duration: 400.ms)
        .scale(begin: const Offset(0.96, 0.96), curve: Curves.easeOut);
  }
}

// ─────────────────────────── Live Vehicle Preview Canvas ───────────────────────────

class _LiveVehiclePreviewCanvas extends StatelessWidget {
  const _LiveVehiclePreviewCanvas({
    required this.logoUrl,
    required this.make,
    required this.model,
    required this.year,
    required this.pulseController,
    required this.isDark,
  });

  final String? logoUrl;
  final String make;
  final String model;
  final String year;
  final AnimationController pulseController;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final url = imageUrl(logoUrl);
    final hasLogo = url.isNotEmpty;
    final hasDetails = make.isNotEmpty || model.isNotEmpty;
    final title = hasDetails
        ? [make, model].where((s) => s.isNotEmpty).join(' ')
        : 'Your EV Digital Twin';

    return Container(
      width: double.infinity,
      height: 180,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: LinearGradient(
          colors: isDark
              ? [
                  const Color(0xFF0D2313),
                  const Color(0xFF133B1B),
                  const Color(0xFF0F2634)
                ]
              : [_kGreen900, _kGreen700, const Color(0xFF2E7D32)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        boxShadow: [
          BoxShadow(
            color: _kGreen700.withValues(alpha: 0.3),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      clipBehavior: Clip.hardEdge,
      child: Stack(
        children: [
          Positioned(
            right: -20,
            top: 0,
            bottom: 0,
            child: Opacity(
              opacity: 0.08,
              child: const Icon(
                Icons.electric_car_rounded,
                size: 210,
                color: Colors.white,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'LIVE PREVIEW',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.5),
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 2.0,
                      ),
                    ),
                    if (year.isNotEmpty)
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          year,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                  ],
                ),
                Row(
                  children: [
                    if (hasLogo) ...[
                      Container(
                        width: 54,
                        height: 54,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(14),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.2),
                              blurRadius: 8,
                              offset: const Offset(0, 3),
                            ),
                          ],
                        ),
                        padding: const EdgeInsets.all(6),
                        child: BrandLogoImage(
                          url: url,
                          width: 42,
                          height: 42,
                          fit: BoxFit.contain,
                        ),
                      ),
                      const SizedBox(width: 14),
                    ],
                    Expanded(
                      child: Text(
                        title,
                        style: TextStyle(
                          color: hasDetails
                              ? Colors.white
                              : Colors.white.withValues(alpha: 0.4),
                          fontSize: hasDetails ? 22 : 18,
                          fontWeight: FontWeight.w800,
                          height: 1.15,
                        ),
                      ),
                    ),
                  ],
                ),
                Text(
                  hasDetails
                      ? 'Fill out the spec form below to complete registration'
                      : 'Type brand and model below to visualize your EV',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.45),
                    fontSize: 12,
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

// ─────────────────────────── EV Registration Form ───────────────────────────

class _EVRegistrationFormCard extends StatelessWidget {
  const _EVRegistrationFormCard({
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
    required this.isDark,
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
  final bool isDark;

  InputDecoration _fieldDecoration(
    BuildContext context, {
    required String label,
    required String hint,
    required IconData icon,
  }) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return InputDecoration(
      labelText: label,
      hintText: hint,
      prefixIcon: Icon(icon,
          size: 19,
          color: isDark ? _kGreen300 : _kGreen700),
      hintStyle: TextStyle(
        color: cs.onSurface.withValues(alpha: 0.3),
        fontSize: 14,
      ),
      labelStyle: TextStyle(
        color: cs.onSurface.withValues(alpha: 0.6),
        fontSize: 14,
        fontWeight: FontWeight.w500,
      ),
      floatingLabelStyle: TextStyle(
        color: isDark ? _kGreen300 : _kGreen700,
        fontSize: 12,
        fontWeight: FontWeight.w700,
      ),
      filled: true,
      fillColor: isDark
          ? _kDarkSurface
          : const Color(0xFFF3F7F3),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(
          color: isDark
              ? Colors.white.withValues(alpha: 0.08)
              : Colors.black.withValues(alpha: 0.06),
        ),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(
          color: isDark ? _kGreen300 : _kGreen700,
          width: 1.5,
        ),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: cs.error.withValues(alpha: 0.6)),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: cs.error, width: 1.5),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final yearNow = DateTime.now().year;
    final theme = Theme.of(context);

    return Form(
      key: formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                flex: 5,
                child: TextFormField(
                  controller: makeController,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: isDark ? Colors.white : theme.colorScheme.onSurface,
                  ),
                  decoration: _fieldDecoration(context,
                      label: 'Brand / Make',
                      hint: 'BYD, Tesla…',
                      icon: Icons.branding_watermark_rounded),
                  textCapitalization: TextCapitalization.words,
                  validator: (v) => (v == null || v.trim().isEmpty)
                      ? 'Required'
                      : null,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 4,
                child: TextFormField(
                  controller: yearController,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: isDark ? Colors.white : theme.colorScheme.onSurface,
                  ),
                  decoration: _fieldDecoration(context,
                      label: 'Year',
                      hint: '$yearNow',
                      icon: Icons.calendar_today_rounded),
                  keyboardType: TextInputType.number,
                  validator: (v) {
                    if (v == null || v.trim().isEmpty) return null;
                    final y = int.tryParse(v.trim());
                    if (y == null || y < 1990 || y > yearNow + 1) {
                      return 'Invalid year';
                    }
                    return null;
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          TextFormField(
            controller: modelController,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: isDark ? Colors.white : theme.colorScheme.onSurface,
            ),
            decoration: _fieldDecoration(context,
                label: 'Model Name',
                hint: 'Atto 3, Model 3, Han…',
                icon: Icons.directions_car_rounded),
            textCapitalization: TextCapitalization.words,
            onChanged: (_) => onModelChanged(),
            validator: (v) =>
                (v == null || v.trim().isEmpty) ? 'Model is required' : null,
          ),

          // Visual Brand Logo Selector
          if (logos.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text(
              'SELECT BRAND LOGO',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.0,
                color: isDark ? _kGreen300 : _kGreen700,
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 52,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                physics: const BouncingScrollPhysics(),
                itemCount: logos.length + 1,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (context, i) {
                  if (i == 0) {
                    final isSelected = selectedLogoId == null;
                    return GestureDetector(
                      onTap: () => onLogoChanged(null),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? (isDark ? _kGreen300 : _kGreen700)
                              : (isDark ? _kDarkSurface : Colors.grey.shade100),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: isSelected
                                ? Colors.transparent
                                : (isDark
                                    ? Colors.white.withValues(alpha: 0.1)
                                    : Colors.black.withValues(alpha: 0.08)),
                          ),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          'No Logo',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: isSelected
                                ? (isDark ? Colors.black : Colors.white)
                                : (isDark ? Colors.white60 : Colors.black54),
                          ),
                        ),
                      ),
                    );
                  }
                  final logo = logos[i - 1];
                  final isSelected = selectedLogoId == logo.id;
                  final logoUrlStr = imageUrl(logo.logoUrl);

                  return GestureDetector(
                    onTap: () => onLogoChanged(logo.id),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? (isDark
                                ? _kGreen300.withValues(alpha: 0.2)
                                : _kGreen700.withValues(alpha: 0.1))
                            : (isDark ? _kDarkSurface : Colors.white),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: isSelected
                              ? (isDark ? _kGreen300 : _kGreen700)
                              : (isDark
                                  ? Colors.white.withValues(alpha: 0.1)
                                  : Colors.black.withValues(alpha: 0.08)),
                          width: isSelected ? 2 : 1,
                        ),
                      ),
                      child: Row(
                        children: [
                          if (logoUrlStr.isNotEmpty) ...[
                            Container(
                              width: 28,
                              height: 28,
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              padding: const EdgeInsets.all(3),
                              child: BrandLogoImage(
                                url: logoUrlStr,
                                width: 22,
                                height: 22,
                                fit: BoxFit.contain,
                              ),
                            ),
                            const SizedBox(width: 8),
                          ],
                          Text(
                            logo.name,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: isSelected
                                  ? FontWeight.w800
                                  : FontWeight.w600,
                              color: isSelected
                                  ? (isDark ? _kGreen300 : _kGreen700)
                                  : (isDark
                                      ? Colors.white70
                                      : theme.colorScheme.onSurface),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ],

          const SizedBox(height: 24),

          // Primary Submit Button
          SizedBox(
            width: double.infinity,
            height: 52,
            child: FilledButton(
              onPressed: saving ? null : onSave,
              style: FilledButton.styleFrom(
                backgroundColor: isDark ? _kGreen300 : _kGreen700,
                foregroundColor: isDark ? Colors.black : Colors.white,
                disabledBackgroundColor:
                    (isDark ? _kGreen300 : _kGreen700).withValues(alpha: 0.5),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14)),
                elevation: 0,
                textStyle: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.2,
                ),
              ),
              child: saving
                  ? SizedBox(
                      height: 22,
                      width: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: isDark ? Colors.black : Colors.white,
                      ),
                    )
                  : const Text('Save Vehicle Specs'),
            ),
          ),

          if (onCancel != null) ...[
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              height: 44,
              child: TextButton(
                onPressed: saving ? null : onCancel,
                style: TextButton.styleFrom(
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14)),
                ),
                child: Text(
                  'Cancel',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ─────────────────────────── In-App PDF Viewer Screen ───────────────────────────

class _InAppReportViewerScreen extends StatefulWidget {
  final String url;
  final String title;

  const _InAppReportViewerScreen({
    required this.url,
    required this.title,
  });

  @override
  State<_InAppReportViewerScreen> createState() =>
      _InAppReportViewerScreenState();
}

class _InAppReportViewerScreenState extends State<_InAppReportViewerScreen> {
  final PdfViewerController _pdfViewerController = PdfViewerController();
  bool _isLoading = true;
  bool _hasError = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final colorScheme = theme.colorScheme;

    return Scaffold(
      backgroundColor: isDark ? _kDarkBackground : colorScheme.surface,
      appBar: AppBar(
        backgroundColor: isDark ? _kDarkBackground : colorScheme.surface,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        leading: Padding(
          padding: const EdgeInsets.all(8),
          child: Material(
            color: colorScheme.surfaceContainerHighest,
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: () => Navigator.pop(context),
              child: const Icon(Icons.arrow_back_rounded, size: 20),
            ),
          ),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              widget.title,
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 15,
                color: isDark ? Colors.white : colorScheme.onSurface,
              ),
            ),
            Text(
              'Diagnostic Report Viewer',
              style: theme.textTheme.labelSmall?.copyWith(
                color: colorScheme.onSurfaceVariant.withValues(alpha: 0.7),
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.zoom_in_rounded),
            tooltip: 'Zoom In',
            onPressed: () => _pdfViewerController.zoomLevel =
                (_pdfViewerController.zoomLevel + 0.25).clamp(1.0, 3.0),
          ),
          IconButton(
            icon: const Icon(Icons.zoom_out_rounded),
            tooltip: 'Zoom Out',
            onPressed: () => _pdfViewerController.zoomLevel =
                (_pdfViewerController.zoomLevel - 0.25).clamp(1.0, 3.0),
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
                    color: isDark ? _kGreen300 : _kGreen700,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Loading Diagnostic Scan PDF…',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          if (_hasError)
            Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.picture_as_pdf_outlined,
                        size: 64, color: colorScheme.error),
                    const SizedBox(height: 16),
                    Text(
                      'Could not render PDF document',
                      style: theme.textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Tap below to view this diagnostic report in your browser.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall
                          ?.copyWith(color: colorScheme.onSurfaceVariant),
                    ),
                    const SizedBox(height: 20),
                    FilledButton.icon(
                      onPressed: () async {
                        await launchAllowedUrl(widget.url);
                      },
                      icon: const Icon(Icons.open_in_new_rounded),
                      label: const Text('Open in Browser'),
                      style: FilledButton.styleFrom(
                          backgroundColor: _kGreen700),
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

// ─────────────────────────── Garage EV Switcher Bar ───────────────────────────

class _GarageVehicleSelectorBar extends StatelessWidget {
  const _GarageVehicleSelectorBar({
    required this.vehicles,
    required this.selectedIndex,
    required this.onSelectVehicle,
    required this.onAddVehicle,
    required this.isDark,
  });

  final List<VehicleInfo> vehicles;
  final int selectedIndex;
  final ValueChanged<int> onSelectVehicle;
  final VoidCallback onAddVehicle;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 40,
      child: ListView(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        children: [
          for (int i = 0; i < vehicles.length; i++) ...[
            _buildTab(
              context: context,
              label: 'EV #${i + 1}: ${vehicles[i].displayName}',
              isSelected: selectedIndex == i,
              onTap: () => onSelectVehicle(i),
            ),
            const SizedBox(width: 8),
          ],
          _buildAddTab(
            context: context,
            isSelected: selectedIndex == -1,
            onTap: onAddVehicle,
          ),
        ],
      ),
    );
  }

  Widget _buildTab({
    required BuildContext context,
    required String label,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected
              ? (isDark ? _kGreen300 : _kGreen700)
              : (isDark ? _kDarkSurface : Colors.grey.shade200),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected
                ? Colors.transparent
                : (isDark
                    ? Colors.white.withValues(alpha: 0.1)
                    : Colors.black.withValues(alpha: 0.08)),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.electric_car_rounded,
              size: 15,
              color: isSelected
                  ? (isDark ? Colors.black : Colors.white)
                  : (isDark ? _kGreen300 : _kGreen700),
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                color: isSelected
                    ? (isDark ? Colors.black : Colors.white)
                    : (isDark ? Colors.white70 : Colors.black87),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAddTab({
    required BuildContext context,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected
              ? (isDark ? _kGreen300 : _kGreen700)
              : (isDark
                  ? Colors.white.withValues(alpha: 0.08)
                  : Colors.green.shade50),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isDark
                ? _kGreen300.withValues(alpha: 0.4)
                : _kGreen700.withValues(alpha: 0.4),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.add_rounded,
              size: 16,
              color: isSelected
                  ? (isDark ? Colors.black : Colors.white)
                  : (isDark ? _kGreen300 : _kGreen700),
            ),
            const SizedBox(width: 4),
            Text(
              'Add 2nd EV',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: isSelected
                    ? (isDark ? Colors.black : Colors.white)
                    : (isDark ? _kGreen300 : _kGreen700),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────── Transfer EV Bottom Sheet ───────────────────────────

class _TransferEVSheet extends ConsumerStatefulWidget {
  const _TransferEVSheet({
    required this.vehicles,
    required this.initialVehicle,
  });

  final List<VehicleInfo> vehicles;
  final VehicleInfo initialVehicle;

  @override
  ConsumerState<_TransferEVSheet> createState() => _TransferEVSheetState();
}

class _TransferEVSheetState extends ConsumerState<_TransferEVSheet> {
  late VehicleInfo _selectedVehicle;
  final _phoneController = TextEditingController();
  bool _lookingUp = false;
  bool _transferring = false;
  String? _recipientFirstName;
  int? _recipientUserId;
  String? _errorMsg;

  @override
  void initState() {
    super.initState();
    _selectedVehicle = widget.initialVehicle;
  }

  @override
  void dispose() {
    _phoneController.dispose();
    super.dispose();
  }

  Future<void> _lookupUser() async {
    final phone = _phoneController.text.trim();
    if (phone.isEmpty) {
      setState(() => _errorMsg = 'Please enter recipient phone number');
      return;
    }
    setState(() {
      _lookingUp = true;
      _errorMsg = null;
      _recipientFirstName = null;
      _recipientUserId = null;
    });

    try {
      final res = await ref.read(myCarServiceProvider).lookupRecipient(phone);
      if (mounted) {
        setState(() {
          _lookingUp = false;
          _recipientFirstName = res['first_name'] as String? ?? 'User';
          _recipientUserId = res['recipient_user_id'] as int?;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _lookingUp = false;
          _errorMsg = e.toString().replaceFirst('Exception: ', '');
        });
      }
    }
  }

  Future<void> _executeTransfer() async {
    if (_recipientUserId == null || _selectedVehicle.id == null) return;
    setState(() => _transferring = true);

    try {
      final success = await ref.read(myCarServiceProvider).createTransferRequest(
            vehicleId: _selectedVehicle.id!,
            recipientUserId: _recipientUserId!,
          );

      if (success && mounted) {
        Navigator.pop(context);
        ref.invalidate(myCarProvider);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(Icons.check_circle_rounded, color: Colors.white, size: 20),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'EV Transfer Request sent to $_recipientFirstName! Awaiting approval.',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
            backgroundColor: _kGreen700,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            margin: const EdgeInsets.all(16),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _transferring = false;
          _errorMsg = e.toString().replaceFirst('Exception: ', '');
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final colorScheme = theme.colorScheme;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Container(
      padding: EdgeInsets.fromLTRB(24, 20, 24, 24 + bottomInset),
      decoration: BoxDecoration(
        color: isDark ? _kDarkSurface : colorScheme.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        border: Border.all(
          color: (isDark ? Colors.white : Colors.black).withValues(alpha: 0.1),
        ),
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: colorScheme.onSurface.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: _kGreen300.withValues(alpha: 0.15),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.ios_share_rounded, color: _kGreen300, size: 22),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Transfer EV Data',
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: isDark ? Colors.white : colorScheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Share EV history & diagnostic reports with buyer',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: isDark ? Colors.white60 : Colors.black54,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            const SizedBox(height: 20),

            // Vehicle Selector Dropdown
            Text(
              'Select EV to Transfer',
              style: theme.textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w700,
                color: isDark ? Colors.white70 : Colors.black87,
              ),
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              decoration: BoxDecoration(
                color: isDark ? _kDarkBackground : Colors.grey.shade100,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: isDark ? Colors.white12 : Colors.grey.shade300,
                ),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<VehicleInfo>(
                  value: widget.vehicles.any((v) => v.id == _selectedVehicle.id)
                      ? widget.vehicles.firstWhere((v) => v.id == _selectedVehicle.id)
                      : widget.vehicles.first,
                  isExpanded: true,
                  dropdownColor: isDark ? _kDarkSurface : Colors.white,
                  items: widget.vehicles.map((v) {
                    return DropdownMenuItem<VehicleInfo>(
                      value: v,
                      child: Text(
                        v.displayName,
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: isDark ? Colors.white : Colors.black87,
                        ),
                      ),
                    );
                  }).toList(),
                  onChanged: (val) {
                    if (val != null) {
                      setState(() {
                        _selectedVehicle = val;
                        _recipientFirstName = null;
                        _recipientUserId = null;
                        _errorMsg = null;
                      });
                    }
                  },
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Recipient Phone Input
            Text(
              'Recipient Phone Number',
              style: theme.textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w700,
                color: isDark ? Colors.white70 : Colors.black87,
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _phoneController,
              keyboardType: TextInputType.phone,
              style: TextStyle(color: isDark ? Colors.white : Colors.black),
              decoration: InputDecoration(
                hintText: 'Enter recipient phone e.g. 0912345678',
                hintStyle: TextStyle(color: isDark ? Colors.white38 : Colors.black38),
                prefixIcon: const Icon(Icons.phone_outlined, size: 20),
                suffixIcon: IconButton(
                  icon: _lookingUp
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2, color: _kGreen300),
                        )
                      : const Icon(Icons.search_rounded, color: _kGreen300),
                  onPressed: _lookingUp ? null : _lookupUser,
                ),
                filled: true,
                fillColor: isDark ? _kDarkBackground : Colors.grey.shade100,
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide(color: isDark ? Colors.white12 : Colors.grey.shade300),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide(color: isDark ? Colors.white12 : Colors.grey.shade300),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: const BorderSide(color: _kGreen300, width: 1.5),
                ),
              ),
              onSubmitted: (_) => _lookupUser(),
            ),

            if (_errorMsg != null) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.red.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.red.withValues(alpha: 0.3)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.error_outline_rounded, color: Colors.red, size: 18),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _errorMsg!,
                        style: const TextStyle(color: Colors.red, fontSize: 13),
                      ),
                    ),
                  ],
                ),
              ),
            ],

            // Recipient Confirmation Card
            if (_recipientFirstName != null) ...[
              const SizedBox(height: 20),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: _kGreen700.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: _kGreen300.withValues(alpha: 0.4)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.verified_user_rounded, color: _kGreen300, size: 22),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Recipient Verified: $_recipientFirstName',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: isDark ? Colors.white : Colors.black87,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Ready to transfer ${_selectedVehicle.displayName} and all its linked diagnostic reports to $_recipientFirstName\'s EVTOPIA garage.',
                      style: TextStyle(
                        fontSize: 13,
                        color: isDark ? Colors.white70 : Colors.black87,
                      ),
                    ),
                  ],
                ),
              ),
            ],

            const SizedBox(height: 24),

            // Action Buttons
            if (_recipientFirstName == null)
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _lookingUp ? null : _lookupUser,
                  style: FilledButton.styleFrom(
                    backgroundColor: _kGreen700,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  ),
                  icon: const Icon(Icons.search_rounded),
                  label: Text(
                    _lookingUp ? 'Searching EVTOPIA User...' : 'Lookup Recipient User',
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                  ),
                ),
              )
            else
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _transferring ? null : _executeTransfer,
                  style: FilledButton.styleFrom(
                    backgroundColor: _kGreen500,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  ),
                  icon: _transferring
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : const Icon(Icons.send_rounded),
                  label: Text(
                    _transferring
                        ? 'Sending Transfer Request...'
                        : 'Send Transfer Request to $_recipientFirstName',
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────── Pending Transfer Hero Card ───────────────────────────

class _PendingTransferHeroCard extends StatefulWidget {
  const _PendingTransferHeroCard({
    required this.pendingTransfer,
    required this.isDark,
    required this.onAccept,
    required this.onDecline,
  });

  final PendingTransferModel pendingTransfer;
  final bool isDark;
  final VoidCallback onAccept;
  final VoidCallback onDecline;

  @override
  State<_PendingTransferHeroCard> createState() => _PendingTransferHeroCardState();
}

class _PendingTransferHeroCardState extends State<_PendingTransferHeroCard> {
  bool _processing = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Material(
      color: Colors.transparent,
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: widget.isDark
                ? [const Color(0xFF1E281F), const Color(0xFF152218)]
                : [const Color(0xFFE8F5E9), const Color(0xFFDCFCE7)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(
            color: widget.isDark ? _kGreen300.withValues(alpha: 0.5) : _kGreen700.withValues(alpha: 0.4),
            width: 1.5,
          ),
          boxShadow: [
            BoxShadow(
              color: _kGreen700.withValues(alpha: 0.15),
              blurRadius: 20,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: _kGreenAccent.withValues(alpha: 0.2),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.swap_horizontal_circle_rounded, color: _kGreenAccent, size: 24),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: _kGreen700.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          'ACTION REQUIRED • PENDING EV TRANSFER',
                          style: TextStyle(
                            color: widget.isDark ? _kGreen300 : _kGreen700,
                            fontSize: 9.5,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.8,
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'This EV is shared from ${widget.pendingTransfer.senderName}',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: widget.isDark ? Colors.white : _kGreen900,
                          fontSize: 16,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              '${widget.pendingTransfer.senderName} requested to transfer ${widget.pendingTransfer.vehicleName} and all its linked diagnostic report history to your EVTOPIA garage.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: widget.isDark ? Colors.white70 : Colors.black87,
                height: 1.4,
                fontSize: 13,
              ),
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _processing
                        ? null
                        : () {
                            setState(() => _processing = true);
                            widget.onAccept();
                          },
                    style: FilledButton.styleFrom(
                      backgroundColor: _kGreen700,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    icon: _processing
                        ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                        : const Icon(Icons.check_circle_rounded, size: 18),
                    label: const Text('Accept Transfer', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5)),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _processing
                        ? null
                        : () {
                            setState(() => _processing = true);
                            widget.onDecline();
                          },
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.red.shade400,
                      side: BorderSide(color: Colors.red.shade400.withValues(alpha: 0.5)),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    icon: const Icon(Icons.cancel_outlined, size: 18),
                    label: const Text('Decline', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5)),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

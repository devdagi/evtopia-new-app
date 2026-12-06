import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:syncfusion_flutter_pdfviewer/pdfviewer.dart';

import '../core/navigation/notification_router.dart';
import '../models/my_car_model.dart';
import '../models/showroom_visit_model.dart';
import '../models/user_model.dart';
import '../providers/auth_provider.dart';
import '../providers/my_car_provider.dart';
import '../providers/notification_provider.dart';
import '../utils/force_refresh.dart';
import '../utils/image_url.dart';
import '../utils/safe_url.dart';
import '../widgets/brand_logo_image.dart';
import 'our_service_screen.dart';
import 'service_request_sheet.dart';
import 'service_requests_status_screen.dart';

part 'my_car_showroom.dart';

// ─────────────────────────── Design tokens ───────────────────────────
const _kGreen700 = Color(0xFF1B5E20);
const _kGreen500 = Color(0xFF2E7D32);
const _kGreen300 = Color(0xFF4ADE80);

/// Soft monochrome palette with Evtopia green as the only accent.
/// Follows the app's light / dark theme.
class _Palette {
  _Palette(BuildContext context)
      : isDark = Theme.of(context).brightness == Brightness.dark,
        cs = Theme.of(context).colorScheme;

  final bool isDark;
  final ColorScheme cs;

  /// Page background.
  Color get bg => isDark ? const Color(0xFF0E1114) : const Color(0xFFEEF0F2);

  /// Soft card / tile fill (borderless).
  Color get card => isDark ? const Color(0xFF171B20) : const Color(0xFFF8F9FA);

  /// Second fill: inputs, round buttons, chips.
  Color get cardAlt => isDark ? const Color(0xFF20262C) : const Color(0xFFE4E7EA);

  /// Opaque surface for sheets, menus, dropdowns.
  Color get sheet => isDark ? const Color(0xFF171B20) : Colors.white;

  Color get border => isDark ? Colors.white.withValues(alpha: 0.06) : const Color(0xFFE1E5E8);
  Color get text => isDark ? Colors.white : const Color(0xFF111418);
  Color get muted => isDark ? Colors.white.withValues(alpha: 0.62) : const Color(0xFF5F6872);
  Color get faint => isDark ? Colors.white.withValues(alpha: 0.38) : const Color(0xFF98A1AB);

  /// Evtopia green (the only accent).
  Color get accent => isDark ? _kGreen300 : const Color(0xFF16A05A);
  Color get onAccent => isDark ? const Color(0xFF04140A) : Colors.white;

  List<BoxShadow> get shadow => const [];
}

String _monthDayYear(String? raw) {
  if (raw == null || raw.isEmpty) return '';
  final dt = DateTime.tryParse(raw);
  if (dt == null) return raw;
  const months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];
  return '${months[dt.month - 1]} ${dt.day}, ${dt.year}';
}

/// Battery state-of-health band.
class _BatteryStatus {
  _BatteryStatus._(this.percent, this.color, this.title, this.body);

  final int? percent; // null = not measured (N/A)
  final Color color;
  final String title;
  final String body;

  static _BatteryStatus of(int? percent, String? date, _Palette p) {
    if (percent == null) {
      return _BatteryStatus._(null, p.faint, 'Not measured', 'Book a check-up to measure it.');
    }
    final when = _monthDayYear(date);
    final body = when.isEmpty ? 'From your latest check-up.' : 'Until $when';
    if (percent >= 90) return _BatteryStatus._(percent, p.accent, 'Excellent', body);
    if (percent >= 80) return _BatteryStatus._(percent, p.accent, 'Good', body);
    if (percent >= 70) return _BatteryStatus._(percent, const Color(0xFFE2A21B), 'Fair', body);
    return _BatteryStatus._(percent, const Color(0xFFE5484D), 'Needs attention', body);
  }
}

class MyCarScreen extends ConsumerStatefulWidget {
  const MyCarScreen({super.key});

  @override
  ConsumerState<MyCarScreen> createState() => _MyCarScreenState();
}

class _MyCarScreenState extends ConsumerState<MyCarScreen> with WidgetsBindingObserver {
  /// Checks the showroom again every few seconds while the car is there.
  Timer? _showroomTimer;
  int _showroomEvery = 15;
  bool _appVisible = true;
  bool _editing = false;
  bool _saving = false;
  int _selectedVehicleIndex = 0;
  final _formKey = GlobalKey<FormState>();
  final _reportsKey = GlobalKey();
  final ScrollController _scrollController = ScrollController();
  final PageController _pageController = PageController();

  /// True while the user has swiped to the "Add EV" page of the carousel.
  bool _onAddPage = false;

  late final TextEditingController _makeController;
  late final TextEditingController _modelController;
  late final TextEditingController _yearController;

  int? _selectedLogoId;
  bool _logoPickedManually = false;
  List<BrandLogoModel> _logos = const [];

  @override
  void initState() {
    super.initState();
    _makeController = TextEditingController();
    _modelController = TextEditingController();
    _yearController = TextEditingController();
    _makeController.addListener(_onBrandChanged);
    WidgetsBinding.instance.addObserver(this);
    NotificationRouter.myEvOpen = true;
    NotificationRouter.showroomUpdates.addListener(_reloadShowroom);
  }

  void _reloadShowroom() {
    if (mounted) ref.invalidate(showroomProvider);
  }

  /// Keep checking while a visit is in progress and the app is on screen.
  void _syncShowroomTimer(ShowroomData? data) {
    final live = _appVisible && data?.active != null;
    final every = data?.refreshSeconds ?? 15;
    if (!live) {
      _showroomTimer?.cancel();
      _showroomTimer = null;
      return;
    }
    if (_showroomTimer != null && every == _showroomEvery) return;
    _showroomTimer?.cancel();
    _showroomEvery = every;
    _showroomTimer = Timer.periodic(Duration(seconds: every), (_) => _reloadShowroom());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _appVisible = state == AppLifecycleState.resumed;
    if (_appVisible) {
      _reloadShowroom(); // back in the app: show the latest at once
    } else {
      _syncShowroomTimer(null);
    }
  }

  @override
  void dispose() {
    _showroomTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    NotificationRouter.myEvOpen = false;
    NotificationRouter.showroomUpdates.removeListener(_reloadShowroom);
    _makeController.removeListener(_onBrandChanged);
    _makeController.dispose();
    _modelController.dispose();
    _yearController.dispose();
    _scrollController.dispose();
    _pageController.dispose();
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
        _showSnack('EV saved to your garage', icon: Icons.check_circle_rounded, color: _kGreen700);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        _showSnack(e.toString().replaceFirst('Exception: ', ''),
            icon: Icons.error_outline_rounded, color: Colors.red.shade700);
      }
    }
  }

  Future<void> _deleteVehicle(int vehicleId) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: Icon(Icons.delete_outline_rounded, color: Colors.red.shade400, size: 30),
        title: const Text('Remove this EV?'),
        content: const Text(
          'This vehicle will be removed from your EVTOPIA garage.',
          textAlign: TextAlign.center,
        ),
        actionsAlignment: MainAxisAlignment.center,
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(
              backgroundColor: Colors.red.shade600,
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
            ),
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
        _showSnack('Vehicle removed from your garage', icon: Icons.check_circle_rounded);
      }
    } catch (e) {
      if (mounted) {
        _showSnack(e.toString().replaceFirst('Exception: ', ''),
            icon: Icons.error_outline_rounded, color: Colors.red.shade700);
      }
    }
  }

  void _showSnack(String message, {IconData? icon, Color? color}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            if (icon != null) ...[
              Icon(icon, color: Colors.white, size: 20),
              const SizedBox(width: 12),
            ],
            Expanded(
              child: Text(message, style: const TextStyle(fontWeight: FontWeight.w600)),
            ),
          ],
        ),
        backgroundColor: color,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        margin: const EdgeInsets.all(16),
      ),
    );
  }

  void _openPdf(String? url, [String? title]) {
    if (url == null || url.trim().isEmpty) {
      _showSnack('This report PDF is not available yet.', icon: Icons.info_outline_rounded);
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

  /// Bottom sheet listing every report's battery health (including N/A).
  void _showBatteryHistory(
    VehicleInfo vehicle,
    List<DiagnoseReportModel> reports,
    VoidCallback onBook,
  ) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _BatteryHistorySheet(
        vehicleName: vehicle.displayName,
        reports: reports,
        onOpenReport: (r) {
          Navigator.of(ctx).pop();
          _openPdf(r.pdfUrl, r.title);
        },
        onBook: () {
          Navigator.of(ctx).pop();
          onBook();
        },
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

  void _openTransferSheet(List<VehicleInfo> vehicles, VehicleInfo? activeVehicle) {
    if (vehicles.isEmpty) {
      _showSnack('Add an EV to your garage before transferring.', icon: Icons.info_outline_rounded);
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

  Future<void> _refreshNotifications() async {
    final userId = ref.read(authProvider).user?.id;
    if (userId != null && userId > 0) {
      await ref.read(notificationProvider.notifier).refreshUnreadCount(userId);
    }
  }

  Future<void> _handleTransferResponse(int transferId, String action) async {
    try {
      final success = await ref.read(myCarServiceProvider).respondTransferRequest(
            transferId: transferId,
            action: action,
          );
      ref.invalidate(myCarProvider);
      await _refreshNotifications();
      if (mounted && success) {
        _showSnack(
          action == 'accept'
              ? 'Transfer accepted. The EV and its reports are now in your garage.'
              : 'Transfer request declined.',
          icon: action == 'accept' ? Icons.check_circle_rounded : Icons.info_outline_rounded,
          color: action == 'accept' ? _kGreen700 : Colors.red.shade700,
        );
      }
    } catch (e) {
      if (mounted) {
        _showSnack(e.toString().replaceFirst('Exception: ', ''),
            icon: Icons.error_outline_rounded, color: Colors.red.shade700);
      }
    }
  }

  void _startAddVehicle() {
    setState(() {
      _onAddPage = false;
      _selectedVehicleIndex = -1;
      _editing = true;
      _logoPickedManually = false;
      _fillForm(null);
    });
    if (_scrollController.hasClients) {
      _scrollController.animateTo(0,
          duration: const Duration(milliseconds: 350), curve: Curves.easeOut);
    }
  }

  void _onHeroPageChanged(int page, List<VehicleInfo> vehicles) {
    setState(() {
      _onAddPage = page >= vehicles.length;
      if (page >= 0 && page < vehicles.length) {
        _selectedVehicleIndex = page;
        _editing = false;
        _logoPickedManually = false;
        _fillForm(vehicles[page]);
      }
    });
  }

  /// Keeps the carousel on the selected vehicle after save / delete / switch.
  void _syncHeroPage(int vehicleCount) {
    if (_onAddPage) return;
    final target = (_selectedVehicleIndex >= 0 && _selectedVehicleIndex < vehicleCount)
        ? _selectedVehicleIndex
        : (vehicleCount > 0 ? 0 : -1);
    if (target < 0) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_pageController.hasClients || _onAddPage) return;
      final current = _pageController.page?.round() ?? _pageController.initialPage;
      if (current != target) _pageController.jumpToPage(target);
    });
  }

  Future<void> _refreshAll() async {
    await ForceRefresh.clearImageCaches();
    ref.invalidate(myCarProvider);
    ref.invalidate(showroomProvider);
  }

  VehicleInfo? _activeVehicleOf(MyCarModel myCar) {
    final vehicles = myCar.vehicles;
    if (_selectedVehicleIndex == -1) return null;
    if (_selectedVehicleIndex >= 0 && _selectedVehicleIndex < vehicles.length) {
      return vehicles[_selectedVehicleIndex];
    }
    if (vehicles.isNotEmpty) return vehicles.first;
    return myCar.vehicle;
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(myCarProvider);
    ref.listen<AsyncValue<ShowroomData>>(showroomProvider, (prev, next) {
      final data = next.valueOrNull;
      if (data == null) return;
      _syncShowroomTimer(data);
      final before = prev?.valueOrNull?.active;
      final now = data.active;
      if (before != null && now != null && before.id == now.id && before.status != now.status) {
        HapticFeedback.mediumImpact(); // the car moved to the next step
      }
    });
    final p = _Palette(context);
    final data = async.asData?.value;
    final vehicleCount = data?.vehicles.length ?? 0;
    final userName = ref.watch(authProvider).user?.name.trim() ?? '';
    final firstName = userName.isEmpty ? '' : userName.split(RegExp(r'\s+')).first;

    final String subtitle;
    if (data == null) {
      subtitle = 'Your EV garage';
    } else if (vehicleCount == 0) {
      subtitle = 'Add your EV to get started';
    } else if (vehicleCount == 1) {
      subtitle = '1 vehicle in your garage';
    } else {
      subtitle = '$vehicleCount vehicles in your garage';
    }

    // Sticky "Book a check-up" button while viewing a vehicle.
    final VehicleInfo? viewing = data == null ? null : _activeVehicleOf(data);
    final showBookBar = data != null && viewing != null && !_editing && !_onAddPage;

    void openTransfer() {
      final myCarData = async.asData?.value;
      if (myCarData == null) return;
      final vehicles = myCarData.vehicles;
      VehicleInfo? activeVehicle;
      if (_selectedVehicleIndex >= 0 && _selectedVehicleIndex < vehicles.length) {
        activeVehicle = vehicles[_selectedVehicleIndex];
      } else if (vehicles.isNotEmpty) {
        activeVehicle = vehicles.first;
      }
      _openTransferSheet(vehicles, activeVehicle);
    }

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: p.isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: p.bg,
        bottomNavigationBar: showBookBar
            ? _BookBar(
                onTap: () => ServiceRequestSheet.show(
                  context,
                  carModel: viewing!.displayName,
                ),
              )
            : null,
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              _TopBar(
                greeting: firstName.isEmpty ? 'My EV' : 'Hello, $firstName',
                subtitle: subtitle,
                onAdd: _startAddVehicle,
                onTransfer: openTransfer,
                onRefresh: _refreshAll,
              ),
              Expanded(
                child: async.when(
                  loading: () => _buildSkeleton(context, p),
                  error: (err, _) => _buildError(context, p, err),
                  data: (myCar) => _buildContent(context, p, myCar),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildContent(BuildContext context, _Palette p, MyCarModel myCar) {
    _syncLogos(myCar.brandLogos);
    final showroom = ref.watch(showroomProvider).valueOrNull ?? ShowroomData.empty;
    final showroomVisit = showroom.active;
    final vehicles = myCar.vehicles;
    final VehicleInfo? activeVehicle = _activeVehicleOf(myCar);

    final showForm = activeVehicle == null || _editing;
    if (!showForm) _syncHeroPage(vehicles.length);

    // Reports belonging to the vehicle being viewed.
    final activeVehicleId = activeVehicle?.id;
    final vehicleReports = myCar.allReports.where((r) {
      if (r.customerVehicleId != null) {
        return r.customerVehicleId == activeVehicleId;
      }
      return true;
    }).toList();

    final DiagnoseReportModel? activeLatestReport =
        vehicleReports.isNotEmpty ? vehicleReports.first : null;
    final List<DiagnoseReportModel> activeHistory =
        vehicleReports.length > 1 ? vehicleReports.sublist(1) : const [];

    final String? bookingCarModel =
        activeVehicle?.displayName ?? myCar.vehicle?.displayName;
    void bookService() => ServiceRequestSheet.show(
          context,
          carModel: bookingCarModel,
        );

    final formTitle = _selectedVehicleIndex == -1 && myCar.hasVehicle
        ? 'Add another EV'
        : (myCar.hasVehicle ? 'Edit EV details' : 'Add your EV');

    return RefreshIndicator(
      color: p.accent,
      backgroundColor: p.sheet,
      onRefresh: () async {
        await ForceRefresh.clearImageCaches();
        ref.invalidate(myCarProvider);
        ref.invalidate(showroomProvider);
        await Future.wait([
          ref.read(myCarProvider.future),
          ref.read(showroomProvider.future),
        ]);
      },
      child: CustomScrollView(
        controller: _scrollController,
        physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
        slivers: [
          // ── Car at the EVTOPIA showroom (live) ──
          SliverToBoxAdapter(
            child: AnimatedSize(
              duration: const Duration(milliseconds: 350),
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              child: showroomVisit == null
                  ? const SizedBox(width: double.infinity)
                  : Padding(
                      padding: const EdgeInsets.fromLTRB(20, 4, 20, 14),
                      child: _ShowroomCard(key: ValueKey(showroomVisit.id), visit: showroomVisit)
                          .animate()
                          .fadeIn(duration: 350.ms)
                          .slideY(begin: -0.06, curve: Curves.easeOutCubic),
                    ),
            ),
          ),

          if (myCar.pendingTransfer != null)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
                child: _PendingTransferHeroCard(
                  pendingTransfer: myCar.pendingTransfer!,
                  isDark: p.isDark,
                  onAccept: () => _handleTransferResponse(myCar.pendingTransfer!.id, 'accept'),
                  onDecline: () => _handleTransferResponse(myCar.pendingTransfer!.id, 'decline'),
                ),
              ),
            ),

          if (showForm) ...[
            SliverToBoxAdapter(
              child: _StagePreview(
                title: formTitle,
                make: _makeController.text.trim(),
                model: _modelController.text.trim(),
                year: _yearController.text.trim(),
                logoUrl: _previewLogoUrl,
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                child: _EVRegistrationFormCard(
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
                ),
              ),
            ),
          ] else ...[
            // ── Car stage (swipe between EVs) ──
            SliverToBoxAdapter(
              child: _CarStage(
                vehicles: vehicles,
                controller: _pageController,
                index: _onAddPage ? vehicles.length : _selectedVehicleIndex.clamp(0, vehicles.isEmpty ? 0 : vehicles.length - 1).toInt(),
                onPageChanged: (page) => _onHeroPageChanged(page, vehicles),
                onAddVehicle: _startAddVehicle,
              ),
            ),

            if (_onAddPage)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                  child: _EmptyState(
                    icon: Icons.add_circle_outline_rounded,
                    title: 'Add another EV',
                    subtitle: 'Keep all your electric vehicles, services and reports in one garage.',
                    actionLabel: 'Add an EV',
                    actionIcon: Icons.add_rounded,
                    onAction: _startAddVehicle,
                  ),
                ),
              )
            else if (activeVehicle != null) ...[
              // ── Name ──
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(24, 4, 20, 0),
                  child: _CarTitle(
                    vehicle: activeVehicle,
                    onEdit: () {
                      final v = activeVehicle;
                      setState(() {
                        _fillForm(v);
                        _editing = true;
                      });
                    },
                    onDelete: (vehicles.length > 1 && activeVehicle.id != null)
                        ? () => _deleteVehicle(activeVehicle.id!)
                        : null,
                  ),
                ),
              ),

              // ── Shortcuts ──
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 22, 20, 0),
                  child: _ShortcutRow(
                    onBook: bookService,
                    onRequests: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const ServiceRequestsStatusScreen()),
                    ),
                    onReports: _scrollToReports,
                    onServices: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const OurServiceScreen()),
                    ),
                  ),
                ),
              ),

              // ── Big-number stats ──
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 24, 20, 0),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: _BatteryStat(
                          percent: activeVehicle.batteryHealth,
                          date: activeVehicle.batteryHealthDate,
                          onTap: () => _showBatteryHistory(activeVehicle, vehicleReports, bookService),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _ReportsStat(
                          count: vehicleReports.length,
                          latestLabel: activeLatestReport == null
                              ? ''
                              : _monthDayYear(activeLatestReport.diagnoseDate),
                          onTap: _scrollToReports,
                        ),
                      ),
                    ],
                  ).animate().fadeIn(delay: 120.ms, duration: 350.ms).slideY(begin: 0.1, curve: Curves.easeOutCubic),
                ),
              ),

              // ── Diagnostic reports ──
              SliverToBoxAdapter(
                key: _reportsKey,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 32, 20, 0),
                  child: _SectionHeader(
                    title: 'Health reports',
                    subtitle: activeLatestReport == null
                        ? 'Diagnostic reports for this EV will appear here.'
                        : 'Official EV health and battery scans from Evtopia.',
                    count: vehicleReports.isEmpty ? null : vehicleReports.length,
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
                  child: activeLatestReport != null
                      ? _LatestReportCard(
                          report: activeLatestReport,
                          dateLabel: _monthDayYear(activeLatestReport.diagnoseDate),
                          onOpen: () => _openPdf(activeLatestReport.pdfUrl, activeLatestReport.title),
                        )
                      : _EmptyState(
                          icon: Icons.health_and_safety_outlined,
                          title: 'No reports yet',
                          subtitle: 'Book an EV check-up and your diagnostic report will be added here.',
                          actionLabel: 'Request an inspection',
                          onAction: bookService,
                        ),
                ),
              ),
              if (activeHistory.isNotEmpty) ...[
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(24, 22, 20, 8),
                    child: Text(
                      'EARLIER REPORTS',
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1.1, color: p.faint),
                    ),
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  sliver: SliverList.builder(
                    itemCount: activeHistory.length,
                    itemBuilder: (_, i) {
                      final r = activeHistory[i];
                      return _HistoryReportTile(
                        report: r,
                        index: i,
                        isLast: i == activeHistory.length - 1,
                        dateLabel: _monthDayYear(r.diagnoseDate),
                        onOpen: () => _openPdf(r.pdfUrl, r.title),
                      )
                          .animate(delay: Duration(milliseconds: 40 * i))
                          .fadeIn(duration: 300.ms)
                          .slideY(begin: 0.08, curve: Curves.easeOut);
                    },
                  ),
                ),
              ],
            ],
          ],

          // ── Past showroom visits ──
          if (showroom.history.isNotEmpty && !_editing) ...[
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 32, 20, 14),
                child: _SectionHeader(
                  title: 'Showroom visits',
                  subtitle: 'Services and bills from your visits to EVTOPIA.',
                  count: showroom.history.length,
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              sliver: SliverList.builder(
                itemCount: showroom.history.length,
                itemBuilder: (ctx, i) {
                  final v = showroom.history[i];
                  return _ShowroomHistoryTile(
                    visit: v,
                    onTap: () => _showShowroomVisit(ctx, v),
                  );
                },
              ),
            ),
          ],

          const SliverToBoxAdapter(child: SizedBox(height: 32)),
        ],
      ),
    );
  }

  Widget _buildSkeleton(BuildContext context, _Palette p) {
    Widget box(double h, {double r = 22, double? w}) => Container(
          height: h,
          width: w,
          decoration: BoxDecoration(color: p.cardAlt, borderRadius: BorderRadius.circular(r)),
        );

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 40),
      physics: const NeverScrollableScrollPhysics(),
      children: [
        SizedBox(
          height: 230,
          child: Center(
            child: Icon(Icons.directions_car_filled_rounded, size: 170, color: p.cardAlt),
          ),
        ),
        box(14, w: 70, r: 6),
        const SizedBox(height: 10),
        box(30, w: 200, r: 8),
        const SizedBox(height: 26),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: List.generate(4, (_) => box(58, w: 58, r: 29)),
        ),
        const SizedBox(height: 26),
        Row(
          children: [
            Expanded(child: box(130)),
            const SizedBox(width: 12),
            Expanded(child: box(130)),
          ],
        ),
      ],
    ).animate(onPlay: (c) => c.repeat(reverse: true)).fade(begin: 0.5, end: 1, duration: 900.ms);
  }

  Widget _buildError(BuildContext context, _Palette p, Object err) {
    final isLockedOut = err.toString().contains('ACCOUNT_LOCKED');
    final color = isLockedOut ? const Color(0xFFE5484D) : p.accent;

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(color: color.withValues(alpha: 0.1), shape: BoxShape.circle),
              child: Icon(isLockedOut ? Icons.gpp_bad_rounded : Icons.cloud_off_rounded, size: 44, color: color),
            ),
            const SizedBox(height: 22),
            Text(
              isLockedOut ? 'Account temporarily locked' : 'Could not load My EV',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: p.text),
            ),
            const SizedBox(height: 10),
            Text(
              isLockedOut
                  ? 'Your account was locked after too many failed lookup requests.\n\nAccess to your EV garage is blocked for 1 hour for your safety.'
                  : 'Check your internet connection and try again.',
              textAlign: TextAlign.center,
              style: TextStyle(color: p.muted, height: 1.45),
            ),
            const SizedBox(height: 26),
            FilledButton.icon(
              onPressed: _refreshAll,
              style: FilledButton.styleFrom(
                backgroundColor: color,
                foregroundColor: isLockedOut ? Colors.white : p.onAccent,
                padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              ),
              icon: const Icon(Icons.refresh_rounded),
              label: Text(
                isLockedOut ? 'Check lock status' : 'Try again',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MenuRow extends StatelessWidget {
  const _MenuRow({required this.icon, required this.label, required this.color});

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 20, color: color.withValues(alpha: 0.8)),
        const SizedBox(width: 12),
        Text(label, style: TextStyle(color: color, fontWeight: FontWeight.w600, fontSize: 14)),
      ],
    );
  }
}


// ─────────────────────────── Header ───────────────────────────

class _SquareButton extends StatelessWidget {
  const _SquareButton({required this.icon, required this.tooltip, this.onTap, this.danger = false});

  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final p = _Palette(context);
    final fg = danger ? const Color(0xFFE5484D) : p.text;
    return Tooltip(
      message: tooltip,
      child: Material(
        color: danger ? const Color(0xFFE5484D).withValues(alpha: 0.1) : p.card,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: SizedBox(width: 48, height: 48, child: Icon(icon, size: 22, color: fg)),
        ),
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.greeting,
    required this.subtitle,
    required this.onAdd,
    required this.onTransfer,
    required this.onRefresh,
  });

  final String greeting;
  final String subtitle;
  final VoidCallback onAdd;
  final VoidCallback onTransfer;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    final p = _Palette(context);
    final canPop = Navigator.of(context).canPop();

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 6),
      child: Row(
        children: [
          if (canPop) ...[
            _SquareButton(
              icon: Icons.arrow_back_rounded,
              tooltip: 'Back',
              onTap: () => Navigator.of(context).maybePop(),
            ),
            const SizedBox(width: 14),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  greeting,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: p.text, fontSize: 19, fontWeight: FontWeight.w700, letterSpacing: -0.2),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: p.muted, fontSize: 13),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          _SquareButton(icon: Icons.add_rounded, tooltip: 'Add an EV', onTap: onAdd),
          const SizedBox(width: 10),
          PopupMenuButton<String>(
            tooltip: 'More',
            color: p.sheet,
            elevation: 6,
            offset: const Offset(0, 54),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            onSelected: (value) {
              if (value == 'transfer') onTransfer();
              if (value == 'refresh') onRefresh();
            },
            itemBuilder: (ctx) => [
              PopupMenuItem<String>(
                value: 'transfer',
                child: _MenuRow(icon: Icons.swap_horiz_rounded, label: 'Transfer EV to a buyer', color: p.text),
              ),
              PopupMenuItem<String>(
                value: 'refresh',
                child: _MenuRow(icon: Icons.refresh_rounded, label: 'Refresh', color: p.text),
              ),
            ],
            child: Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(color: p.card, borderRadius: BorderRadius.circular(16)),
              child: Icon(Icons.menu_rounded, color: p.text, size: 22),
            ),
          ),
        ],
      ),
    );
  }
}

/// Sticky primary action at the bottom of the screen.
class _BookBar extends StatelessWidget {
  const _BookBar({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = _Palette(context);
    return Container(
      color: p.bg,
      padding: EdgeInsets.fromLTRB(20, 10, 20, 12 + MediaQuery.paddingOf(context).bottom),
      child: SizedBox(
        height: 56,
        child: FilledButton.icon(
          onPressed: onTap,
          style: FilledButton.styleFrom(
            backgroundColor: p.accent,
            foregroundColor: p.onAccent,
            padding: EdgeInsets.zero,
            elevation: 0,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          ),
          icon: const Icon(Icons.build_rounded, size: 20),
          label: const Text('Book a check-up', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        ),
      ),
    );
  }
}

// ─────────────────────────── Car stage ───────────────────────────

class _CarStage extends StatelessWidget {
  const _CarStage({
    required this.vehicles,
    required this.controller,
    required this.index,
    required this.onPageChanged,
    required this.onAddVehicle,
  });

  final List<VehicleInfo> vehicles;
  final PageController controller;
  final int index;
  final ValueChanged<int> onPageChanged;
  final VoidCallback onAddVehicle;

  @override
  Widget build(BuildContext context) {
    final p = _Palette(context);
    final count = vehicles.length;

    return Column(
      children: [
        SizedBox(
          height: 250,
          child: Stack(
            children: [
              // soft spot light behind the car
              Positioned.fill(
                child: Center(
                  child: Transform.scale(
                    scaleX: 1.9,
                    child: Container(
                      width: 210,
                      height: 210,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(
                          colors: [
                            (p.isDark ? Colors.white : Colors.white).withValues(alpha: p.isDark ? 0.06 : 0.9),
                            (p.isDark ? Colors.white : Colors.white).withValues(alpha: 0.0),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              PageView.builder(
                controller: controller,
                onPageChanged: onPageChanged,
                physics: const BouncingScrollPhysics(),
                itemCount: count + 1,
                itemBuilder: (context, i) =>
                    i < count ? _CarPage(vehicle: vehicles[i]) : _AddPage(onTap: onAddVehicle),
              ),
            ],
          ),
        ),
        if (count > 0) ...[
          const SizedBox(height: 6),
          _PageDots(count: count + 1, index: index),
        ],
      ],
    );
  }
}

class _CarPage extends StatelessWidget {
  const _CarPage({required this.vehicle});

  final VehicleInfo vehicle;

  @override
  Widget build(BuildContext context) {
    final p = _Palette(context);
    final car = imageUrl(vehicle.imageUrl);
    final logo = imageUrl(vehicle.logoUrl);
    final width = MediaQuery.sizeOf(context).width;
    final dpr = MediaQuery.devicePixelRatioOf(context);

    if (car.isEmpty) {
      return _CarSilhouette(logoUrl: logo, caption: '');
    }

    return GestureDetector(
      onTap: () => Navigator.of(context).push(
        PageRouteBuilder<void>(
          opaque: false,
          barrierColor: Colors.black.withValues(alpha: 0.88),
          transitionDuration: const Duration(milliseconds: 250),
          pageBuilder: (_, __, ___) => _CarImageViewer(url: car, title: vehicle.displayName),
          transitionsBuilder: (_, anim, __, child) => FadeTransition(opacity: anim, child: child),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Stack(
          alignment: Alignment.bottomCenter,
          children: [
            // floor shadow
            Positioned(
              bottom: 16,
              child: Transform.scale(
                scaleX: 3.2,
                child: Container(
                  width: width * 0.22,
                  height: width * 0.22 * 0.2,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [
                        Colors.black.withValues(alpha: p.isDark ? 0.75 : 0.32),
                        Colors.black.withValues(alpha: 0.0),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Positioned.fill(
              bottom: 14,
              child: Hero(
                tag: 'my-ev-car-$car',
                child: CachedNetworkImage(
                  imageUrl: car,
                  fit: BoxFit.contain,
                  alignment: Alignment.bottomCenter,
                  memCacheWidth: (width * dpr).round(),
                  fadeInDuration: const Duration(milliseconds: 300),
                  placeholder: (_, __) => Center(
                    child: SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(strokeWidth: 2, color: p.faint),
                    ),
                  ),
                  errorWidget: (_, __, ___) => _CarSilhouette(logoUrl: logo, caption: ''),
                ),
              ),
            ),
          ],
        ),
      ),
    ).animate(key: ValueKey('car-${vehicle.id}')).fadeIn(duration: 400.ms).slideX(begin: 0.06, curve: Curves.easeOutCubic);
  }
}

/// Car silhouette with the brand logo (no picture yet).
class _CarSilhouette extends StatelessWidget {
  const _CarSilhouette({required this.logoUrl, required this.caption});

  final String logoUrl;
  final String caption;

  @override
  Widget build(BuildContext context) {
    final p = _Palette(context);
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Stack(
          alignment: Alignment.center,
          children: [
            Icon(Icons.directions_car_filled_rounded, size: 180, color: p.cardAlt),
            Container(
              width: 72,
              height: 72,
              padding: const EdgeInsets.all(13),
              decoration: BoxDecoration(
                color: logoUrl.isNotEmpty ? Colors.white : p.card,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: p.isDark ? 0.4 : 0.08),
                    blurRadius: 18,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: logoUrl.isNotEmpty
                  ? BrandLogoImage(url: logoUrl, width: 46, height: 46, fit: BoxFit.contain)
                  : Icon(Icons.bolt_rounded, color: p.accent, size: 32),
            ),
          ],
        ),
        if (caption.isNotEmpty)
          Text(caption, style: TextStyle(color: p.faint, fontSize: 12.5, fontWeight: FontWeight.w500)),
      ],
    );
  }
}

class _AddPage extends StatelessWidget {
  const _AddPage({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = _Palette(context);
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Material(
            color: p.card,
            shape: const CircleBorder(),
            child: InkWell(
              onTap: onTap,
              customBorder: const CircleBorder(),
              child: SizedBox(
                width: 104,
                height: 104,
                child: Icon(Icons.add_rounded, size: 42, color: p.accent),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text('Add another EV', style: TextStyle(color: p.text, fontSize: 16, fontWeight: FontWeight.w700)),
          const SizedBox(height: 3),
          Text('Tap to register a vehicle', style: TextStyle(color: p.muted, fontSize: 12.5)),
        ],
      ),
    );
  }
}

class _PageDots extends StatelessWidget {
  const _PageDots({required this.count, required this.index});

  final int count;
  final int index;

  @override
  Widget build(BuildContext context) {
    final p = _Palette(context);
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (int i = 0; i < count; i++)
          AnimatedContainer(
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOut,
            margin: const EdgeInsets.symmetric(horizontal: 3),
            width: i == index ? 20 : 6,
            height: 6,
            decoration: BoxDecoration(
              color: i == index ? p.text : p.faint.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(3),
            ),
          ),
      ],
    );
  }
}

/// Stage shown while adding / editing.
class _StagePreview extends StatelessWidget {
  const _StagePreview({
    required this.title,
    required this.make,
    required this.model,
    required this.year,
    required this.logoUrl,
  });

  final String title;
  final String make;
  final String model;
  final String year;
  final String? logoUrl;

  @override
  Widget build(BuildContext context) {
    final p = _Palette(context);
    final hasName = make.isNotEmpty || model.isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: 200,
          child: _CarSilhouette(
            logoUrl: imageUrl(logoUrl),
            caption: '',
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 6, 24, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title.toUpperCase(),
                style: TextStyle(color: p.faint, fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 1.6),
              ),
              const SizedBox(height: 4),
              Text(
                hasName ? [make, model].where((s) => s.isNotEmpty).join(' ') : 'Your EV',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: hasName ? p.text : p.faint,
                  fontSize: 30,
                  height: 1.1,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.6,
                ),
              ),
              if (year.isNotEmpty) ...[
                const SizedBox(height: 10),
                _InfoChip(icon: Icons.calendar_today_rounded, label: year),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────── Name + chips ───────────────────────────

class _CarTitle extends StatelessWidget {
  const _CarTitle({required this.vehicle, required this.onEdit, this.onDelete});

  final VehicleInfo vehicle;
  final VoidCallback onEdit;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final p = _Palette(context);
    final make = vehicle.make?.trim() ?? '';
    final model = vehicle.model?.trim().isNotEmpty == true ? vehicle.model!.trim() : vehicle.displayName;
    final year = vehicle.year?.trim() ?? '';

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 260),
            child: Column(
              key: ValueKey('title-${vehicle.id}-$model'),
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (make.isNotEmpty)
                  Text(
                    make.toUpperCase(),
                    style: TextStyle(color: p.faint, fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 1.8),
                  ),
                const SizedBox(height: 2),
                Text(
                  model,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: p.text,
                    fontSize: 32,
                    height: 1.08,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.8,
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    if (year.isNotEmpty) _InfoChip(icon: Icons.calendar_today_rounded, label: year),
                    const _InfoChip(icon: Icons.verified_rounded, label: 'In your garage', accent: true),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 10),
        _SquareButton(icon: Icons.edit_outlined, tooltip: 'Edit EV details', onTap: onEdit),
        if (onDelete != null) ...[
          const SizedBox(width: 8),
          _SquareButton(icon: Icons.delete_outline_rounded, tooltip: 'Remove EV', onTap: onDelete, danger: true),
        ],
      ],
    );
  }
}

class _InfoChip extends StatelessWidget {
  const _InfoChip({required this.icon, required this.label, this.accent = false});

  final IconData icon;
  final String label;
  final bool accent;

  @override
  Widget build(BuildContext context) {
    final p = _Palette(context);
    final fg = accent ? p.accent : p.muted;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: accent ? p.accent.withValues(alpha: 0.1) : p.card,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: fg),
          const SizedBox(width: 6),
          Text(label, style: TextStyle(color: fg, fontSize: 12.5, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}

// ─────────────────────────── Shortcuts ───────────────────────────

class _ShortcutRow extends StatelessWidget {
  const _ShortcutRow({
    required this.onBook,
    required this.onRequests,
    required this.onReports,
    required this.onServices,
  });

  final VoidCallback onBook;
  final VoidCallback onRequests;
  final VoidCallback onReports;
  final VoidCallback onServices;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: _Shortcut(icon: Icons.build_rounded, label: 'Book', onTap: onBook, primary: true)),
        Expanded(child: _Shortcut(icon: Icons.assignment_turned_in_outlined, label: 'Requests', onTap: onRequests)),
        Expanded(child: _Shortcut(icon: Icons.health_and_safety_outlined, label: 'Reports', onTap: onReports)),
        Expanded(child: _Shortcut(icon: Icons.miscellaneous_services_outlined, label: 'Services', onTap: onServices)),
      ],
    ).animate().fadeIn(delay: 60.ms, duration: 350.ms).slideY(begin: 0.1, curve: Curves.easeOutCubic);
  }
}

class _Shortcut extends StatelessWidget {
  const _Shortcut({required this.icon, required this.label, required this.onTap, this.primary = false});

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final p = _Palette(context);
    return Column(
      children: [
        Material(
          color: primary ? p.accent : p.card,
          shape: const CircleBorder(),
          child: InkWell(
            onTap: onTap,
            customBorder: const CircleBorder(),
            child: SizedBox(
              width: 60,
              height: 60,
              child: Icon(icon, size: 24, color: primary ? p.onAccent : p.text),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(color: p.text, fontSize: 12.5, fontWeight: FontWeight.w600),
        ),
      ],
    );
  }
}

// ─────────────────────────── Big-number stats ───────────────────────────

class _StatShell extends StatelessWidget {
  const _StatShell({required this.child, this.onTap});

  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = _Palette(context);
    return Material(
      color: p.card,
      borderRadius: BorderRadius.circular(24),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(24),
        child: Padding(padding: const EdgeInsets.all(16), child: child),
      ),
    );
  }
}

class _BatteryStat extends StatelessWidget {
  const _BatteryStat({required this.percent, required this.date, required this.onTap});

  final int? percent;
  final String? date;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = _Palette(context);
    final s = _BatteryStatus.of(percent, date, p);
    final value = s.percent;
    // One block per 10 %.
    final int filled = value == null ? 0 : (value / 10).round().clamp(value > 0 ? 1 : 0, 10).toInt();

    return _StatShell(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text('Battery health', style: TextStyle(color: p.muted, fontSize: 13, fontWeight: FontWeight.w500)),
              ),
              Icon(Icons.battery_charging_full_rounded, size: 16, color: value == null ? p.faint : s.color),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                value == null ? 'N/A' : '$value',
                style: TextStyle(
                  color: value == null ? p.faint : p.text,
                  fontSize: 34,
                  fontWeight: FontWeight.w700,
                  height: 1,
                  letterSpacing: -1,
                ),
              ),
              if (value != null) ...[
                const SizedBox(width: 3),
                Padding(
                  padding: const EdgeInsets.only(bottom: 3),
                  child: Text('%', style: TextStyle(color: p.muted, fontSize: 15, fontWeight: FontWeight.w700)),
                ),
              ],
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              for (int i = 0; i < 10; i++) ...[
                Expanded(
                  child: Container(
                    height: 16,
                    decoration: BoxDecoration(
                      color: i < filled ? s.color : p.cardAlt,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
                if (i < 9) const SizedBox(width: 3),
              ],
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Container(width: 7, height: 7, decoration: BoxDecoration(color: s.color, shape: BoxShape.circle)),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  s.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: p.text, fontSize: 12.5, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            s.body,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: p.muted, fontSize: 11.5, height: 1.3),
          ),
        ],
      ),
    );
  }
}

class _ReportsStat extends StatelessWidget {
  const _ReportsStat({required this.count, required this.latestLabel, required this.onTap});

  final int count;
  final String latestLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = _Palette(context);
    return _StatShell(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text('Health reports', style: TextStyle(color: p.muted, fontSize: 13, fontWeight: FontWeight.w500)),
              ),
              Icon(Icons.north_east_rounded, size: 16, color: p.faint),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            '$count',
            style: TextStyle(color: p.text, fontSize: 34, fontWeight: FontWeight.w700, height: 1, letterSpacing: -1),
          ),
          const SizedBox(height: 12),
          Container(
            height: 16,
            alignment: Alignment.centerLeft,
            child: Row(
              children: [
                for (int i = 0; i < (count > 6 ? 6 : count); i++) ...[
                  Container(
                    width: 16,
                    height: 16,
                    decoration: BoxDecoration(color: p.accent.withValues(alpha: 0.85 - i * 0.1), borderRadius: BorderRadius.circular(4)),
                    child: Icon(Icons.description_rounded, size: 10, color: p.onAccent),
                  ),
                  const SizedBox(width: 3),
                ],
                if (count == 0)
                  Container(
                    width: 16,
                    height: 16,
                    decoration: BoxDecoration(color: p.cardAlt, borderRadius: BorderRadius.circular(4)),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Text(
            count == 0 ? 'None yet' : 'Latest report',
            style: TextStyle(color: p.text, fontSize: 12.5, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 2),
          Text(
            count == 0 ? 'Book a check-up to get one.' : (latestLabel.isEmpty ? 'Recent scan' : latestLabel),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: p.muted, fontSize: 11.5, height: 1.3),
          ),
        ],
      ),
    );
  }
}

class _CarImageViewer extends StatelessWidget {
  const _CarImageViewer({required this.url, required this.title});

  final String url;
  final String title;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                onTap: () => Navigator.of(context).pop(),
                child: InteractiveViewer(
                  minScale: 1,
                  maxScale: 4,
                  child: Center(
                    child: Hero(
                      tag: 'my-ev-car-$url',
                      child: CachedNetworkImage(
                        imageUrl: url,
                        fit: BoxFit.contain,
                        placeholder: (_, __) => const SizedBox.shrink(),
                        errorWidget: (_, __, ___) =>
                            const Icon(Icons.broken_image_outlined, color: Colors.white54, size: 48),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              left: 20,
              right: 64,
              top: 16,
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800),
              ),
            ),
            Positioned(
              right: 8,
              top: 4,
              child: IconButton(
                tooltip: 'Close',
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close_rounded, color: Colors.white),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 20,
              child: Text(
                'Pinch to zoom',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white.withValues(alpha: 0.6), fontSize: 12),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────── Section header ───────────────────────────

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.title,
    this.subtitle,
    this.count,
  });

  final String title;
  final String? subtitle;
  final int? count;

  @override
  Widget build(BuildContext context) {
    final p = _Palette(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Flexible(
              child: Text(
                title,
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 18,
                  color: p.text,
                  letterSpacing: -0.2,
                ),
              ),
            ),
            if (count != null) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: p.accent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  '$count',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: p.accent),
                ),
              ),
            ],
          ],
        ),
        if (subtitle != null && subtitle!.isNotEmpty) ...[
          const SizedBox(height: 3),
          Text(
            subtitle!,
            style: TextStyle(fontSize: 13, color: p.muted, height: 1.35),
          ),
        ],
      ],
    );
  }
}

// ─────────────────────────── Latest report ───────────────────────────

class _LatestReportCard extends StatelessWidget {
  const _LatestReportCard({
    required this.report,
    required this.dateLabel,
    required this.onOpen,
  });

  final DiagnoseReportModel report;
  final String dateLabel;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final p = _Palette(context);
    final title = report.title?.trim().isNotEmpty == true
        ? report.title!.trim()
        : 'EV diagnostic health scan';

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onOpen,
        borderRadius: BorderRadius.circular(22),
        child: Ink(
          decoration: BoxDecoration(
            color: p.card,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: p.accent.withValues(alpha: p.isDark ? 0.35 : 0.25)),
            boxShadow: p.shadow,
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 52,
                      height: 52,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [_kGreen500, _kGreen700],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: const Icon(Icons.picture_as_pdf_rounded, color: Colors.white, size: 26),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 7,
                                height: 7,
                                decoration: BoxDecoration(color: p.accent, shape: BoxShape.circle),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                'LATEST REPORT',
                                style: TextStyle(
                                  color: p.accent,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 1.0,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 5),
                          Text(
                            title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              color: p.text,
                              fontSize: 16,
                              height: 1.25,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              Icon(Icons.event_rounded, size: 14, color: p.muted),
                              const SizedBox(width: 5),
                              Text(
                                dateLabel.isNotEmpty ? dateLabel : 'Recent scan',
                                style: TextStyle(color: p.muted, fontWeight: FontWeight.w600, fontSize: 12.5),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (report.notes?.trim().isNotEmpty == true) ...[
                  const SizedBox(height: 14),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: p.cardAlt,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Text(
                      report.notes!.trim(),
                      maxLines: 4,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: p.muted, height: 1.45, fontSize: 13),
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: onOpen,
                    style: FilledButton.styleFrom(
                      backgroundColor: p.accent,
                      foregroundColor: p.onAccent,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    icon: const Icon(Icons.visibility_outlined, size: 19),
                    label: const Text('View report', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ).animate().fadeIn(delay: 80.ms, duration: 350.ms).slideY(begin: 0.06, curve: Curves.easeOut);
  }
}

// ─────────────────────────── Earlier reports (timeline) ───────────────────────────

class _HistoryReportTile extends StatelessWidget {
  const _HistoryReportTile({
    required this.report,
    required this.index,
    required this.isLast,
    required this.dateLabel,
    required this.onOpen,
  });

  final DiagnoseReportModel report;
  final int index;
  final bool isLast;
  final String dateLabel;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final p = _Palette(context);
    final title = report.title?.trim().isNotEmpty == true
        ? report.title!.trim()
        : 'Scan report #${index + 1}';

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 24,
            child: Column(
              children: [
                const SizedBox(height: 22),
                Container(
                  width: 11,
                  height: 11,
                  decoration: BoxDecoration(
                    color: p.bg,
                    shape: BoxShape.circle,
                    border: Border.all(color: p.accent, width: 2.5),
                  ),
                ),
                if (!isLast)
                  Expanded(
                    child: Container(width: 2, color: p.border),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: isLast ? 0 : 10),
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: onOpen,
                  borderRadius: BorderRadius.circular(16),
                  child: Ink(
                    padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
                    decoration: BoxDecoration(
                      color: p.card,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: p.border),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.picture_as_pdf_outlined, color: p.muted, size: 20),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: p.text),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                dateLabel.isNotEmpty ? dateLabel : 'Earlier scan',
                                style: TextStyle(color: p.muted, fontSize: 12),
                              ),
                            ],
                          ),
                        ),
                        Icon(Icons.chevron_right_rounded, size: 20, color: p.faint),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────── Empty state ───────────────────────────

class _EmptyState extends StatelessWidget {
  const _EmptyState({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.actionLabel,
    this.actionIcon,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String? actionLabel;
  final IconData? actionIcon;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final p = _Palette(context);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 24),
      decoration: BoxDecoration(
        color: p.card,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: p.border),
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: p.accent.withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 30, color: p.accent),
          ),
          const SizedBox(height: 14),
          Text(
            title,
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: p.text),
          ),
          const SizedBox(height: 6),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: TextStyle(color: p.muted, height: 1.45, fontSize: 13),
          ),
          if (onAction != null) ...[
            const SizedBox(height: 18),
            OutlinedButton.icon(
              onPressed: onAction,
              style: OutlinedButton.styleFrom(
                foregroundColor: p.accent,
                side: BorderSide(color: p.accent.withValues(alpha: 0.6)),
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              icon: Icon(actionIcon ?? Icons.build_circle_outlined, size: 18),
              label: Text(
                actionLabel ?? 'Request an inspection',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ],
      ),
    ).animate().fadeIn(duration: 350.ms);
  }
}

// ─────────────────────────── Add / edit form ───────────────────────────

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

  InputDecoration _fieldDecoration(
    _Palette p, {
    required String label,
    required String hint,
    required IconData icon,
  }) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      prefixIcon: Icon(icon, size: 20, color: p.accent),
      hintStyle: TextStyle(color: p.faint, fontSize: 14),
      labelStyle: TextStyle(color: p.muted, fontSize: 14, fontWeight: FontWeight.w500),
      floatingLabelStyle: TextStyle(color: p.accent, fontSize: 13, fontWeight: FontWeight.w700),
      filled: true,
      fillColor: p.cardAlt,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: p.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: p.accent, width: 1.6),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: p.cs.error.withValues(alpha: 0.6)),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: p.cs.error, width: 1.6),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = _Palette(context);
    final yearNow = DateTime.now().year;
    final inputStyle = TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: p.text);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: p.card,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: p.border),
        boxShadow: p.shadow,
      ),
      child: Form(
        key: formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextFormField(
              controller: makeController,
              style: inputStyle,
              decoration: _fieldDecoration(p,
                  label: 'Brand',
                  hint: 'e.g. BYD, Tesla, Hyundai',
                  icon: Icons.verified_outlined),
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.next,
              validator: (v) => (v == null || v.trim().isEmpty)
                  ? 'Please enter the brand'
                  : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: modelController,
              style: inputStyle,
              decoration: _fieldDecoration(p,
                  label: 'Model',
                  hint: 'e.g. Atto 3, Model 3, Ioniq 5',
                  icon: Icons.directions_car_rounded),
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.next,
              onChanged: (_) => onModelChanged(),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'Please enter the model' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: yearController,
              style: inputStyle,
              decoration: _fieldDecoration(p,
                  label: 'Year (optional)',
                  hint: '$yearNow',
                  icon: Icons.calendar_today_rounded),
              keyboardType: TextInputType.number,
              validator: (v) {
                if (v == null || v.trim().isEmpty) return null;
                final y = int.tryParse(v.trim());
                if (y == null || y < 1990 || y > yearNow + 1) {
                  return 'Enter a year between 1990 and ${yearNow + 1}';
                }
                return null;
              },
            ),

            if (logos.isNotEmpty) ...[
              const SizedBox(height: 18),
              Row(
                children: [
                  Text(
                    'Brand logo',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: p.text),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Matched from the brand name',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: p.faint),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: 48,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  physics: const BouncingScrollPhysics(),
                  itemCount: logos.length + 1,
                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                  itemBuilder: (context, i) {
                    if (i == 0) {
                      final isSelected = selectedLogoId == null;
                      return _LogoChoice(
                        label: 'None',
                        logoUrl: '',
                        isSelected: isSelected,
                        onTap: () => onLogoChanged(null),
                      );
                    }
                    final logo = logos[i - 1];
                    return _LogoChoice(
                      label: logo.name,
                      logoUrl: imageUrl(logo.logoUrl),
                      isSelected: selectedLogoId == logo.id,
                      onTap: () => onLogoChanged(logo.id),
                    );
                  },
                ),
              ),
            ],

            const SizedBox(height: 22),
            SizedBox(
              width: double.infinity,
              height: 52,
              child: FilledButton(
                onPressed: saving ? null : onSave,
                style: FilledButton.styleFrom(
                  backgroundColor: p.accent,
                  foregroundColor: p.onAccent,
                  disabledBackgroundColor: p.accent.withValues(alpha: 0.5),
                  disabledForegroundColor: p.onAccent.withValues(alpha: 0.8),
                  padding: EdgeInsets.zero,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  elevation: 0,
                  textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                ),
                child: saving
                    ? SizedBox(
                        height: 22,
                        width: 22,
                        child: CircularProgressIndicator(strokeWidth: 2.5, color: p.onAccent),
                      )
                    : const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.check_rounded, size: 20),
                          SizedBox(width: 8),
                          Text('Save EV'),
                        ],
                      ),
              ),
            ),

            if (onCancel != null) ...[
              const SizedBox(height: 6),
              SizedBox(
                width: double.infinity,
                height: 44,
                child: TextButton(
                  onPressed: saving ? null : onCancel,
                  style: TextButton.styleFrom(
                    foregroundColor: p.muted,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  child: const Text('Cancel', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _LogoChoice extends StatelessWidget {
  const _LogoChoice({
    required this.label,
    required this.logoUrl,
    required this.isSelected,
    required this.onTap,
  });

  final String label;
  final String logoUrl;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = _Palette(context);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: isSelected ? p.accent.withValues(alpha: p.isDark ? 0.18 : 0.1) : p.cardAlt,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isSelected ? p.accent : p.border,
              width: isSelected ? 1.6 : 1,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (logoUrl.isNotEmpty) ...[
                Container(
                  width: 30,
                  height: 30,
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: BrandLogoImage(url: logoUrl, width: 24, height: 24, fit: BoxFit.contain),
                ),
                const SizedBox(width: 8),
              ] else if (isSelected) ...[
                Icon(Icons.check_rounded, size: 16, color: p.accent),
                const SizedBox(width: 4),
              ],
              Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                  color: isSelected ? p.accent : p.text,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────── In-app PDF viewer ───────────────────────────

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
    final p = _Palette(context);

    return Scaffold(
      backgroundColor: p.bg,
      appBar: AppBar(
        backgroundColor: p.bg,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        foregroundColor: p.text,
        centerTitle: false,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              widget.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: p.text),
            ),
            Text(
              'Diagnostic report',
              style: TextStyle(fontSize: 12, color: p.muted, fontWeight: FontWeight.w500),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.zoom_out_rounded),
            tooltip: 'Zoom out',
            onPressed: () => _pdfViewerController.zoomLevel =
                (_pdfViewerController.zoomLevel - 0.25).clamp(1.0, 3.0),
          ),
          IconButton(
            icon: const Icon(Icons.zoom_in_rounded),
            tooltip: 'Zoom in',
            onPressed: () => _pdfViewerController.zoomLevel =
                (_pdfViewerController.zoomLevel + 0.25).clamp(1.0, 3.0),
          ),
          IconButton(
            icon: const Icon(Icons.open_in_new_rounded),
            tooltip: 'Open in browser',
            onPressed: () async {
              await launchAllowedUrl(widget.url);
            },
          ),
          const SizedBox(width: 4),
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
            Container(
              color: p.bg,
              alignment: Alignment.center,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(color: p.accent),
                  const SizedBox(height: 16),
                  Text(
                    'Loading report…',
                    style: TextStyle(color: p.muted, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
          if (_hasError)
            Container(
              color: p.bg,
              alignment: Alignment.center,
              padding: const EdgeInsets.all(32),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: p.cs.error.withValues(alpha: 0.1),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(Icons.picture_as_pdf_outlined, size: 40, color: p.cs.error),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Could not open this report',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17, color: p.text),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'You can still view it in your browser.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: p.muted),
                  ),
                  const SizedBox(height: 20),
                  FilledButton.icon(
                    onPressed: () async {
                      await launchAllowedUrl(widget.url);
                    },
                    icon: const Icon(Icons.open_in_new_rounded),
                    label: const Text('Open in browser'),
                    style: FilledButton.styleFrom(
                      backgroundColor: p.accent,
                      foregroundColor: p.onAccent,
                      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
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

// ─────────────────────────── Transfer EV sheet ───────────────────────────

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
  final _phoneCodeController = TextEditingController(text: '+251');
  final _phoneController = TextEditingController();
  bool _transferring = false;
  String? _errorMsg;

  @override
  void initState() {
    super.initState();
    _selectedVehicle = widget.initialVehicle;
  }

  @override
  void dispose() {
    _phoneCodeController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  Future<void> _executeTransfer() async {
    var rawPhone = _phoneController.text.trim();
    if (rawPhone.isEmpty) {
      setState(() => _errorMsg = 'Please enter the recipient\'s phone number');
      return;
    }

    var phoneCode = _phoneCodeController.text.trim();
    if (phoneCode.isNotEmpty && !phoneCode.startsWith('+')) {
      phoneCode = '+$phoneCode';
    }

    String fullPhone;
    if (rawPhone.startsWith('+')) {
      fullPhone = rawPhone;
    } else {
      if (rawPhone.startsWith('0') && phoneCode.isNotEmpty) {
        rawPhone = rawPhone.substring(1);
      }
      fullPhone = '$phoneCode$rawPhone';
    }

    if (_selectedVehicle.id == null) return;

    setState(() {
      _transferring = true;
      _errorMsg = null;
    });

    try {
      final success = await ref.read(myCarServiceProvider).createTransferRequest(
            vehicleId: _selectedVehicle.id!,
            phone: fullPhone,
          );

      if (success && mounted) {
        Navigator.pop(context);
        ref.invalidate(myCarProvider);
        final userId = ref.read(authProvider).user?.id;
        if (userId != null && userId > 0) {
          await ref.read(notificationProvider.notifier).refreshUnreadCount(userId);
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Row(
              children: [
                Icon(Icons.check_circle_rounded, color: Colors.white, size: 20),
                SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Transfer request sent. Waiting for the recipient to accept.',
                    style: TextStyle(fontWeight: FontWeight.w600),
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

  InputDecoration _decoration(_Palette p, {String? hint, Widget? prefixIcon}) {
    return InputDecoration(
      hintText: hint,
      hintStyle: TextStyle(color: p.faint),
      prefixIcon: prefixIcon,
      filled: true,
      fillColor: p.cardAlt,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: p.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: p.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: p.accent, width: 1.6),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = _Palette(context);
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final labelStyle = TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5, color: p.text);

    return Container(
      padding: EdgeInsets.fromLTRB(20, 12, 20, 20 + bottomInset),
      decoration: BoxDecoration(
        color: p.sheet,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: SafeArea(
        top: false,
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
                    color: p.faint.withValues(alpha: 0.5),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      color: p.accent.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(Icons.swap_horiz_rounded, color: p.accent, size: 24),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Transfer EV',
                          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 19, color: p.text),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Send this EV and its reports to the new owner',
                          style: TextStyle(fontSize: 12.5, color: p.muted),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: Icon(Icons.close_rounded, color: p.muted),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: p.accent.withValues(alpha: 0.07),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: p.accent.withValues(alpha: 0.2)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.info_outline_rounded, size: 18, color: p.accent),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'The recipient must have an EVTOPIA account with this phone number. The EV moves to their garage once they accept.',
                        style: TextStyle(fontSize: 12.5, color: p.muted, height: 1.4),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),

              Text('EV to transfer', style: labelStyle),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
                decoration: BoxDecoration(
                  color: p.cardAlt,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: p.border),
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<VehicleInfo>(
                    value: widget.vehicles.any((v) => v.id == _selectedVehicle.id)
                        ? widget.vehicles.firstWhere((v) => v.id == _selectedVehicle.id)
                        : widget.vehicles.first,
                    isExpanded: true,
                    borderRadius: BorderRadius.circular(14),
                    dropdownColor: p.sheet,
                    icon: Icon(Icons.expand_more_rounded, color: p.muted),
                    items: widget.vehicles.map((v) {
                      return DropdownMenuItem<VehicleInfo>(
                        value: v,
                        child: Row(
                          children: [
                            Icon(Icons.electric_car_rounded, size: 18, color: p.accent),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                v.displayName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontWeight: FontWeight.w600, color: p.text),
                              ),
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                    onChanged: (val) {
                      if (val != null) {
                        setState(() {
                          _selectedVehicle = val;
                          _errorMsg = null;
                        });
                      }
                    },
                  ),
                ),
              ),
              const SizedBox(height: 16),

              Text('Recipient phone number', style: labelStyle),
              const SizedBox(height: 8),
              Row(
                children: [
                  SizedBox(
                    width: 92,
                    child: TextField(
                      controller: _phoneCodeController,
                      keyboardType: TextInputType.phone,
                      textAlign: TextAlign.center,
                      style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15, color: p.text),
                      decoration: _decoration(p),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _phoneController,
                      keyboardType: TextInputType.phone,
                      style: TextStyle(fontSize: 15, color: p.text),
                      decoration: _decoration(
                        p,
                        hint: '912345678',
                        prefixIcon: Icon(Icons.phone_outlined, size: 20, color: p.muted),
                      ),
                      onSubmitted: (_) => _executeTransfer(),
                    ),
                  ),
                ],
              ),

              if (_errorMsg != null) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.red.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.red.withValues(alpha: 0.3)),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.error_outline_rounded, color: Colors.red.shade400, size: 18),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          _errorMsg!,
                          style: TextStyle(color: Colors.red.shade400, fontSize: 13, fontWeight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ),
                ),
              ],

              const SizedBox(height: 22),
              SizedBox(
                width: double.infinity,
                height: 52,
                child: FilledButton.icon(
                  onPressed: _transferring ? null : _executeTransfer,
                  style: FilledButton.styleFrom(
                    backgroundColor: p.accent,
                    foregroundColor: p.onAccent,
                    disabledBackgroundColor: p.accent.withValues(alpha: 0.55),
                    disabledForegroundColor: p.onAccent.withValues(alpha: 0.8),
                    padding: EdgeInsets.zero,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    elevation: 0,
                  ),
                  icon: _transferring
                      ? SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2, color: p.onAccent),
                        )
                      : const Icon(Icons.send_rounded, size: 19),
                  label: Text(
                    _transferring ? 'Sending request…' : 'Send transfer request',
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────── Incoming transfer card ───────────────────────────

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
    final p = _Palette(context);
    final t = widget.pendingTransfer;
    final details = [t.vehicleMake, t.vehicleModel, t.vehicleYear]
        .where((s) => s.trim().isNotEmpty)
        .join(' · ');

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: p.card,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: p.accent.withValues(alpha: 0.45), width: 1.4),
        boxShadow: [
          BoxShadow(
            color: _kGreen700.withValues(alpha: p.isDark ? 0.18 : 0.1),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: p.accent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  'ACTION NEEDED',
                  style: TextStyle(
                    color: p.accent,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.9,
                  ),
                ),
              ),
              const Spacer(),
              Icon(Icons.swap_horiz_rounded, color: p.accent, size: 22),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            '${t.senderName} wants to transfer an EV to you',
            style: TextStyle(fontWeight: FontWeight.w800, color: p.text, fontSize: 16.5, height: 1.25),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: p.cardAlt,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: p.accent.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(Icons.electric_car_rounded, color: p.accent, size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        t.vehicleName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontWeight: FontWeight.w700, color: p.text, fontSize: 14.5),
                      ),
                      if (details.isNotEmpty)
                        Text(
                          details,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: p.muted, fontSize: 12),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Text(
            'Accepting adds this EV and all its diagnostic reports to your garage.',
            style: TextStyle(color: p.muted, height: 1.4, fontSize: 12.5),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: _processing
                      ? null
                      : () {
                          setState(() => _processing = true);
                          widget.onDecline();
                        },
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.red.shade400,
                    side: BorderSide(color: Colors.red.shade400.withValues(alpha: 0.5)),
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  child: const Text('Decline', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: FilledButton.icon(
                  onPressed: _processing
                      ? null
                      : () {
                          setState(() => _processing = true);
                          widget.onAccept();
                        },
                  style: FilledButton.styleFrom(
                    backgroundColor: p.accent,
                    foregroundColor: p.onAccent,
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  icon: _processing
                      ? SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2, color: p.onAccent),
                        )
                      : const Icon(Icons.check_rounded, size: 19),
                  label: const Text('Accept transfer', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
                ),
              ),
            ],
          ),
        ],
      ),
    ).animate().fadeIn(duration: 350.ms).slideY(begin: 0.05, curve: Curves.easeOut);
  }
}


// ─────────────────────────── Battery health history ───────────────────────────

/// Every report of the car with its battery %, newest upload first.
/// Reports without a value show "N/A"; the change is compared with the
/// previous (older) report that has a value.
class _BatteryHistorySheet extends StatelessWidget {
  const _BatteryHistorySheet({
    required this.vehicleName,
    required this.reports,
    required this.onOpenReport,
    required this.onBook,
  });

  final String vehicleName;
  final List<DiagnoseReportModel> reports;
  final ValueChanged<DiagnoseReportModel> onOpenReport;
  final VoidCallback onBook;

  static DateTime? _uploaded(DiagnoseReportModel r) =>
      DateTime.tryParse(r.createdAt ?? '') ?? DateTime.tryParse(r.diagnoseDate ?? '');

  @override
  Widget build(BuildContext context) {
    final p = _Palette(context);
    final sorted = [...reports]
      ..sort((a, b) {
        final da = _uploaded(a), db = _uploaded(b);
        if (da == null && db == null) return b.id.compareTo(a.id);
        if (da == null) return 1;
        if (db == null) return -1;
        final c = db.compareTo(da);
        return c != 0 ? c : b.id.compareTo(a.id);
      });

    // Change vs. the next older report that has a value.
    int? changeAt(int i) {
      final now = sorted[i].batteryHealth;
      if (now == null) return null;
      for (var j = i + 1; j < sorted.length; j++) {
        final prev = sorted[j].batteryHealth;
        if (prev != null) return now - prev;
      }
      return null;
    }

    final current = sorted.isEmpty ? null : sorted.firstWhere(
          (r) => r.batteryHealth != null,
          orElse: () => sorted.first,
        );
    final currentValue = current?.batteryHealth;
    final status = _BatteryStatus.of(currentValue, current?.createdAt, p);
    // Chart: oldest → newest, last 8 reports.
    final chart = sorted.take(8).toList().reversed.toList();
    final maxH = MediaQuery.sizeOf(context).height * 0.85;

    return Container(
      constraints: BoxConstraints(maxHeight: maxH),
      decoration: BoxDecoration(
        color: p.sheet,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: EdgeInsets.fromLTRB(20, 12, 20, 16 + MediaQuery.paddingOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(color: p.faint.withValues(alpha: 0.4), borderRadius: BorderRadius.circular(2)),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(color: status.color.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(14)),
                child: Icon(Icons.battery_charging_full_rounded, color: currentValue == null ? p.faint : status.color),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Battery health history', style: TextStyle(color: p.text, fontSize: 18, fontWeight: FontWeight.w800)),
                    Text(vehicleName, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: p.muted, fontSize: 12.5)),
                  ],
                ),
              ),
              Text(
                currentValue == null ? 'N/A' : '$currentValue%',
                style: TextStyle(
                  color: currentValue == null ? p.faint : p.text,
                  fontSize: 26,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.8,
                ),
              ),
            ],
          ),

          if (sorted.isEmpty) ...[
            const SizedBox(height: 28),
            Icon(Icons.history_rounded, size: 40, color: p.faint),
            const SizedBox(height: 10),
            Text(
              'No reports yet',
              textAlign: TextAlign.center,
              style: TextStyle(color: p.text, fontSize: 16, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            Text(
              'Book a check-up and your battery health will appear here.',
              textAlign: TextAlign.center,
              style: TextStyle(color: p.muted, fontSize: 13),
            ),
            const SizedBox(height: 20),
          ] else ...[
            // Mini bar chart (N/A = short grey bar)
            const SizedBox(height: 18),
            Container(
              height: 118,
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
              decoration: BoxDecoration(color: p.card, borderRadius: BorderRadius.circular(18)),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (final r in chart)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            Text(
                              r.batteryHealth == null ? 'N/A' : '${r.batteryHealth}',
                              style: TextStyle(color: p.muted, fontSize: 10, fontWeight: FontWeight.w700),
                            ),
                            const SizedBox(height: 4),
                            Container(
                              height: r.batteryHealth == null ? 8 : (6 + 64 * r.batteryHealth! / 100),
                              decoration: BoxDecoration(
                                color: r.batteryHealth == null
                                    ? p.cardAlt
                                    : _BatteryStatus.of(r.batteryHealth, null, p).color,
                                borderRadius: BorderRadius.circular(6),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              _shortDate(_uploaded(r)),
                              maxLines: 1,
                              overflow: TextOverflow.clip,
                              style: TextStyle(color: p.faint, fontSize: 9.5),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: sorted.length,
                separatorBuilder: (_, __) => Divider(height: 1, color: p.border),
                itemBuilder: (context, i) {
                  final r = sorted[i];
                  final v = r.batteryHealth;
                  final change = changeAt(i);
                  final color = v == null ? p.faint : _BatteryStatus.of(v, null, p).color;
                  return InkWell(
                    onTap: () => onOpenReport(r),
                    borderRadius: BorderRadius.circular(12),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 2),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _monthDayYear(r.createdAt ?? r.diagnoseDate).isNotEmpty
                                      ? _monthDayYear(r.createdAt ?? r.diagnoseDate)
                                      : 'Report',
                                  style: TextStyle(color: p.text, fontSize: 14, fontWeight: FontWeight.w700),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  (r.title ?? '').trim().isNotEmpty ? r.title!.trim() : 'Diagnose report',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(color: p.muted, fontSize: 12),
                                ),
                              ],
                            ),
                          ),
                          if (i == 0)
                            Container(
                              margin: const EdgeInsets.only(right: 8),
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                              decoration: BoxDecoration(
                                color: p.accent.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text('Latest', style: TextStyle(color: p.accent, fontSize: 10.5, fontWeight: FontWeight.w800)),
                            ),
                          if (change != null)
                            Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    change > 0
                                        ? Icons.arrow_upward_rounded
                                        : (change < 0 ? Icons.arrow_downward_rounded : Icons.remove_rounded),
                                    size: 14,
                                    color: change > 0
                                        ? p.accent
                                        : (change < 0 ? const Color(0xFFE5484D) : p.faint),
                                  ),
                                  Text(
                                    change == 0 ? '0' : '${change.abs()}',
                                    style: TextStyle(
                                      color: change > 0
                                          ? p.accent
                                          : (change < 0 ? const Color(0xFFE5484D) : p.faint),
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          Container(
                            constraints: const BoxConstraints(minWidth: 56),
                            alignment: Alignment.center,
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              color: color.withValues(alpha: v == null ? 0.12 : 0.14),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              v == null ? 'N/A' : '$v%',
                              style: TextStyle(color: v == null ? p.muted : color, fontSize: 13.5, fontWeight: FontWeight.w800),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 12),
          ],
          SizedBox(
            height: 52,
            child: FilledButton.icon(
              onPressed: onBook,
              style: FilledButton.styleFrom(
                backgroundColor: p.accent,
                foregroundColor: p.onAccent,
                elevation: 0,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              ),
              icon: const Icon(Icons.build_rounded, size: 19),
              label: const Text('Book a check-up', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
            ),
          ),
        ],
      ),
    );
  }

  static String _shortDate(DateTime? d) {
    if (d == null) return '';
    const m = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return '${m[d.month - 1]} ${d.day}';
  }
}

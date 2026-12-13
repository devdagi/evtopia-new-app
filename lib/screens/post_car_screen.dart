import 'dart:io';
import 'dart:math';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../core/constants/api_constants.dart';
import '../providers/auth_provider.dart';
import '../utils/force_refresh.dart';
import '../utils/image_url.dart';
import '../widgets/optimized_network_image.dart';
import '../widgets/skeleton_loader.dart';
import '../core/i18n/app_strings.dart';

const int _maxExtraImages = 7;

class _MyProductItem {
  final int id;
  final String name;
  final double price;
  final String thumbnail;
  final bool isApprove;
  final bool isActive;
  final String? declineReason;
  final int visitsCount;
  final int favoritesCount;

  _MyProductItem({
    required this.id,
    required this.name,
    required this.price,
    required this.thumbnail,
    required this.isApprove,
    required this.isActive,
    this.declineReason,
    this.visitsCount = 0,
    this.favoritesCount = 0,
  });

  static int _parseId(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }

  static int _parseInt(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }

  factory _MyProductItem.fromMap(Map<String, dynamic> m) {
    return _MyProductItem(
      id: _parseId(m['id']),
      name: m['name']?.toString() ?? '',
      price: (m['price'] as num?)?.toDouble() ?? 0,
      thumbnail: m['thumbnail']?.toString() ?? '',
      isApprove: m['is_approve'] as bool? ?? false,
      isActive: m['is_active'] as bool? ?? false,
      declineReason: m['decline_reason']?.toString(),
      visitsCount: _parseInt(m['visits_count']),
      favoritesCount: _parseInt(m['favorites_count']),
    );
  }
}

class PostCarScreen extends ConsumerStatefulWidget {
  const PostCarScreen({super.key});

  @override
  ConsumerState<PostCarScreen> createState() => _PostCarScreenState();
}

class _PostCarScreenState extends ConsumerState<PostCarScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _shortDesc = TextEditingController();
  final _description = TextEditingController();
  final _year = TextEditingController();
  final _kilometer = TextEditingController();
  final _drivingRange = TextEditingController();
  final _batteryCapacity = TextEditingController();
  final _price = TextEditingController();
  final _code = TextEditingController(text: '${10000 + Random().nextInt(89999)}');

  List<String> _imagePaths = [];
  int? _driveTrainId;
  int? _categoryId;
  List<Map<String, dynamic>> _driveTrains = [];
  List<Map<String, dynamic>> _categories = [];
  bool _loading = false;
  bool _dataLoading = true;
  bool _isInitializing = true;
  String? _error;

  int _totalPosted = 0;
  int _approved = 0;
  int _pending = 0;
  int _declined = 0;
  String _listFilter = 'all'; // all, approved, pending, declined
  List<_MyProductItem> _myProducts = [];
  List<_MyProductItem> _popularProducts = [];
  List<_MyProductItem> _mostLikedProducts = [];
  int? _deletingId;
  _MyProductItem? _deleteTarget;
  bool _loadingList = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadStats();
      _loadMyProducts();
      _loadPopularProducts();
      _loadMostLikedProducts();
      _loadCreateData();
    });

    // Delay showing the heavy dashboard to allow smooth transition
    Future.delayed(const Duration(milliseconds: 350), () {
      if (mounted) setState(() => _isInitializing = false);
    });
  }

  @override
  void dispose() {
    _name.dispose();
    _shortDesc.dispose();
    _description.dispose();
    _year.dispose();
    _kilometer.dispose();
    _drivingRange.dispose();
    _batteryCapacity.dispose();
    _price.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _loadStats({bool forceRefresh = false}) async {
    final api = ref.read(apiClientProvider);
    try {
      final res = await api.dio.get(
        ApiConstants.userProductStatsPath,
        queryParameters: ForceRefresh.queryParams(forceRefresh: forceRefresh),
        options: ForceRefresh.dioOptions(forceRefresh: forceRefresh),
      );
      if (!mounted) return;
      final data = res.data?['data'];
      if (data != null) {
        setState(() {
          _totalPosted = data['total_posted'] as int? ?? 0;
          _approved = data['approved'] as int? ?? 0;
          _pending = data['pending'] as int? ?? 0;
          _declined = data['declined'] as int? ?? 0;
        });
      }
    } catch (_) {}
  }

  Future<void> _setListFilter(String filter) async {
    if (_listFilter == filter) return;
    setState(() {
      _listFilter = filter;
      _loadingList = true;
    });
    await _loadMyProducts();
    if (mounted) setState(() => _loadingList = false);
  }

  Future<void> _loadMyProducts({bool forceRefresh = false}) async {
    final api = ref.read(apiClientProvider);
    try {
      final res = await api.dio.get(
        ApiConstants.userProductMyProductsPath,
        queryParameters: ForceRefresh.queryParams(
          forceRefresh: forceRefresh,
          base: {'filter': _listFilter, 'per_page': 50},
        ),
        options: ForceRefresh.dioOptions(forceRefresh: forceRefresh),
      );
      if (!mounted) return;
      final list = res.data?['data']?['products'] as List? ?? [];
      setState(() {
        _myProducts = list.map((e) {
          final m = Map<String, dynamic>.from(e as Map);
          return _MyProductItem.fromMap(m);
        }).toList();
      });
    } catch (_) {}
  }

  Future<void> _loadPopularProducts({bool forceRefresh = false}) async {
    final api = ref.read(apiClientProvider);
    try {
      final res = await api.dio.get(
        ApiConstants.userProductMyProductsPath,
        queryParameters: ForceRefresh.queryParams(
          forceRefresh: forceRefresh,
          base: {'sort': 'popular', 'per_page': 10},
        ),
        options: ForceRefresh.dioOptions(forceRefresh: forceRefresh),
      );
      if (!mounted) return;
      final list = res.data?['data']?['products'] as List? ?? [];
      setState(() {
        _popularProducts = list.map((e) {
          final m = Map<String, dynamic>.from(e as Map);
          return _MyProductItem.fromMap(m);
        }).toList();
      });
    } catch (_) {}
  }

  Future<void> _loadMostLikedProducts({bool forceRefresh = false}) async {
    final api = ref.read(apiClientProvider);
    try {
      final res = await api.dio.get(
        ApiConstants.userProductMyProductsPath,
        queryParameters: ForceRefresh.queryParams(
          forceRefresh: forceRefresh,
          base: {'sort': 'most_liked', 'per_page': 10},
        ),
        options: ForceRefresh.dioOptions(forceRefresh: forceRefresh),
      );
      if (!mounted) return;
      final list = res.data?['data']?['products'] as List? ?? [];
      setState(() {
        _mostLikedProducts = list.map((e) {
          final m = Map<String, dynamic>.from(e as Map);
          return _MyProductItem.fromMap(m);
        }).toList();
      });
    } catch (_) {}
  }

  void _updateModal(VoidCallback fn, [StateSetter? modalSetState]) {
    setState(fn);
    if (modalSetState != null) modalSetState(fn);
  }

  Future<void> _loadCreateData({bool forceRefresh = false}) async {
    final api = ref.read(apiClientProvider);
    try {
      final res = await api.dio.get(
        ApiConstants.userProductCreateDataPath,
        queryParameters: ForceRefresh.queryParams(forceRefresh: forceRefresh),
        options: ForceRefresh.dioOptions(forceRefresh: forceRefresh),
      );
      if (!mounted) return;
      final data = res.data?['data'];
      if (data != null) {
        setState(() {
          _categories = List<Map<String, dynamic>>.from((data['categories'] as List? ?? []).map((e) => Map<String, dynamic>.from(e as Map)));
          _driveTrains = List<Map<String, dynamic>>.from((data['drive_trains'] as List? ?? []).map((e) => Map<String, dynamic>.from(e as Map)));
          if (_categories.isNotEmpty && _categoryId == null) _categoryId = _categories.first['id'] as int?;
        });
      }
    } catch (_) {}
    if (mounted) setState(() => _dataLoading = false);
  }

  Future<void> _pickImage(bool main, [StateSetter? modalSetState]) async {
    final picker = ImagePicker();
    const maxTotal = 1 + _maxExtraImages;

    // Replacing an existing cover: pick a single photo.
    if (main && _imagePaths.isNotEmpty) {
      final x = await picker.pickImage(source: ImageSource.gallery, imageQuality: 85);
      if (x == null || !mounted) return;
      if (!_imagePaths.contains(x.path)) {
        _updateModal(() => _imagePaths[0] = x.path, modalSetState);
      }
      return;
    }

    // Otherwise allow selecting several photos at once (first one becomes the
    // cover when there is none yet). Extra photos beyond the limit are ignored.
    final remaining = maxTotal - _imagePaths.length;
    if (remaining <= 0) return;
    List<XFile> picked;
    if (remaining == 1) {
      final x = await picker.pickImage(source: ImageSource.gallery, imageQuality: 85);
      picked = x == null ? const [] : [x];
    } else {
      picked = await picker.pickMultiImage(imageQuality: 85, limit: remaining);
    }
    if (picked.isEmpty || !mounted) return;

    final skipped = picked.length > remaining ? picked.length - remaining : 0;
    _updateModal(() {
      for (final x in picked.take(remaining)) {
        if (!_imagePaths.contains(x.path)) _imagePaths.add(x.path);
      }
      if (_imagePaths.length > maxTotal) {
        _imagePaths = _imagePaths.sublist(0, maxTotal);
      }
    }, modalSetState);

    if (skipped > 0 && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Only {max} photos allowed — {n} not added.'.trf({'max': maxTotal, 'n': skipped})),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  /// Move a photo (drag & drop). Index 0 is the cover.
  void _reorderImages(int oldIndex, int newIndex, [StateSetter? modalSetState]) {
    _updateModal(() {
      if (newIndex > oldIndex) newIndex -= 1;
      final item = _imagePaths.removeAt(oldIndex);
      _imagePaths.insert(newIndex, item);
    }, modalSetState);
  }

  /// Swap one photo for another from the gallery, keeping its position.
  Future<void> _replaceImage(int index, [StateSetter? modalSetState]) async {
    final x = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 85);
    if (x == null || !mounted || index >= _imagePaths.length) return;
    if (_imagePaths.contains(x.path)) return;
    _updateModal(() => _imagePaths[index] = x.path, modalSetState);
  }

  void _removeImage(int index, [StateSetter? modalSetState]) {
    _updateModal(() => _imagePaths.removeAt(index), modalSetState);
  }

  void _confirmDelete(_MyProductItem item) {
    setState(() => _deleteTarget = item);
  }

  Future<void> _doDelete() async {
    final item = _deleteTarget;
    if (item == null) return;
    setState(() => _deletingId = item.id);
    final api = ref.read(apiClientProvider);
    try {
      await api.dio.delete(ApiConstants.userProductDeletePath(item.id));
      if (!mounted) return;
      setState(() {
        _myProducts = _myProducts.where((p) => p.id != item.id).toList();
        _totalPosted = (_totalPosted - 1).clamp(0, 999999);
        if (item.declineReason != null && item.declineReason!.isNotEmpty) {
          _declined = (_declined - 1).clamp(0, 999999);
        } else if (item.isApprove && item.isActive) {
          _approved = (_approved - 1).clamp(0, 999999);
        } else {
          _pending = (_pending - 1).clamp(0, 999999);
        }
      });
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _deleteTarget = null;
      _deletingId = null;
    });
  }

  void _clearForm() {
    _name.clear();
    _shortDesc.clear();
    _description.clear();
    _year.clear();
    _kilometer.clear();
    _drivingRange.clear();
    _batteryCapacity.clear();
    _price.clear();
    _code.text = '${10000 + Random().nextInt(89999)}';
    _imagePaths = [];
    setState(() {});
  }

  Future<void> _submit([BuildContext? modalContext, StateSetter? modalSetState]) async {
    _updateModal(() => _error = null, modalSetState);
    if (!_formKey.currentState!.validate()) return;
    if (_imagePaths.isEmpty) {
      _updateModal(() => _error = 'Please add at least the main image (thumbnail).'.tr, modalSetState);
      return;
    }
    if (_categoryId == null && _categories.isNotEmpty) {
      _updateModal(() => _error = 'Please select a category.'.tr, modalSetState);
      return;
    }

    _updateModal(() => _loading = true, modalSetState);
    final api = ref.read(apiClientProvider);
    final formData = FormData.fromMap({
      'name': _name.text.trim(),
      'short_description': _shortDesc.text.trim(),
      'description': _description.text.trim(),
      'code': _code.text.trim(),
      'price': _price.text.trim(),
      'quantity': '1',
      'category': _categoryId.toString(),
      if (_driveTrainId != null) 'drive_train': _driveTrainId.toString(),
      if (_year.text.trim().isNotEmpty) 'year': _year.text.trim(),
      if (_kilometer.text.trim().isNotEmpty) 'kilometer': _kilometer.text.trim(),
      if (_drivingRange.text.trim().isNotEmpty) 'driving_range': _drivingRange.text.trim(),
      if (_batteryCapacity.text.trim().isNotEmpty) 'battery_capacity': _batteryCapacity.text.trim(),
    });
    formData.files.add(MapEntry('thumbnail', await MultipartFile.fromFile(_imagePaths.first)));
    for (int i = 1; i < _imagePaths.length && i <= _maxExtraImages; i++) {
      formData.files.add(MapEntry('additionThumbnail[${i - 1}]', await MultipartFile.fromFile(_imagePaths[i])));
    }

    try {
      final res = await api.dio.post(ApiConstants.userProductStorePath, data: formData);
      if (!mounted) return;
      final msg = res.data?['message']?.toString() ?? '';
      if (msg.toLowerCase().contains('success')) {
        _loadStats();
        _loadMyProducts();
        _clearForm();
        if (modalContext != null && modalContext.mounted && Navigator.canPop(modalContext)) {
          Navigator.pop(modalContext);
        }
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(msg.isNotEmpty ? msg : 'Product submitted successfully. Waiting for admin approval before it is published.'.tr),
              backgroundColor: Colors.green.shade700,
              behavior: SnackBarBehavior.floating,
              duration: const Duration(seconds: 4),
            ),
          );
        }
        return;
      }
      _updateModal(() => _error = msg.isNotEmpty ? msg : 'Failed to submit.'.tr, modalSetState);
    } catch (e) {
      if (!mounted) return;
      final String err = e is DioException
          ? (e.response?.data?['message']?.toString() ?? e.toString())
          : e.toString();
      _updateModal(() => _error = err.isNotEmpty ? err : 'Failed to submit.'.tr, modalSetState);
    } finally {
      if (mounted) _updateModal(() => _loading = false, modalSetState);
    }
  }

  void _openPublishModal() {
    _error = null;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (modalContext) {
        return StatefulBuilder(
          builder: (ctx, modalSetState) {
            final t = _Tone(context);
            final isDark = t.isDark;

            return Container(
              constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.92),
              decoration: BoxDecoration(
                color: t.bg,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
              ),
              child: Padding(
                padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const SizedBox(height: 10),
                    Container(
                      width: 42,
                      height: 4,
                      decoration: BoxDecoration(color: t.faint.withValues(alpha: 0.5), borderRadius: BorderRadius.circular(4)),
                    ),
                    // Header
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 14, 12, 10),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Post your EV'.tr,
                                  style: TextStyle(color: t.text, fontSize: 21, fontWeight: FontWeight.w800, letterSpacing: -0.4),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Fill in the details buyers look for'.tr,
                                  style: TextStyle(color: t.muted, fontSize: 13),
                                ),
                              ],
                            ),
                          ),
                          Material(
                            color: t.card,
                            shape: CircleBorder(side: BorderSide(color: t.line)),
                            child: InkWell(
                              onTap: () => Navigator.pop(modalContext),
                              customBorder: const CircleBorder(),
                              child: SizedBox(width: 40, height: 40, child: Icon(Icons.close_rounded, size: 20, color: t.text)),
                            ),
                          ),
                        ],
                      ),
                    ),
                    // Form
                    Flexible(
                      child: SingleChildScrollView(
                        physics: const BouncingScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
                        child: Form(
                          key: _formKey,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (_error != null) _ErrorContainer(message: _error!),

                              // 1 · Photos
                              _FormGroup(
                                step: 1,
                                title: 'Photos'.tr,
                                hint: _imagePaths.length > 1
                                    ? 'Hold & drag to reorder · first photo is the cover'.tr
                                    : 'Select several at once · first is the cover · up to {n}'.trf({'n': 1 + _maxExtraImages}),
                                children: [
                                  // Press and hold a photo, then drag to reorder.
                                  // The first photo is always the cover.
                                  SizedBox(
                                    height: 122,
                                    child: ReorderableListView.builder(
                                      scrollDirection: Axis.horizontal,
                                      physics: const BouncingScrollPhysics(),
                                      buildDefaultDragHandles: false,
                                      proxyDecorator: (child, index, animation) => Material(
                                        color: Colors.transparent,
                                        child: ScaleTransition(
                                          scale: Tween<double>(begin: 1, end: 1.06).animate(animation),
                                          child: child,
                                        ),
                                      ),
                                      itemCount: _imagePaths.length,
                                      onReorder: (oldIndex, newIndex) => _reorderImages(oldIndex, newIndex, modalSetState),
                                      itemBuilder: (context, i) => ReorderableDelayedDragStartListener(
                                        key: ValueKey('photo_${_imagePaths[i]}'),
                                        index: i,
                                        child: _ImagePickerTile(
                                          path: _imagePaths[i],
                                          onTap: () => _replaceImage(i, modalSetState),
                                          onRemove: () => _removeImage(i, modalSetState),
                                          label: i == 0 ? 'Cover'.tr : 'Photo {n}'.trf({'n': i + 1}),
                                          isMain: i == 0,
                                        ),
                                      ),
                                      footer: _imagePaths.length < 1 + _maxExtraImages
                                          ? _ImagePickerTile(
                                              path: null,
                                              onTap: () => _pickImage(_imagePaths.isEmpty, modalSetState),
                                              label: _imagePaths.isEmpty ? 'Cover'.tr : 'Add'.tr,
                                              isMain: _imagePaths.isEmpty,
                                            )
                                          : null,
                                    ),
                                  ),
                                ],
                              ),

                              // 2 · Details
                              _FormGroup(
                                step: 2,
                                title: 'Details'.tr,
                                children: [
                                  TextFormField(
                                    controller: _name,
                                    decoration: _inputDecoration('Vehicle title *'.tr, Icons.drive_file_rename_outline_rounded),
                                    validator: (v) => v == null || v.isEmpty ? 'Required'.tr : null,
                                  ),
                                  const SizedBox(height: 12),
                                  TextFormField(
                                    controller: _shortDesc,
                                    decoration: _inputDecoration('Short description *'.tr, Icons.short_text_rounded),
                                    maxLines: 2,
                                    validator: (v) => v == null || v.isEmpty ? 'Required'.tr : null,
                                  ),
                                  const SizedBox(height: 12),
                                  TextFormField(
                                    controller: _description,
                                    decoration: _inputDecoration('Full description & condition *'.tr, Icons.article_outlined),
                                    maxLines: 4,
                                    validator: (v) => v == null || v.isEmpty ? 'Required'.tr : null,
                                  ),
                                ],
                              ),

                              // 3 · Specs
                              _FormGroup(
                                step: 3,
                                title: 'Specifications'.tr,
                                children: [
                                  if (_categories.isNotEmpty) ...[
                                    DropdownButtonFormField<int>(
                                      initialValue: _categoryId,
                                      isExpanded: true,
                                      dropdownColor: t.sheet,
                                      borderRadius: BorderRadius.circular(16),
                                      decoration: _inputDecoration('Category *'.tr, Icons.category_outlined),
                                      items: _categories
                                          .map((c) => DropdownMenuItem(value: c['id'] as int?, child: Text(c['name']?.toString() ?? '')))
                                          .toList(),
                                      onChanged: (v) => _updateModal(() => _categoryId = v, modalSetState),
                                      validator: (v) => v == null ? 'Select category'.tr : null,
                                    ),
                                    const SizedBox(height: 12),
                                  ],
                                  if (_driveTrains.isNotEmpty) ...[
                                    DropdownButtonFormField<int>(
                                      initialValue: _driveTrainId,
                                      isExpanded: true,
                                      dropdownColor: t.sheet,
                                      borderRadius: BorderRadius.circular(16),
                                      decoration: _inputDecoration('Drive train'.tr, Icons.settings_input_component_outlined),
                                      items: [
                                        DropdownMenuItem(value: null, child: Text('Select drive train'.tr)),
                                        ..._driveTrains.map(
                                          (d) => DropdownMenuItem(value: d['id'] as int?, child: Text(d['name']?.toString() ?? '')),
                                        ),
                                      ],
                                      onChanged: (v) => _updateModal(() => _driveTrainId = v, modalSetState),
                                    ),
                                    const SizedBox(height: 12),
                                  ],
                                  Row(
                                    children: [
                                      Expanded(
                                        child: TextFormField(
                                          controller: _year,
                                          decoration: _inputDecoration('Year'.tr, Icons.calendar_today_rounded),
                                          keyboardType: TextInputType.number,
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: TextFormField(
                                          controller: _kilometer,
                                          decoration: _inputDecoration('Mileage (km)'.tr, Icons.speed_rounded),
                                          keyboardType: TextInputType.number,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 12),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: TextFormField(
                                          controller: _drivingRange,
                                          decoration: _inputDecoration('Range (km)'.tr, Icons.route_rounded),
                                          keyboardType: TextInputType.number,
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: TextFormField(
                                          controller: _batteryCapacity,
                                          decoration: _inputDecoration('Battery (kWh)'.tr, Icons.battery_charging_full_rounded),
                                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),

                              // 4 · Price
                              _FormGroup(
                                step: 4,
                                title: 'Price'.tr,
                                children: [
                                  TextFormField(
                                    controller: _price,
                                    decoration: _inputDecoration('Price (ETB) *'.tr, Icons.payments_outlined),
                                    keyboardType: TextInputType.number,
                                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: t.accent),
                                    validator: (v) => v == null || v.isEmpty ? 'Required'.tr : null,
                                  ),
                                  const SizedBox(height: 12),
                                  TextFormField(
                                    controller: _code,
                                    readOnly: true,
                                    decoration: _inputDecoration('Listing code (auto)'.tr, Icons.qr_code_rounded).copyWith(
                                      suffixIcon: Icon(Icons.lock_outline_rounded, size: 18, color: t.faint),
                                    ),
                                  ),
                                ],
                              ),
                              Row(
                                children: [
                                  Icon(Icons.verified_user_outlined, size: 15, color: t.muted),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      'Your listing is reviewed by Evtopia before it is published.'.tr,
                                      style: TextStyle(color: t.muted, fontSize: 12),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    // Sticky publish button
                    Container(
                      padding: EdgeInsets.fromLTRB(16, 10, 16, 12 + MediaQuery.paddingOf(ctx).bottom),
                      decoration: BoxDecoration(
                        color: t.card,
                        border: Border(top: BorderSide(color: t.line)),
                      ),
                      child: SizedBox(
                        height: 54,
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed: _loading ? null : () => _submit(modalContext, modalSetState),
                          style: FilledButton.styleFrom(
                            backgroundColor: t.accent,
                            foregroundColor: t.onAccent,
                            disabledBackgroundColor: t.accent.withValues(alpha: 0.5),
                            elevation: 0,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                          ),
                          icon: _loading
                              ? SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(strokeWidth: 2.4, color: isDark ? Colors.black : Colors.white),
                                )
                              : const Icon(Icons.publish_rounded),
                          label: Text(
                            _loading ? 'Publishing…' : 'Publish listing'.tr,
                            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _refreshAll() async {
    await ForceRefresh.clearImageCaches();
    await _loadStats(forceRefresh: true);
    await _loadMyProducts(forceRefresh: true);
    await _loadPopularProducts(forceRefresh: true);
    await _loadMostLikedProducts(forceRefresh: true);
    await _loadCreateData(forceRefresh: true);
  }

  @override
  Widget build(BuildContext context) {
    final t = _Tone(context);
    final topPad = MediaQuery.paddingOf(context).top;
    final listTitle = switch (_listFilter) {
      'approved' => 'Approved listings'.tr,
      'pending' => 'Pending review'.tr,
      'declined' => 'Declined listings'.tr,
      _ => 'My listings'.tr,
    };

    return Scaffold(
      backgroundColor: t.bg,
      body: Column(
        children: [
          // Header
          Padding(
            padding: EdgeInsets.fromLTRB(16, topPad + 10, 16, 8),
            child: Row(
              children: [
                if (Navigator.canPop(context)) ...[
                  _RoundBtn(icon: Icons.arrow_back_rounded, tooltip: 'Back'.tr, onTap: () => Navigator.of(context).maybePop()),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Sell your EV'.tr, style: TextStyle(color: t.text, fontSize: 23, fontWeight: FontWeight.w800, letterSpacing: -0.6)),
                      Text('Post and manage your listings'.tr, style: TextStyle(color: t.muted, fontSize: 12.5)),
                    ],
                  ),
                ),
                _RoundBtn(icon: Icons.sync_rounded, tooltip: 'Refresh'.tr, onTap: _refreshAll),
              ],
            ),
          ),
          Expanded(
            child: (_dataLoading || _isInitializing)
                ? const SkeletonPostCar()
                : RefreshIndicator(
                    onRefresh: _refreshAll,
                    color: t.accent,
                    child: ListView(
                      physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
                      padding: EdgeInsets.fromLTRB(16, 8, 16, 32 + MediaQuery.paddingOf(context).bottom),
                      children: [
                        _SellHero(onPost: _openPublishModal),
                        const SizedBox(height: 22),

                        // Status tiles (tap to filter)
                        Row(
                          children: [
                            Expanded(
                              child: _StatItem(
                                label: 'Total'.tr,
                                value: _totalPosted,
                                color: t.text,
                                selected: _listFilter == 'all',
                                onTap: () => _setListFilter('all'),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: _StatItem(
                                label: 'Approved'.tr,
                                value: _approved,
                                color: t.accent,
                                selected: _listFilter == 'approved',
                                onTap: () => _setListFilter('approved'),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: _StatItem(
                                label: 'Pending'.tr,
                                value: _pending,
                                color: const Color(0xFFE2A21B),
                                selected: _listFilter == 'pending',
                                onTap: () => _setListFilter('pending'),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: _StatItem(
                                label: 'Declined'.tr,
                                value: _declined,
                                color: const Color(0xFFE5484D),
                                selected: _listFilter == 'declined',
                                onTap: () => _setListFilter('declined'),
                              ),
                            ),
                          ],
                        ),

                        // My listings
                        _SectionHeader(title: listTitle, count: _loadingList ? null : _myProducts.length),
                        if (_loadingList)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 28),
                            child: Center(child: CircularProgressIndicator(color: t.accent, strokeWidth: 2.5)),
                          )
                        else if (_myProducts.isEmpty)
                          _EmptyListings(filtered: _listFilter != 'all', onPost: _openPublishModal)
                        else
                          for (final p in _myProducts) ...[
                            _MyProductCard(
                              item: p,
                              deleting: _deletingId == p.id,
                              onDelete: p.declineReason == null ? () => _confirmDelete(p) : null,
                            ),
                            const SizedBox(height: 10),
                          ],

                        // Best performers
                        if (_popularProducts.isNotEmpty) ...[
                          _SectionHeader(title: 'Most viewed'.tr, subtitle: 'Ranked by customer visits'.tr),
                          SizedBox(
                            height: 84,
                            child: ListView.separated(
                              scrollDirection: Axis.horizontal,
                              clipBehavior: Clip.none,
                              physics: const BouncingScrollPhysics(),
                              itemCount: _popularProducts.length,
                              separatorBuilder: (_, __) => const SizedBox(width: 10),
                              itemBuilder: (context, index) {
                                final p = _popularProducts[index];
                                return _PopularLikedCard(
                                  item: p,
                                  rank: index + 1,
                                  icon: Icons.visibility_rounded,
                                  subtitle: '{n} views'.trf({'n': p.visitsCount}),
                                );
                              },
                            ),
                          ),
                        ],
                        if (_mostLikedProducts.isNotEmpty) ...[
                          _SectionHeader(title: 'Most saved'.tr, subtitle: 'Ranked by customer likes'.tr),
                          SizedBox(
                            height: 84,
                            child: ListView.separated(
                              scrollDirection: Axis.horizontal,
                              clipBehavior: Clip.none,
                              physics: const BouncingScrollPhysics(),
                              itemCount: _mostLikedProducts.length,
                              separatorBuilder: (_, __) => const SizedBox(width: 10),
                              itemBuilder: (context, index) {
                                final p = _mostLikedProducts[index];
                                return _PopularLikedCard(
                                  item: p,
                                  rank: index + 1,
                                  icon: Icons.favorite_rounded,
                                  subtitle: '{n} likes'.trf({'n': p.favoritesCount}),
                                );
                              },
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
          ),
        ],
      ),
      bottomSheet: _deleteTarget != null
          ? Container(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
              decoration: BoxDecoration(
                color: t.sheet,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
                boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.12), blurRadius: 16)],
              ),
              child: SafeArea(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 52,
                      height: 52,
                      decoration: BoxDecoration(
                        color: const Color(0xFFE5484D).withValues(alpha: 0.12),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.delete_outline_rounded, color: Color(0xFFE5484D)),
                    ),
                    const SizedBox(height: 12),
                    Text('Delete listing?'.tr, style: TextStyle(color: t.text, fontSize: 18, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 6),
                    Text(
                      '"{name}" will be removed. This cannot be undone.'.trf({'name': _deleteTarget!.name}),
                      textAlign: TextAlign.center,
                      style: TextStyle(color: t.muted, fontSize: 13.5, height: 1.4),
                    ),
                    const SizedBox(height: 20),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => setState(() => _deleteTarget = null),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: t.text,
                              side: BorderSide(color: t.line),
                              padding: const EdgeInsets.symmetric(vertical: 15),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                            ),
                            child: Text('Cancel'.tr, style: TextStyle(fontWeight: FontWeight.w700)),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: FilledButton(
                            onPressed: _doDelete,
                            style: FilledButton.styleFrom(
                              backgroundColor: const Color(0xFFE5484D),
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 15),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                            ),
                            child: Text('Delete'.tr, style: TextStyle(fontWeight: FontWeight.w700)),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            )
          : null,
    );
  }

  InputDecoration _inputDecoration(String label, IconData icon) {
    final t = _Tone(context);
    OutlineInputBorder border(Color c, [double w = 1]) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: c, width: w),
        );
    return InputDecoration(
      labelText: label,
      labelStyle: TextStyle(color: t.muted, fontSize: 14),
      floatingLabelStyle: TextStyle(color: t.accent, fontWeight: FontWeight.w700),
      prefixIcon: Icon(icon, size: 20, color: t.muted),
      filled: true,
      fillColor: t.field,
      border: border(Colors.transparent),
      enabledBorder: border(Colors.transparent),
      focusedBorder: border(t.accent, 1.5),
      errorBorder: border(const Color(0xFFE5484D)),
      focusedErrorBorder: border(const Color(0xFFE5484D), 1.5),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
    );
  }
}

// ─────────────────────────── Design tokens ───────────────────────────

class _Tone {
  _Tone(BuildContext context) : isDark = Theme.of(context).brightness == Brightness.dark;

  final bool isDark;

  Color get bg => isDark ? const Color(0xFF0F1216) : const Color(0xFFF4F5F7);
  Color get card => isDark ? const Color(0xFF1A1F24) : Colors.white;
  Color get sheet => isDark ? const Color(0xFF1A1F24) : Colors.white;
  Color get field => isDark ? const Color(0xFF232A31) : const Color(0xFFF1F3F5);
  Color get line => isDark ? Colors.white.withValues(alpha: 0.08) : const Color(0xFFE8EAED);
  Color get text => isDark ? const Color(0xFFE8EAED) : const Color(0xFF111316);
  Color get muted => isDark ? Colors.white.withValues(alpha: 0.62) : const Color(0xFF5F6872);
  Color get faint => isDark ? Colors.white.withValues(alpha: 0.35) : const Color(0xFF9AA2AC);
  Color get accent => isDark ? const Color(0xFF4ADE80) : const Color(0xFF16A05A);
  Color get onAccent => isDark ? const Color(0xFF04140A) : Colors.white;

  List<BoxShadow> get shadow => isDark
      ? const []
      : [BoxShadow(color: Colors.black.withValues(alpha: 0.06), blurRadius: 16, offset: const Offset(0, 6))];
}

class _RoundBtn extends StatelessWidget {
  const _RoundBtn({required this.icon, required this.tooltip, required this.onTap});

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = _Tone(context);
    return Tooltip(
      message: tooltip,
      child: Material(
        color: t.card,
        shape: CircleBorder(side: BorderSide(color: t.line)),
        child: InkWell(
          onTap: onTap,
          customBorder: const CircleBorder(),
          child: SizedBox(width: 44, height: 44, child: Icon(icon, size: 21, color: t.text)),
        ),
      ),
    );
  }
}

/// Green call-to-action card with the 3 steps.
class _SellHero extends StatelessWidget {
  const _SellHero({required this.onPost});

  final VoidCallback onPost;

  @override
  Widget build(BuildContext context) {
    Widget step(IconData icon, String label) => Expanded(
          child: Column(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.16), shape: BoxShape.circle),
                child: Icon(icon, color: Colors.white, size: 19),
              ),
              const SizedBox(height: 6),
              Text(
                label,
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 11.5, fontWeight: FontWeight.w600),
              ),
            ],
          ),
        );

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        gradient: const LinearGradient(
          colors: [Color(0xFF0B3D24), Color(0xFF13693D), Color(0xFF1FA45F)],
          stops: [0, 0.6, 1],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        boxShadow: [
          BoxShadow(color: const Color(0xFF13693D).withValues(alpha: 0.3), blurRadius: 22, offset: const Offset(0, 10)),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(26),
        child: Stack(
          children: [
            Positioned(
              right: -26,
              top: -20,
              child: Icon(Icons.directions_car_filled_rounded, size: 150, color: Colors.white.withValues(alpha: 0.07)),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'List your EV in minutes'.tr,
                    style: TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w800, letterSpacing: -0.4),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Reach EV buyers across Ethiopia'.tr,
                    style: TextStyle(color: Colors.white.withValues(alpha: 0.75), fontSize: 13),
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      step(Icons.add_a_photo_outlined, 'Add photos'.tr),
                      step(Icons.edit_note_rounded, 'Add details'.tr),
                      step(Icons.verified_outlined, 'Get approved'.tr),
                    ],
                  ),
                  const SizedBox(height: 18),
                  SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: FilledButton.icon(
                      onPressed: onPost,
                      style: FilledButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: const Color(0xFF0B3D24),
                        elevation: 0,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      ),
                      icon: const Icon(Icons.add_circle_rounded),
                      label: Text('Post a new EV'.tr, style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800)),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatItem extends StatelessWidget {
  final String label;
  final int value;
  final Color color;
  final bool selected;
  final VoidCallback? onTap;

  const _StatItem({required this.label, required this.value, required this.color, this.selected = false, this.onTap});

  @override
  Widget build(BuildContext context) {
    final t = _Tone(context);
    return Material(
      color: selected ? color.withValues(alpha: t.isDark ? 0.18 : 0.1) : t.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: selected ? color : t.line, width: selected ? 1.5 : 1),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
          child: Column(
            children: [
              Text(
                '$value',
                style: TextStyle(color: color, fontSize: 22, fontWeight: FontWeight.w800, letterSpacing: -0.5),
              ),
              const SizedBox(height: 2),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: selected ? t.text : t.muted, fontSize: 11.5, fontWeight: FontWeight.w600),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  final String? subtitle;
  final int? count;

  const _SectionHeader({required this.title, this.subtitle, this.count});

  @override
  Widget build(BuildContext context) {
    final t = _Tone(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 26, 4, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: TextStyle(color: t.text, fontSize: 18, fontWeight: FontWeight.w800, letterSpacing: -0.3)),
                if (subtitle != null)
                  Text(subtitle!, style: TextStyle(color: t.muted, fontSize: 12)),
              ],
            ),
          ),
          if (count != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
              decoration: BoxDecoration(color: t.accent.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(10)),
              child: Text('$count', style: TextStyle(color: t.accent, fontSize: 12, fontWeight: FontWeight.w800)),
            ),
        ],
      ),
    );
  }
}

class _EmptyListings extends StatelessWidget {
  const _EmptyListings({required this.filtered, required this.onPost});

  final bool filtered;
  final VoidCallback onPost;

  @override
  Widget build(BuildContext context) {
    final t = _Tone(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
      decoration: BoxDecoration(
        color: t.card,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: t.line),
      ),
      child: Column(
        children: [
          Icon(Icons.directions_car_outlined, size: 40, color: t.faint),
          const SizedBox(height: 10),
          Text(
            filtered ? 'No listings in this section'.tr : 'You have no listings yet'.tr,
            style: TextStyle(color: t.text, fontSize: 15, fontWeight: FontWeight.w700),
          ),
          if (!filtered) ...[
            const SizedBox(height: 4),
            Text('Post your first EV and it will show up here.'.tr, style: TextStyle(color: t.muted, fontSize: 12.5)),
            const SizedBox(height: 14),
            TextButton.icon(
              onPressed: onPost,
              style: TextButton.styleFrom(foregroundColor: t.accent),
              icon: const Icon(Icons.add_rounded),
              label: Text('Post a new EV'.tr, style: TextStyle(fontWeight: FontWeight.w800)),
            ),
          ],
        ],
      ),
    );
  }
}

class _Thumb extends StatelessWidget {
  const _Thumb({required this.url, required this.size});

  final String url;
  final double size;

  @override
  Widget build(BuildContext context) {
    final t = _Tone(context);
    final fallback = Container(
      width: size,
      height: size,
      color: t.field,
      child: Icon(Icons.directions_car_rounded, color: t.faint, size: size * 0.4),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(size * 0.2),
      child: url.isEmpty
          ? fallback
          : OptimizedNetworkImage(
              url: url,
              width: size,
              height: size,
              // Width only, so the photo keeps its shape (cover crops it).
              cacheWidth: size * 1.5,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => fallback,
            ),
    );
  }
}

class _PopularLikedCard extends StatelessWidget {
  final _MyProductItem item;
  final int rank;
  final IconData icon;
  final String subtitle;

  const _PopularLikedCard({required this.item, required this.rank, required this.icon, required this.subtitle});

  @override
  Widget build(BuildContext context) {
    final t = _Tone(context);
    return Container(
      width: 250,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: t.card,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: t.line),
        boxShadow: t.shadow,
      ),
      child: Row(
        children: [
          _Thumb(url: item.thumbnail, size: 60),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  item.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: t.text, fontSize: 14, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Icon(icon, size: 13, color: icon == Icons.favorite_rounded ? const Color(0xFFE5484D) : t.muted),
                    const SizedBox(width: 4),
                    Text(subtitle, style: TextStyle(color: t.muted, fontSize: 12)),
                  ],
                ),
              ],
            ),
          ),
          Text(
            '#$rank',
            style: TextStyle(color: rank <= 3 ? t.accent : t.faint, fontSize: 15, fontWeight: FontWeight.w900),
          ),
        ],
      ),
    );
  }
}

class _MyProductCard extends StatelessWidget {
  final _MyProductItem item;
  final bool deleting;
  final VoidCallback? onDelete;

  const _MyProductCard({required this.item, required this.deleting, this.onDelete});

  @override
  Widget build(BuildContext context) {
    final t = _Tone(context);
    final isDeclined = item.declineReason != null && item.declineReason!.isNotEmpty;
    final isApproved = !isDeclined && item.isApprove && item.isActive;
    final statusColor = isDeclined
        ? const Color(0xFFE5484D)
        : (isApproved ? t.accent : const Color(0xFFE2A21B));
    final statusLabel = isDeclined ? 'Declined'.tr : (isApproved ? 'Live'.tr : 'Pending review'.tr);
    final statusIcon = isDeclined
        ? Icons.cancel_rounded
        : (isApproved ? Icons.check_circle_rounded : Icons.hourglass_top_rounded);

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: t.card,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: t.line),
        boxShadow: t.shadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              _Thumb(url: item.thumbnail, size: 84),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: t.text, fontSize: 15, height: 1.2, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${'ETB'.tr} ${formatPrice(item.price)}',
                      style: TextStyle(color: t.accent, fontSize: 14, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 7),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: statusColor.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(9),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(statusIcon, size: 12, color: statusColor),
                              const SizedBox(width: 4),
                              Text(statusLabel, style: TextStyle(color: statusColor, fontSize: 11, fontWeight: FontWeight.w800)),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        Icon(Icons.visibility_outlined, size: 13, color: t.faint),
                        const SizedBox(width: 3),
                        Text('${item.visitsCount}', style: TextStyle(color: t.muted, fontSize: 11.5)),
                        const SizedBox(width: 8),
                        Icon(Icons.favorite_border_rounded, size: 13, color: t.faint),
                        const SizedBox(width: 3),
                        Text('${item.favoritesCount}', style: TextStyle(color: t.muted, fontSize: 11.5)),
                      ],
                    ),
                  ],
                ),
              ),
              if (onDelete != null)
                PopupMenuButton<String>(
                  tooltip: 'More'.tr,
                  color: t.sheet,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  icon: deleting
                      ? SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: t.accent))
                      : Icon(Icons.more_vert_rounded, color: t.muted),
                  onSelected: (value) {
                    if (value == 'delete') onDelete!();
                  },
                  itemBuilder: (context) => [
                    PopupMenuItem<String>(
                      value: 'delete',
                      child: Row(
                        children: [
                          Icon(Icons.delete_outline_rounded, size: 20, color: Color(0xFFE5484D)),
                          SizedBox(width: 12),
                          Text('Delete'.tr, style: TextStyle(color: Color(0xFFE5484D))),
                        ],
                      ),
                    ),
                  ],
                ),
            ],
          ),
          if (isDeclined) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFE5484D).withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.info_outline_rounded, size: 15, color: Color(0xFFE5484D)),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Reason: {r}'.trf({'r': item.declineReason!}),
                      style: const TextStyle(color: Color(0xFFE5484D), fontSize: 12, height: 1.35),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ImagePickerTile extends StatelessWidget {
  final String? path;
  final VoidCallback onTap;
  final VoidCallback? onRemove;
  final String label;
  final bool isMain;

  const _ImagePickerTile({this.path, required this.onTap, this.onRemove, required this.label, this.isMain = false});

  @override
  Widget build(BuildContext context) {
    final t = _Tone(context);
    final size = isMain ? 104.0 : 88.0;

    return Padding(
      padding: const EdgeInsets.only(right: 10, top: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              Material(
                color: path != null ? Colors.transparent : (isMain ? t.accent.withValues(alpha: 0.1) : t.field),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                  side: BorderSide(
                    color: path != null ? t.accent : (isMain ? t.accent.withValues(alpha: 0.5) : t.line),
                    width: path != null || isMain ? 1.5 : 1,
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: onTap,
                  child: SizedBox(
                    width: size,
                    height: isMain ? 92 : 92,
                    child: path != null
                        ? Image.file(File(path!), fit: BoxFit.cover)
                        : Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                isMain ? Icons.add_a_photo_rounded : Icons.add_photo_alternate_outlined,
                                color: isMain ? t.accent : t.faint,
                                size: 26,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                isMain ? 'Add photos'.tr : 'Add more'.tr,
                                style: TextStyle(
                                  color: isMain ? t.accent : t.faint,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                  ),
                ),
              ),
              if (isMain && path != null)
                Positioned(
                  left: 6,
                  bottom: 6,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(color: t.accent, borderRadius: BorderRadius.circular(6)),
                    child: Text('COVER'.tr, style: TextStyle(color: t.onAccent, fontSize: 9, fontWeight: FontWeight.w900)),
                  ),
                ),
              if (onRemove != null)
                Positioned(
                  top: -6,
                  right: -6,
                  child: GestureDetector(
                    onTap: onRemove,
                    child: Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: const Color(0xFFE5484D),
                        shape: BoxShape.circle,
                        border: Border.all(color: t.card, width: 2),
                      ),
                      child: const Icon(Icons.close, size: 12, color: Colors.white),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 5),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              color: isMain ? t.accent : t.muted,
              fontWeight: isMain ? FontWeight.w800 : FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

/// A numbered step card in the post form.
class _FormGroup extends StatelessWidget {
  final int step;
  final String title;
  final String? hint;
  final List<Widget> children;

  const _FormGroup({required this.step, required this.title, required this.children, this.hint});

  @override
  Widget build(BuildContext context) {
    final t = _Tone(context);
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 16),
      decoration: BoxDecoration(
        color: t.card,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: t.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 26,
                height: 26,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: t.accent, shape: BoxShape.circle),
                child: Text('$step', style: TextStyle(color: t.onAccent, fontSize: 13, fontWeight: FontWeight.w900)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: TextStyle(color: t.text, fontSize: 15.5, fontWeight: FontWeight.w800)),
                    if (hint != null) Text(hint!, style: TextStyle(color: t.muted, fontSize: 11.5)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          ...children,
        ],
      ),
    );
  }
}

class _ErrorContainer extends StatelessWidget {
  final String message;

  const _ErrorContainer({required this.message});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFE5484D).withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE5484D).withValues(alpha: 0.25)),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline_rounded, color: Color(0xFFE5484D), size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(color: Color(0xFFE5484D), fontSize: 13, fontWeight: FontWeight.w500),
            ),
          ),
        ],
      ),
    );
  }
}

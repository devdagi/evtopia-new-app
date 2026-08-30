import 'package:dio/dio.dart';

import '../core/constants/api_constants.dart';
import '../core/network/api_client.dart';
import '../models/dealer_model.dart';
import '../utils/force_refresh.dart';

/// Public dealer / showroom API (GET /api/dealers...).
class DealerService {
  DealerService(this._api);

  final ApiClient _api;

  static Map<String, dynamic>? _toMap(dynamic value) {
    if (value == null) return null;
    if (value is Map<String, dynamic>) return value;
    if (value is Map) {
      return Map<String, dynamic>.from(
        value.map((k, v) => MapEntry(k?.toString() ?? '', v)),
      );
    }
    return null;
  }

  /// GET /api/dealers — paginated Laravel resource collection.
  Future<DealersResponse> getDealers({
    int page = 1,
    String search = '',
    String? sort,
    bool verified = false,
    bool partner = false,
    bool forceRefresh = false,
  }) async {
    try {
      final response = await _api.dio.get<Map<String, dynamic>>(
        ApiConstants.dealersPath,
        queryParameters: ForceRefresh.queryParams(
          forceRefresh: forceRefresh,
          base: {
            'page': page,
            if (search.isNotEmpty) 'search': search,
            if (sort != null && sort.isNotEmpty && sort != 'latest') 'sort': sort,
            if (verified) 'verified': 1,
            if (partner) 'partner': 1,
          },
        ),
        options: ForceRefresh.dioOptions(forceRefresh: forceRefresh),
      );
      if (response.statusCode != 200 || response.data == null) {
        return const DealersResponse(dealers: []);
      }

      final body = response.data!;
      final list = body['data'];
      final meta = _toMap(body['meta']);
      final dealers = <DealerModel>[];
      if (list is List) {
        for (final e in list) {
          final map = _toMap(e);
          if (map != null) dealers.add(DealerModel.fromJson(map));
        }
      }

      return DealersResponse(
        dealers: dealers,
        currentPage: meta?['current_page'] is num
            ? (meta!['current_page'] as num).toInt()
            : page,
        lastPage: meta?['last_page'] is num
            ? (meta!['last_page'] as num).toInt()
            : 1,
        total: meta?['total'] is num ? (meta!['total'] as num).toInt() : dealers.length,
      );
    } on DioException catch (_) {
      return const DealersResponse(dealers: []);
    }
  }

  /// GET /api/dealers/{slug}
  Future<DealerModel?> getDealer(
    String slug, {
    bool forceRefresh = false,
  }) async {
    try {
      final response = await _api.dio.get<Map<String, dynamic>>(
        ApiConstants.dealerPath(slug),
        queryParameters: ForceRefresh.queryParams(forceRefresh: forceRefresh),
        options: ForceRefresh.dioOptions(forceRefresh: forceRefresh),
      );
      if (response.statusCode != 200 || response.data == null) return null;
      final data = _toMap(response.data!['data']) ?? _toMap(response.data);
      if (data == null) return null;
      return DealerModel.fromJson(data);
    } on DioException catch (e) {
      if (e.response?.statusCode == 404) return null;
      rethrow;
    }
  }

  /// GET /api/dealers/{slug}/inventory/{inventorySlug}
  Future<DealerVehicleDetail?> getVehicle(
    String dealerSlug,
    String vehicleSlug, {
    bool forceRefresh = false,
  }) async {
    try {
      final response = await _api.dio.get<Map<String, dynamic>>(
        ApiConstants.dealerInventoryShowPath(dealerSlug, vehicleSlug),
        queryParameters: ForceRefresh.queryParams(forceRefresh: forceRefresh),
        options: ForceRefresh.dioOptions(forceRefresh: forceRefresh),
      );
      if (response.statusCode != 200 || response.data == null) return null;
      final data = _toMap(response.data!['data']) ?? _toMap(response.data);
      if (data == null) return null;
      final dealerMap = _toMap(data['dealer']);
      final vehicleMap = _toMap(data['vehicle']);
      if (dealerMap == null || vehicleMap == null) return null;

      final dealer = DealerModel(
        id: 0,
        slug: dealerMap['slug']?.toString() ?? dealerSlug,
        showroomName: dealerMap['showroom_name']?.toString() ?? '',
        logo: dealerMap['logo']?.toString(),
        contactPhone: dealerMap['contact_phone']?.toString(),
        contactEmail: dealerMap['contact_email']?.toString(),
      );
      final vehicle = DealerInventoryItem.fromJson(vehicleMap);
      return DealerVehicleDetail(dealer: dealer, vehicle: vehicle);
    } on DioException catch (e) {
      if (e.response?.statusCode == 404) return null;
      rethrow;
    }
  }
}

import 'package:dio/dio.dart';

import '../core/constants/api_constants.dart';
import '../core/network/api_client.dart';
import '../models/my_car_model.dart';
import '../models/showroom_visit_model.dart';
import '../utils/api_error.dart';
import '../utils/force_refresh.dart';
import '../core/i18n/app_strings.dart';

class MyCarService {
  MyCarService(this._api);

  final ApiClient _api;

  Map<String, dynamic> _payload(Map<String, dynamic> body) {
    final data = body['data'];
    if (data is Map<String, dynamic>) return data;
    return body;
  }

  Future<MyCarModel> fetchMyCar({bool forceRefresh = false}) async {
    final response = await _api.dio.get<Map<String, dynamic>>(
      ApiConstants.myCarPath,
      queryParameters: ForceRefresh.queryParams(forceRefresh: forceRefresh),
      options: ForceRefresh.dioOptions(forceRefresh: forceRefresh),
    );
    if (response.statusCode == 200 && response.data != null) {
      final payload = _payload(response.data!);
      return MyCarModel.fromJson(payload);
    }
    throw Exception('Failed to load My Car'.tr);
  }

  /// The customer's car at the EVTOPIA showroom: the visit in progress and past visits.
  Future<ShowroomData> fetchShowroom() async {
    final response = await _api.dio.get<Map<String, dynamic>>(
      ApiConstants.myShowroomPath,
      queryParameters: ForceRefresh.queryParams(forceRefresh: true),
      options: ForceRefresh.dioOptions(forceRefresh: true),
    );
    if (response.statusCode == 200 && response.data != null) {
      return ShowroomData.fromJson(_payload(response.data!));
    }
    throw Exception('Failed to load showroom visits'.tr);
  }

  Future<List<BrandLogoModel>> fetchBrandLogos({bool forceRefresh = false}) async {
    final response = await _api.dio.get<Map<String, dynamic>>(
      ApiConstants.brandLogosPath,
      queryParameters: ForceRefresh.queryParams(forceRefresh: forceRefresh),
      options: ForceRefresh.dioOptions(forceRefresh: forceRefresh),
    );
    if (response.statusCode == 200 && response.data != null) {
      final payload = _payload(response.data!);
      final raw = payload['brand_logos'];
      if (raw is List) {
        return raw
            .whereType<Map<String, dynamic>>()
            .map(BrandLogoModel.fromJson)
            .toList();
      }
    }
    return const [];
  }

  Future<VehicleInfo> saveVehicle({
    int? vehicleId,
    required String make,
    required String model,
    String? year,
    String? serviceDate,
    int? brandLogoId,
    bool clearLogo = false,
  }) async {
    try {
      final response = await _api.dio.post<Map<String, dynamic>>(
        ApiConstants.myVehiclePath,
        data: {
          if (vehicleId != null) 'vehicle_id': vehicleId,
          'make': make,
          'model': model,
          if (year != null && year.isNotEmpty) 'year': int.tryParse(year) ?? year,
          if (serviceDate != null && serviceDate.isNotEmpty)
            'service_date': serviceDate,
          // Always send so backend knows user choice (null = no logo / skip)
          'brand_logo_id': clearLogo ? null : brandLogoId,
        },
      );

      if (response.statusCode == 200 && response.data != null) {
        final payload = _payload(response.data!);
        final vehicleJson = payload['vehicle'];
        if (vehicleJson is Map<String, dynamic>) {
          return VehicleInfo.fromJson(vehicleJson);
        }
      }
      throw Exception('Failed to save EV'.tr);
    } on DioException catch (e) {
      throw Exception(parseApiError(e, fallback: 'Failed to save EV'.tr).message);
    }
  }

  Future<bool> deleteVehicle(int id) async {
    try {
      final response = await _api.dio.delete<Map<String, dynamic>>(
        '${ApiConstants.myVehiclePath}/$id',
      );
      return response.statusCode == 200;
    } on DioException catch (e) {
      throw Exception(parseApiError(e, fallback: 'Failed to delete EV'.tr).message);
    }
  }

  Future<Map<String, dynamic>> lookupRecipient(String phone) async {
    try {
      final response = await _api.dio.post<Map<String, dynamic>>(
        '${ApiConstants.myVehiclePath}/lookup-recipient',
        data: {'phone': phone},
      );
      if (response.statusCode == 200 && response.data != null) {
        return _payload(response.data!);
      }
      throw Exception('Recipient user not found'.tr);
    } on DioException catch (e) {
      throw Exception(parseApiError(e, fallback: 'User lookup failed'.tr).message);
    }
  }

  Future<bool> transferVehicle({
    required int vehicleId,
    required int recipientUserId,
  }) async {
    try {
      final response = await _api.dio.post<Map<String, dynamic>>(
        '${ApiConstants.myVehiclePath}/transfer',
        data: {
          'vehicle_id': vehicleId,
          'recipient_user_id': recipientUserId,
        },
      );
      return response.statusCode == 200;
    } on DioException catch (e) {
      throw Exception(parseApiError(e, fallback: 'Failed to transfer EV'.tr).message);
    }
  }

  Future<bool> createTransferRequest({
    required int vehicleId,
    required String phone,
    int? recipientUserId,
  }) async {
    try {
      final response = await _api.dio.post<Map<String, dynamic>>(
        '${ApiConstants.myVehiclePath}/transfer-request',
        data: {
          'vehicle_id': vehicleId,
          'phone': phone,
          if (recipientUserId != null) 'recipient_user_id': recipientUserId,
        },
      );
      return response.statusCode == 200;
    } on DioException catch (e) {
      throw Exception(parseApiError(e, fallback: 'Failed to send transfer request'.tr).message);
    }
  }

  Future<bool> respondTransferRequest({
    required int transferId,
    required String action,
  }) async {
    try {
      final response = await _api.dio.post<Map<String, dynamic>>(
        '${ApiConstants.myVehiclePath}/transfer-respond',
        data: {
          'transfer_id': transferId,
          'action': action,
        },
      );
      return response.statusCode == 200;
    } on DioException catch (e) {
      throw Exception(parseApiError(e, fallback: 'Failed to process transfer response'.tr).message);
    }
  }
}

import 'package:dio/dio.dart';

import '../core/constants/api_constants.dart';
import '../core/network/api_client.dart';
import '../models/my_car_model.dart';
import '../utils/api_error.dart';

class MyCarService {
  MyCarService(this._api);

  final ApiClient _api;

  Map<String, dynamic> _payload(Map<String, dynamic> body) {
    final data = body['data'];
    if (data is Map<String, dynamic>) return data;
    return body;
  }

  Future<MyCarModel> fetchMyCar() async {
    final response = await _api.dio.get<Map<String, dynamic>>(
      ApiConstants.myCarPath,
    );
    if (response.statusCode == 200 && response.data != null) {
      final payload = _payload(response.data!);
      return MyCarModel.fromJson(payload);
    }
    throw Exception('Failed to load My Car');
  }

  Future<VehicleInfo> saveVehicle({
    required String make,
    required String model,
    String? year,
    String? serviceDate,
  }) async {
    try {
      final response = await _api.dio.post<Map<String, dynamic>>(
        ApiConstants.myVehiclePath,
        data: {
          'make': make,
          'model': model,
          if (year != null && year.isNotEmpty) 'year': int.tryParse(year) ?? year,
          if (serviceDate != null && serviceDate.isNotEmpty)
            'service_date': serviceDate,
        },
      );

      if (response.statusCode == 200 && response.data != null) {
        final payload = _payload(response.data!);
        final vehicleJson = payload['vehicle'];
        if (vehicleJson is Map<String, dynamic>) {
          return VehicleInfo.fromJson(vehicleJson);
        }
      }
      throw Exception('Failed to save EV');
    } on DioException catch (e) {
      throw Exception(parseApiError(e, fallback: 'Failed to save EV').message);
    }
  }
}

import 'package:dio/dio.dart';

import '../core/constants/api_constants.dart';
import '../core/network/api_client.dart';
import '../models/mobile_app_model.dart';

class MobileAppsService {
  MobileAppsService(this._api);

  final ApiClient _api;

  Future<List<MobileAppModel>> getApps() async {
    try {
      final response = await _api.dio.get<Map<String, dynamic>>(
        ApiConstants.mobileAppsPath,
      );

      if (response.statusCode != 200 || response.data == null) return [];

      final data = response.data!['data'];
      if (data is! Map<String, dynamic>) return [];

      final list = data['apps'];
      if (list is! List) return [];

      return list
          .whereType<Map<String, dynamic>>()
          .map(MobileAppModel.fromJson)
          .toList();
    } on DioException catch (_) {
      return [];
    } catch (_) {
      return [];
    }
  }
}

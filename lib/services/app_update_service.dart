import 'dart:io';

import 'package:dio/dio.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../core/constants/api_constants.dart';
import '../core/network/api_client.dart';
import '../models/app_update_model.dart';

/// Checks whether a newer app release is available from the backend.
class AppUpdateService {
  AppUpdateService(this._api);

  final ApiClient _api;

  Future<AppUpdateModel?> checkForUpdate() async {
    try {
      final packageInfo = await PackageInfo.fromPlatform();
      final platform = Platform.isIOS ? 'ios' : 'android';
      final buildNumber = int.tryParse(packageInfo.buildNumber) ?? 0;

      final response = await _api.dio.get<Map<String, dynamic>>(
        ApiConstants.appVersionCheckPath,
        queryParameters: {
          'platform': platform,
          'version': packageInfo.version,
          'build': buildNumber,
        },
      );

      if (response.statusCode != 200 || response.data == null) return null;

      final data = response.data!['data'];
      if (data is! Map<String, dynamic>) return null;

      return AppUpdateModel.fromJson(data);
    } on DioException catch (_) {
      return null;
    } catch (_) {
      return null;
    }
  }
}

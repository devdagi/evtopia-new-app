import '../core/i18n/app_strings.dart';
class AppUpdateModel {
  AppUpdateModel({
    required this.updateAvailable,
    required this.forceUpdate,
    this.latestVersion,
    this.latestBuild,
    this.currentVersion,
    this.currentBuild,
    this.updateMessage = 'A new version of Evtopia is available. Update this app to get the latest features.',
    this.storeUrl,
  });

  final bool updateAvailable;
  final bool forceUpdate;
  final String? latestVersion;
  final int? latestBuild;
  final String? currentVersion;
  final int? currentBuild;
  final String updateMessage;
  final String? storeUrl;

  factory AppUpdateModel.fromJson(Map<String, dynamic> json) {
    return AppUpdateModel(
      updateAvailable: json['update_available'] == true,
      forceUpdate: json['force_update'] == true,
      latestVersion: json['latest_version']?.toString(),
      latestBuild: json['latest_build'] is int
          ? json['latest_build'] as int
          : int.tryParse(json['latest_build']?.toString() ?? ''),
      currentVersion: json['current_version']?.toString(),
      currentBuild: json['current_build'] is int
          ? json['current_build'] as int
          : int.tryParse(json['current_build']?.toString() ?? ''),
      updateMessage: json['update_message']?.toString().trim().isNotEmpty == true
          ? json['update_message'].toString()
          : 'A new version of Evtopia is available. Update this app to get the latest features.'.tr,
      storeUrl: json['store_url']?.toString(),
    );
  }
}

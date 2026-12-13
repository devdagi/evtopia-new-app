import '../core/i18n/app_strings.dart';

class MobileAppModel {
  const MobileAppModel({
    required this.id,
    required this.title,
    required this.link,
    required this.image,
    this.description = '',
    this.descriptionAm = '',
    this.sortOrder = 0,
  });

  final int id;
  final String title;
  final String link;
  final String image;
  final String description;
  final String descriptionAm;
  final int sortOrder;

  /// The description in the app's language (Amharic falls back to English).
  String get localizedDescription =>
      AppStrings.isAmharic && descriptionAm.trim().isNotEmpty ? descriptionAm.trim() : description.trim();

  factory MobileAppModel.fromJson(Map<String, dynamic> json) {
    return MobileAppModel(
      id: json['id'] is int ? json['id'] as int : int.parse(json['id'].toString()),
      title: json['title']?.toString() ?? '',
      link: json['link']?.toString() ?? '',
      image: json['image']?.toString() ?? '',
      description: json['description']?.toString() ?? '',
      descriptionAm: json['description_am']?.toString() ?? '',
      sortOrder: json['sort_order'] is int
          ? json['sort_order'] as int
          : int.tryParse(json['sort_order']?.toString() ?? '') ?? 0,
    );
  }
}

class MobileAppModel {
  const MobileAppModel({
    required this.id,
    required this.title,
    required this.link,
    required this.image,
    this.sortOrder = 0,
  });

  final int id;
  final String title;
  final String link;
  final String image;
  final int sortOrder;

  factory MobileAppModel.fromJson(Map<String, dynamic> json) {
    return MobileAppModel(
      id: json['id'] is int ? json['id'] as int : int.parse(json['id'].toString()),
      title: json['title']?.toString() ?? '',
      link: json['link']?.toString() ?? '',
      image: json['image']?.toString() ?? '',
      sortOrder: json['sort_order'] is int
          ? json['sort_order'] as int
          : int.tryParse(json['sort_order']?.toString() ?? '') ?? 0,
    );
  }
}

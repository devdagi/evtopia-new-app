/// Public dealer / showroom from GET /api/dealers and related endpoints.
class DealerModel {
  const DealerModel({
    required this.id,
    required this.slug,
    required this.showroomName,
    this.displayName,
    this.logo,
    this.cover,
    this.location,
    this.carsAvailable = 0,
    this.isVerified = false,
    this.isOfficialPartner = false,
    this.contactPhone,
    this.contactEmail,
    this.companyProfile,
    this.inventory = const [],
  });

  final int id;
  final String slug;
  final String showroomName;
  final String? displayName;
  final String? logo;
  final String? cover;
  final String? location;
  final int carsAvailable;
  final bool isVerified;
  final bool isOfficialPartner;
  final String? contactPhone;
  final String? contactEmail;
  final String? companyProfile;
  final List<DealerInventoryItem> inventory;

  String get name =>
      (displayName != null && displayName!.isNotEmpty) ? displayName! : showroomName;

  static int _int(dynamic v) =>
      v is int ? v : (v is num ? v.toInt() : int.tryParse(v?.toString() ?? '') ?? 0);
  static String? _str(dynamic v) {
    final s = v?.toString();
    if (s == null || s.isEmpty || s == 'null') return null;
    return s;
  }

  factory DealerModel.fromJson(Map<String, dynamic> json) {
    final profile = json['profile'];
    final profileMap = profile is Map
        ? Map<String, dynamic>.from(
            profile.map((k, v) => MapEntry(k?.toString() ?? '', v)),
          )
        : null;

    final inventoryRaw = json['inventory'];
    final inventory = <DealerInventoryItem>[];
    if (inventoryRaw is List) {
      for (final e in inventoryRaw) {
        if (e is Map) {
          inventory.add(
            DealerInventoryItem.fromJson(
              Map<String, dynamic>.from(
                e.map((k, v) => MapEntry(k?.toString() ?? '', v)),
              ),
            ),
          );
        }
      }
    }

    return DealerModel(
      id: _int(json['id']),
      slug: _str(json['slug']) ?? '',
      showroomName: _str(json['showroom_name']) ?? '',
      displayName: _str(json['display_name']),
      logo: _str(json['logo']),
      cover: _str(json['cover']),
      location: _str(profileMap?['business_location'] ?? json['location']),
      carsAvailable: _int(json['cars_available']),
      isVerified: json['is_verified'] == true,
      isOfficialPartner: json['is_official_partner'] == true,
      contactPhone: _str(profileMap?['contact_phone']),
      contactEmail: _str(profileMap?['contact_email']),
      companyProfile: _str(profileMap?['company_profile']),
      inventory: inventory,
    );
  }
}

class DealerInventoryItem {
  const DealerInventoryItem({
    required this.id,
    required this.slug,
    required this.title,
    this.description,
    this.price,
    this.category,
    this.categoryLabel,
    this.model,
    this.year,
    this.kilometer,
    this.drivingRange,
    this.batteryCapacity,
    this.peakPower,
    this.accelerationTime,
    this.viewsCount,
    this.thumbnailUrl,
    this.images = const [],
    this.specifications = const {},
  });

  final int id;
  final String slug;
  final String title;
  final String? description;
  final double? price;
  final String? category;
  final String? categoryLabel;
  final String? model;
  final int? year;
  final double? kilometer;
  final double? drivingRange;
  final double? batteryCapacity;
  final double? peakPower;
  final double? accelerationTime;
  final int? viewsCount;
  final String? thumbnailUrl;
  final List<String> images;
  final Map<String, dynamic> specifications;

  static int _int(dynamic v) =>
      v is int ? v : (v is num ? v.toInt() : int.tryParse(v?.toString() ?? '') ?? 0);
  static double? _doubleOrNull(dynamic v) {
    if (v == null) return null;
    if (v is num) return v.toDouble();
    return double.tryParse(v.toString());
  }

  static String? _str(dynamic v) {
    final s = v?.toString();
    if (s == null || s.isEmpty || s == 'null') return null;
    return s;
  }

  factory DealerInventoryItem.fromJson(Map<String, dynamic> json) {
    final specs = json['specifications'];
    final specsMap = specs is Map
        ? Map<String, dynamic>.from(
            specs.map((k, v) => MapEntry(k?.toString() ?? '', v)),
          )
        : <String, dynamic>{};

    final imagesRaw = json['images'];
    final images = <String>[];
    if (imagesRaw is List) {
      for (final e in imagesRaw) {
        final s = e?.toString();
        if (s != null && s.isNotEmpty) images.add(s);
      }
    }

    return DealerInventoryItem(
      id: _int(json['id']),
      slug: _str(json['slug']) ?? '',
      title: _str(json['title']) ?? '',
      description: _str(json['description']),
      price: _doubleOrNull(json['price']),
      category: _str(json['category']),
      categoryLabel: _str(json['category_label']),
      model: _str(json['model'] ?? specsMap['model']),
      year: json['year'] != null
          ? _int(json['year'])
          : (specsMap['year'] != null ? _int(specsMap['year']) : null),
      kilometer: _doubleOrNull(json['kilometer'] ?? specsMap['kilometer']),
      drivingRange: _doubleOrNull(json['driving_range'] ?? specsMap['driving_range']),
      batteryCapacity: _doubleOrNull(json['battery_capacity'] ?? specsMap['battery_capacity']),
      peakPower: _doubleOrNull(json['peak_power'] ?? specsMap['peak_power']),
      accelerationTime: _doubleOrNull(json['acceleration_time'] ?? specsMap['acceleration_time']),
      viewsCount: json['views_count'] != null ? _int(json['views_count']) : null,
      thumbnailUrl: _str(json['thumbnail_url'] ?? json['thumbnail']),
      images: images,
      specifications: specsMap,
    );
  }
}

class DealerVehicleDetail {
  const DealerVehicleDetail({
    required this.dealer,
    required this.vehicle,
  });

  final DealerModel dealer;
  final DealerInventoryItem vehicle;
}

class DealersResponse {
  const DealersResponse({
    required this.dealers,
    this.currentPage = 1,
    this.lastPage = 1,
    this.total = 0,
  });

  final List<DealerModel> dealers;
  final int currentPage;
  final int lastPage;
  final int total;
}

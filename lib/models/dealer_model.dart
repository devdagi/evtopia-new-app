import '../core/i18n/app_strings.dart';
/// Public dealer / showroom from GET /api/dealers and related endpoints.
class DealerModel {
  const DealerModel({
    required this.id,
    required this.slug,
    required this.showroomName,
    this.displayName,
    this.companyName,
    this.logo,
    this.cover,
    this.location,
    this.latitude,
    this.longitude,
    this.carsAvailable = 0,
    this.isVerified = false,
    this.isOfficialPartner = false,
    this.contactPhone,
    this.contactEmail,
    this.companyProfile,
    List<DealerBadge>? badges,
    List<DealerGalleryItem>? gallery,
    List<DealerBranch>? branches,
    List<DealerInventoryItem>? inventory,
  })  : _badges = badges,
        _gallery = gallery,
        _branches = branches,
        _inventory = inventory;

  final int id;
  final String slug;
  final String showroomName;
  final String? displayName;
  final String? companyName;
  final String? logo;
  final String? cover;
  final String? location;
  final double? latitude;
  final double? longitude;
  final int carsAvailable;
  final bool isVerified;
  final bool isOfficialPartner;
  final String? contactPhone;
  final String? contactEmail;
  final String? companyProfile;
  final List<DealerBadge>? _badges;
  final List<DealerGalleryItem>? _gallery;
  final List<DealerBranch>? _branches;
  final List<DealerInventoryItem>? _inventory;

  /// Null-safe: survives hot-reload of older instances missing new fields.
  List<DealerBadge> get badges => _badges ?? const [];
  List<DealerGalleryItem> get gallery => _gallery ?? const [];
  List<DealerBranch> get branches => _branches ?? const [];
  List<DealerInventoryItem> get inventory => _inventory ?? const [];

  String get name {
    if (displayName != null && displayName!.isNotEmpty) return displayName!;
    if (companyName != null && companyName!.isNotEmpty) return companyName!;
    return showroomName;
  }

  DealerBranch? get primaryBranch {
    final list = branches;
    for (final b in list) {
      if (b.isPrimary) return b;
    }
    return list.isNotEmpty ? list.first : null;
  }

  DealerModel copyWith({
    List<DealerInventoryItem>? inventory,
  }) {
    return DealerModel(
      id: id,
      slug: slug,
      showroomName: showroomName,
      displayName: displayName,
      companyName: companyName,
      logo: logo,
      cover: cover,
      location: location,
      latitude: latitude,
      longitude: longitude,
      carsAvailable: carsAvailable,
      isVerified: isVerified,
      isOfficialPartner: isOfficialPartner,
      contactPhone: contactPhone,
      contactEmail: contactEmail,
      companyProfile: companyProfile,
      badges: badges,
      gallery: gallery,
      branches: branches,
      inventory: inventory ?? this.inventory,
    );
  }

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

    final gallery = <DealerGalleryItem>[];
    final galleryRaw = json['gallery'];
    if (galleryRaw is List) {
      for (final e in galleryRaw) {
        if (e is Map) {
          final item = DealerGalleryItem.fromJson(
            Map<String, dynamic>.from(
              e.map((k, v) => MapEntry(k?.toString() ?? '', v)),
            ),
          );
          if (item.url.isNotEmpty) gallery.add(item);
        }
      }
    }

    final branches = <DealerBranch>[];
    final branchesRaw = json['branches'];
    if (branchesRaw is List) {
      for (final e in branchesRaw) {
        if (e is Map) {
          branches.add(
            DealerBranch.fromJson(
              Map<String, dynamic>.from(
                e.map((k, v) => MapEntry(k?.toString() ?? '', v)),
              ),
            ),
          );
        }
      }
    }

    final badges = <DealerBadge>[];
    final badgesRaw = json['badges'];
    if (badgesRaw is List) {
      for (final e in badgesRaw) {
        if (e is Map) {
          badges.add(
            DealerBadge.fromJson(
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
      companyName: _str(profileMap?['company_name']),
      logo: _str(json['logo']),
      cover: _str(json['cover']),
      location: _str(profileMap?['business_location'] ?? json['location']),
      latitude: _doubleOrNull(profileMap?['latitude']),
      longitude: _doubleOrNull(profileMap?['longitude']),
      carsAvailable: _int(json['cars_available']),
      isVerified: json['is_verified'] == true,
      isOfficialPartner: json['is_official_partner'] == true,
      contactPhone: _str(profileMap?['contact_phone']),
      contactEmail: _str(profileMap?['contact_email']),
      companyProfile: _str(profileMap?['company_profile']),
      badges: badges,
      gallery: gallery,
      branches: branches,
      inventory: inventory,
    );
  }
}

class DealerBadge {
  const DealerBadge({
    required this.name,
    required this.slug,
    this.icon,
  });

  final String name;
  final String slug;
  final String? icon;

  factory DealerBadge.fromJson(Map<String, dynamic> json) {
    return DealerBadge(
      name: json['name']?.toString() ?? '',
      slug: json['slug']?.toString() ?? '',
      icon: json['icon']?.toString(),
    );
  }
}

class DealerGalleryItem {
  const DealerGalleryItem({
    required this.type,
    required this.url,
  });

  /// `photo` or `video`
  final String type;
  final String url;

  bool get isVideo => type.toLowerCase() == 'video';
  bool get isPhoto => !isVideo;

  factory DealerGalleryItem.fromJson(Map<String, dynamic> json) {
    return DealerGalleryItem(
      type: json['type']?.toString() ?? 'photo',
      url: json['url']?.toString() ?? '',
    );
  }
}

class DealerBranch {
  const DealerBranch({
    required this.id,
    required this.name,
    this.address,
    this.phone,
    this.latitude,
    this.longitude,
    this.isPrimary = false,
    this.businessHours = const {},
  });

  final int id;
  final String name;
  final String? address;
  final String? phone;
  final double? latitude;
  final double? longitude;
  final bool isPrimary;
  final Map<String, DealerDayHours> businessHours;

  static const dayOrder = ['mon', 'tue', 'wed', 'thu', 'fri', 'sat', 'sun'];
  static Map<String, String> get dayLabels => {
    'mon': 'Monday'.tr,
    'tue': 'Tuesday'.tr,
    'wed': 'Wednesday'.tr,
    'thu': 'Thursday'.tr,
    'fri': 'Friday'.tr,
    'sat': 'Saturday'.tr,
    'sun': 'Sunday'.tr,
  };

  String get todayKey {
    switch (DateTime.now().weekday) {
      case DateTime.monday:
        return 'mon';
      case DateTime.tuesday:
        return 'tue';
      case DateTime.wednesday:
        return 'wed';
      case DateTime.thursday:
        return 'thu';
      case DateTime.friday:
        return 'fri';
      case DateTime.saturday:
        return 'sat';
      default:
        return 'sun';
    }
  }

  DealerDayHours? get todayHours => businessHours[todayKey];

  /// null = no hours configured
  bool? get isOpenNow {
    final row = todayHours;
    if (row == null) return null;
    if (row.closed || row.open == null || row.close == null) return false;
    final openParts = row.open!.split(':');
    final closeParts = row.close!.split(':');
    if (openParts.length < 2 || closeParts.length < 2) return false;
    final oh = int.tryParse(openParts[0]);
    final om = int.tryParse(openParts[1]);
    final ch = int.tryParse(closeParts[0]);
    final cm = int.tryParse(closeParts[1]);
    if (oh == null || om == null || ch == null || cm == null) return false;
    final now = DateTime.now();
    final mins = now.hour * 60 + now.minute;
    return mins >= oh * 60 + om && mins < ch * 60 + cm;
  }

  String? get openStatusLabel {
    final open = isOpenNow;
    if (open == null) return null;
    if (open) {
      final close = todayHours?.close;
      return close != null ? 'Open · closes {time}'.trf({'time': close}) : 'Open now'.tr;
    }
    final row = todayHours;
    if (row?.closed == true) return 'Closed today'.tr;
    final openAt = row?.open;
    return openAt != null ? 'Closed · opens {time}'.trf({'time': openAt}) : 'Closed'.tr;
  }

  List<({String day, String label, bool closed, String? open, String? close, bool isToday})>
      get weeklyHours {
    final rows = <({String day, String label, String? open, String? close, bool closed, bool isToday})>[];
    for (final day in dayOrder) {
      final h = businessHours[day];
      if (h == null) continue;
      rows.add((
        day: day,
        label: dayLabels[day] ?? day,
        closed: h.closed,
        open: h.open,
        close: h.close,
        isToday: day == todayKey,
      ));
    }
    return rows;
  }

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

  factory DealerBranch.fromJson(Map<String, dynamic> json) {
    final hoursRaw = json['business_hours'];
    final hours = <String, DealerDayHours>{};
    if (hoursRaw is Map) {
      hoursRaw.forEach((key, value) {
        if (value is Map) {
          hours[key.toString()] = DealerDayHours.fromJson(
            Map<String, dynamic>.from(
              value.map((k, v) => MapEntry(k?.toString() ?? '', v)),
            ),
          );
        }
      });
    }

    return DealerBranch(
      id: _int(json['id']),
      name: _str(json['name']) ?? 'Branch',
      address: _str(json['address']),
      phone: _str(json['phone']),
      latitude: _doubleOrNull(json['latitude']),
      longitude: _doubleOrNull(json['longitude']),
      isPrimary: json['is_primary'] == true,
      businessHours: hours,
    );
  }
}

class DealerDayHours {
  const DealerDayHours({
    this.open,
    this.close,
    this.closed = false,
  });

  final String? open;
  final String? close;
  final bool closed;

  factory DealerDayHours.fromJson(Map<String, dynamic> json) {
    return DealerDayHours(
      open: json['open']?.toString(),
      close: json['close']?.toString(),
      closed: json['closed'] == true,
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
    this.favoritesCount,
    this.isFavorite = false,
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
  final int? favoritesCount;
  final bool isFavorite;
  final String? thumbnailUrl;
  final List<String> images;
  final Map<String, dynamic> specifications;

  DealerInventoryItem copyWith({
    int? favoritesCount,
    bool? isFavorite,
  }) {
    return DealerInventoryItem(
      id: id,
      slug: slug,
      title: title,
      description: description,
      price: price,
      category: category,
      categoryLabel: categoryLabel,
      model: model,
      year: year,
      kilometer: kilometer,
      drivingRange: drivingRange,
      batteryCapacity: batteryCapacity,
      peakPower: peakPower,
      accelerationTime: accelerationTime,
      viewsCount: viewsCount,
      favoritesCount: favoritesCount ?? this.favoritesCount,
      isFavorite: isFavorite ?? this.isFavorite,
      thumbnailUrl: thumbnailUrl,
      images: images,
      specifications: specifications,
    );
  }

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
      favoritesCount: json['favorites_count'] != null ? _int(json['favorites_count']) : null,
      isFavorite: json['is_favorite'] == true,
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

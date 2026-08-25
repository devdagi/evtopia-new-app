/// Product (EV) from API. Backend: ProductResource or DealerInventory::toCatalogCard().
class ProductModel {
  const ProductModel({
    required this.id,
    required this.name,
    this.thumbnail,
    this.price = 0,
    this.shortDescription,
    this.discountPrice,
    this.discountPercentage,
    this.rating,
    this.brand,
    this.model,
    this.year,
    this.visitCount,
    this.drivingRange,
    this.batteryCapacity,
    this.peakPower,
    this.accelerationTime,
    this.isFavorite = false,
    this.favoritesCount,
    this.createdAt,
    this.verifiedByEvtopia = false,
    this.source,
    this.catalogId,
    this.inventoryId,
    this.vehicleSlug,
    this.dealerSlug,
    this.dealerName,
    this.dealerLogo,
    this.dealerLocation,
  });

  /// Marketplace product id, or dealer inventory id when [isDealerListing].
  final int id;
  final String name;
  final String? thumbnail;
  final double price;
  final String? shortDescription;
  final double? discountPrice;
  final double? discountPercentage;
  final double? rating;
  final String? brand;
  final String? model;
  final int? year;
  /// Number of users who viewed this product (from API visit_count).
  final int? visitCount;
  /// Driving range e.g. "460 km".
  final String? drivingRange;
  /// Battery capacity e.g. "71.4 kWh".
  final String? batteryCapacity;
  /// Peak power e.g. "160 kW".
  final String? peakPower;
  /// 0-100 km/h acceleration e.g. "6.9s".
  final String? accelerationTime;
  /// Whether the current user has favorited this product.
  final bool isFavorite;
  /// Number of users who liked/favorited this product.
  final int? favoritesCount;
  /// The date the product was posted.
  final String? createdAt;
  /// Admin-marked "Verified By EVTOPIA" badge.
  final bool verifiedByEvtopia;

  /// `dealer_inventory` when from a dealer showroom feed.
  final String? source;
  /// Raw API id (e.g. `dealer-12` or numeric string).
  final String? catalogId;
  final int? inventoryId;
  final String? vehicleSlug;
  final String? dealerSlug;
  final String? dealerName;
  final String? dealerLogo;
  final String? dealerLocation;

  bool get isDealerListing =>
      source == 'dealer_inventory' ||
      (catalogId != null && catalogId!.startsWith('dealer-')) ||
      (vehicleSlug != null && vehicleSlug!.isNotEmpty) ||
      (dealerSlug != null && dealerSlug!.isNotEmpty);

  ProductModel copyWith({
    int? id,
    String? name,
    String? thumbnail,
    double? price,
    String? shortDescription,
    double? discountPrice,
    double? discountPercentage,
    double? rating,
    String? brand,
    String? model,
    int? year,
    int? visitCount,
    String? drivingRange,
    String? batteryCapacity,
    String? peakPower,
    String? accelerationTime,
    bool? isFavorite,
    int? favoritesCount,
    String? createdAt,
    bool? verifiedByEvtopia,
    String? source,
    String? catalogId,
    int? inventoryId,
    String? vehicleSlug,
    String? dealerSlug,
    String? dealerName,
    String? dealerLogo,
    String? dealerLocation,
  }) {
    return ProductModel(
      id: id ?? this.id,
      name: name ?? this.name,
      thumbnail: thumbnail ?? this.thumbnail,
      price: price ?? this.price,
      shortDescription: shortDescription ?? this.shortDescription,
      discountPrice: discountPrice ?? this.discountPrice,
      discountPercentage: discountPercentage ?? this.discountPercentage,
      rating: rating ?? this.rating,
      brand: brand ?? this.brand,
      model: model ?? this.model,
      year: year ?? this.year,
      visitCount: visitCount ?? this.visitCount,
      drivingRange: drivingRange ?? this.drivingRange,
      batteryCapacity: batteryCapacity ?? this.batteryCapacity,
      peakPower: peakPower ?? this.peakPower,
      accelerationTime: accelerationTime ?? this.accelerationTime,
      isFavorite: isFavorite ?? this.isFavorite,
      favoritesCount: favoritesCount ?? this.favoritesCount,
      createdAt: createdAt ?? this.createdAt,
      verifiedByEvtopia: verifiedByEvtopia ?? this.verifiedByEvtopia,
      source: source ?? this.source,
      catalogId: catalogId ?? this.catalogId,
      inventoryId: inventoryId ?? this.inventoryId,
      vehicleSlug: vehicleSlug ?? this.vehicleSlug,
      dealerSlug: dealerSlug ?? this.dealerSlug,
      dealerName: dealerName ?? this.dealerName,
      dealerLogo: dealerLogo ?? this.dealerLogo,
      dealerLocation: dealerLocation ?? this.dealerLocation,
    );
  }

  static int _int(dynamic v) =>
      v is int ? v : (v is num ? v.toInt() : int.tryParse(v?.toString() ?? '') ?? 0);
  static String? _str(dynamic v) => v?.toString();
  static double _double(dynamic v) => v is num ? v.toDouble() : (double.tryParse(v?.toString() ?? '') ?? 0);

  factory ProductModel.fromJson(Map<String, dynamic> json) {
    final idRaw = json['id']?.toString() ?? '';
    final dealer = json['dealer'];
    final dealerMap = dealer is Map
        ? Map<String, dynamic>.from(
            dealer.map((k, v) => MapEntry(k?.toString() ?? '', v)),
          )
        : null;

    final isDealer = json['source']?.toString() == 'dealer_inventory' ||
        idRaw.startsWith('dealer-') ||
        (json['vehicle_slug'] != null && json['vehicle_slug'].toString().isNotEmpty) ||
        dealerMap != null;

    int inventoryId = 0;
    if (json['inventory_id'] != null) {
      inventoryId = _int(json['inventory_id']);
    } else if (isDealer && idRaw.startsWith('dealer-')) {
      inventoryId = int.tryParse(idRaw.replaceFirst('dealer-', '')) ?? 0;
    }

    final id = isDealer ? inventoryId : _int(json['id']);

    return ProductModel(
      id: id,
      name: _str(json['name']) ?? '',
      thumbnail: _str(json['thumbnail']),
      price: _double(json['price']),
      shortDescription: _str(json['short_description']),
      discountPrice: json['discount_price'] != null && json['discount_price'] is num
          ? (json['discount_price'] as num).toDouble()
          : null,
      discountPercentage: json['discount_percentage'] != null && json['discount_percentage'] is num
          ? (json['discount_percentage'] as num).toDouble()
          : null,
      rating: json['rating'] != null && json['rating'] is num ? (json['rating'] as num).toDouble() : null,
      brand: _str(json['brand']),
      model: _str(json['model']),
      year: json['year'] != null ? _int(json['year']) : null,
      visitCount: json['visit_count'] != null ? _int(json['visit_count']) : null,
      drivingRange: _str(json['driving_range']),
      batteryCapacity: _str(json['battery_capacity']),
      peakPower: _str(json['peak_power']),
      accelerationTime: _str(json['acceleration_time']),
      isFavorite: json['is_favorite'] == true,
      favoritesCount: json['favorites_count'] != null ? _int(json['favorites_count']) : null,
      createdAt: _str(json['created_at']),
      verifiedByEvtopia: json['verified_by_evtopia'] == true,
      source: isDealer ? 'dealer_inventory' : _str(json['source']),
      catalogId: idRaw.isNotEmpty ? idRaw : null,
      inventoryId: isDealer ? inventoryId : null,
      vehicleSlug: _str(json['vehicle_slug']),
      dealerSlug: _str(dealerMap?['slug']),
      dealerName: _str(dealerMap?['showroom_name'] ?? dealerMap?['display_name']),
      dealerLogo: _str(dealerMap?['logo']),
      dealerLocation: _str(dealerMap?['location']),
    );
  }
}

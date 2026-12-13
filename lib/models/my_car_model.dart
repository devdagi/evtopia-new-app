import '../core/i18n/app_strings.dart';
/// Brand logo from admin (Brand Logos).
class BrandLogoModel {
  const BrandLogoModel({
    required this.id,
    required this.name,
    this.logoUrl,
  });

  final int id;
  final String name;
  final String? logoUrl;

  factory BrandLogoModel.fromJson(Map<String, dynamic> json) {
    final id = json['id'];
    return BrandLogoModel(
      id: (id is int) ? id : int.tryParse(id?.toString() ?? '0') ?? 0,
      name: (json['name'] as String?) ?? '',
      logoUrl: json['logo_url'] as String?,
    );
  }
}

/// Diagnose report from admin (PDF).
class DiagnoseReportModel {
  const DiagnoseReportModel({
    required this.id,
    this.customerVehicleId,
    this.title,
    this.notes,
    this.diagnoseDate,
    this.pdfUrl,
    this.pdfName,
    this.createdAt,
    this.batteryHealth,
  });

  final int id;
  final int? customerVehicleId;
  final String? title;
  final String? notes;
  final String? diagnoseDate;
  final String? pdfUrl;
  final String? pdfName;
  final String? createdAt;

  /// Battery state of health in % recorded with this report (null = N/A).
  final int? batteryHealth;

  factory DiagnoseReportModel.fromJson(Map<String, dynamic> json) {
    final id = json['id'];
    final vehicleId = json['customer_vehicle_id'];
    return DiagnoseReportModel(
      id: (id is int) ? id : int.tryParse(id?.toString() ?? '0') ?? 0,
      customerVehicleId: (vehicleId is int)
          ? vehicleId
          : int.tryParse(vehicleId?.toString() ?? ''),
      title: json['title'] as String?,
      notes: json['notes'] as String?,
      diagnoseDate: json['diagnose_date'] as String?,
      pdfUrl: json['pdf_url'] as String?,
      pdfName: json['pdf_name'] as String?,
      createdAt: json['created_at'] as String?,
      batteryHealth: VehicleInfo._percent(json['battery_health']),
    );
  }
}

/// My Car payload: vehicle(s) + latest report + history + brand logos.
class MyCarModel {
  const MyCarModel({
    this.vehicle,
    this.vehicles = const [],
    this.latestReport,
    this.diagnoseHistory = const [],
    this.brandLogos = const [],
    this.pendingTransfer,
  });

  final VehicleInfo? vehicle;
  final List<VehicleInfo> vehicles;
  final DiagnoseReportModel? latestReport;
  final List<DiagnoseReportModel> diagnoseHistory;
  final List<BrandLogoModel> brandLogos;
  final PendingTransferModel? pendingTransfer;

  bool get hasVehicle => vehicle != null || vehicles.isNotEmpty;

  List<DiagnoseReportModel> get allReports {
    final list = <DiagnoseReportModel>[];
    if (latestReport != null) {
      list.add(latestReport!);
    }
    list.addAll(diagnoseHistory);
    return list;
  }

  factory MyCarModel.fromJson(Map<String, dynamic> json) {
    final historyRaw = json['diagnose_history'];
    final history = <DiagnoseReportModel>[];
    if (historyRaw is List) {
      for (final item in historyRaw) {
        if (item is Map<String, dynamic>) {
          history.add(DiagnoseReportModel.fromJson(item));
        }
      }
    }

    final logosRaw = json['brand_logos'];
    final logos = <BrandLogoModel>[];
    if (logosRaw is List) {
      for (final item in logosRaw) {
        if (item is Map<String, dynamic>) {
          logos.add(BrandLogoModel.fromJson(item));
        }
      }
    }

    final primaryVehicle = json['vehicle'] != null
        ? VehicleInfo.fromJson(json['vehicle'] as Map<String, dynamic>)
        : null;

    final vehiclesRaw = json['vehicles'];
    final parsedVehicles = <VehicleInfo>[];
    if (vehiclesRaw is List) {
      for (final item in vehiclesRaw) {
        if (item is Map<String, dynamic>) {
          parsedVehicles.add(VehicleInfo.fromJson(item));
        }
      }
    } else if (primaryVehicle != null) {
      parsedVehicles.add(primaryVehicle);
    }

    final pendingRaw = json['pending_transfer'];
    final pending = pendingRaw is Map<String, dynamic>
        ? PendingTransferModel.fromJson(pendingRaw)
        : null;

    return MyCarModel(
      vehicle: primaryVehicle ?? (parsedVehicles.isNotEmpty ? parsedVehicles.first : null),
      vehicles: parsedVehicles,
      latestReport: json['latest_report'] != null
          ? DiagnoseReportModel.fromJson(
              json['latest_report'] as Map<String, dynamic>,
            )
          : null,
      diagnoseHistory: history,
      brandLogos: logos,
      pendingTransfer: pending,
    );
  }
}

/// Pending EV transfer request from another user.
class PendingTransferModel {
  const PendingTransferModel({
    required this.id,
    required this.senderName,
    required this.vehicleName,
    required this.vehicleMake,
    required this.vehicleModel,
    required this.vehicleYear,
    this.createdAt,
  });

  final int id;
  final String senderName;
  final String vehicleName;
  final String vehicleMake;
  final String vehicleModel;
  final String vehicleYear;
  final String? createdAt;

  factory PendingTransferModel.fromJson(Map<String, dynamic> json) {
    final id = json['id'];
    return PendingTransferModel(
      id: (id is int) ? id : int.tryParse(id?.toString() ?? '0') ?? 0,
      senderName: (json['sender_name'] as String?) ?? 'Sender',
      vehicleName: (json['vehicle_name'] as String?) ?? 'Electric Vehicle',
      vehicleMake: (json['vehicle_make'] as String?) ?? '',
      vehicleModel: (json['vehicle_model'] as String?) ?? '',
      vehicleYear: (json['vehicle_year'] as String?) ?? '',
      createdAt: json['created_at'] as String?,
    );
  }
}

/// EV info matching backend CustomerVehicleResource / UserModel.vehicle.
class VehicleInfo {
  const VehicleInfo({
    this.id,
    this.make,
    this.model,
    this.year,
    this.serviceDate,
    this.brandLogoId,
    this.logoUrl,
    this.imageUrl,
    this.batteryHealth,
    this.batteryHealthDate,
    this.plateNumber,
  });

  final int? id;
  final String? make;
  final String? model;
  final String? year;

  /// Plate number, saved by EVTOPIA reception when the car visits the showroom.
  final String? plateNumber;
  final String? serviceDate;
  final int? brandLogoId;
  final String? logoUrl;

  /// Picture of this make / model from the admin EV model catalog (may be null).
  final String? imageUrl;

  /// Battery state of health in % from the newest check-up report (null = N/A).
  final int? batteryHealth;

  /// Date of the report the battery health came from (yyyy-MM-dd).
  final String? batteryHealthDate;

  String get displayName {
    final parts = [make, model].where((e) => e != null && e.trim().isNotEmpty);
    if (parts.isEmpty) return 'My EV'.tr;
    return parts.join(' ');
  }

  factory VehicleInfo.fromJson(Map<String, dynamic> json) {
    final id = json['id'];
    final logoId = json['brand_logo_id'];
    return VehicleInfo(
      id: id == null
          ? null
          : (id is int ? id : int.tryParse(id.toString())),
      make: json['make'] as String?,
      model: json['model'] as String?,
      year: json['year']?.toString(),
      serviceDate: json['service_date'] as String?,
      brandLogoId: logoId == null
          ? null
          : (logoId is int ? logoId : int.tryParse(logoId.toString())),
      logoUrl: json['logo_url'] as String?,
      imageUrl: json['image_url'] as String?,
      batteryHealth: _percent(json['battery_health']),
      batteryHealthDate: json['battery_health_date'] as String?,
      plateNumber: (json['plate_number'] as String?)?.trim().isEmpty == true
          ? null
          : json['plate_number'] as String?,
    );
  }

  static int? _percent(dynamic value) {
    if (value == null) return null;
    final n = value is num ? value.round() : int.tryParse(value.toString().trim());
    if (n == null || n < 0 || n > 100) return null;
    return n;
  }

  Map<String, dynamic> toJson() => {
        if (id != null) 'id': id,
        if (make != null) 'make': make,
        if (model != null) 'model': model,
        if (year != null) 'year': year,
        if (plateNumber != null) 'plate_number': plateNumber,
        if (serviceDate != null) 'service_date': serviceDate,
        if (brandLogoId != null) 'brand_logo_id': brandLogoId,
        if (logoUrl != null) 'logo_url': logoUrl,
        if (imageUrl != null) 'image_url': imageUrl,
      };
}

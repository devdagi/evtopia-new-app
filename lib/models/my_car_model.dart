/// Diagnose report from admin (PDF).
class DiagnoseReportModel {
  const DiagnoseReportModel({
    required this.id,
    this.title,
    this.notes,
    this.diagnoseDate,
    this.pdfUrl,
    this.pdfName,
    this.createdAt,
  });

  final int id;
  final String? title;
  final String? notes;
  final String? diagnoseDate;
  final String? pdfUrl;
  final String? pdfName;
  final String? createdAt;

  factory DiagnoseReportModel.fromJson(Map<String, dynamic> json) {
    final id = json['id'];
    return DiagnoseReportModel(
      id: (id is int) ? id : int.tryParse(id?.toString() ?? '0') ?? 0,
      title: json['title'] as String?,
      notes: json['notes'] as String?,
      diagnoseDate: json['diagnose_date'] as String?,
      pdfUrl: json['pdf_url'] as String?,
      pdfName: json['pdf_name'] as String?,
      createdAt: json['created_at'] as String?,
    );
  }
}

/// My Car payload: vehicle + latest report + history.
class MyCarModel {
  const MyCarModel({
    this.vehicle,
    this.latestReport,
    this.diagnoseHistory = const [],
  });

  final VehicleInfo? vehicle;
  final DiagnoseReportModel? latestReport;
  final List<DiagnoseReportModel> diagnoseHistory;

  bool get hasVehicle => vehicle != null;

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

    return MyCarModel(
      vehicle: json['vehicle'] != null
          ? VehicleInfo.fromJson(json['vehicle'] as Map<String, dynamic>)
          : null,
      latestReport: json['latest_report'] != null
          ? DiagnoseReportModel.fromJson(
              json['latest_report'] as Map<String, dynamic>,
            )
          : null,
      diagnoseHistory: history,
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
  });

  final int? id;
  final String? make;
  final String? model;
  final String? year;
  final String? serviceDate;

  String get displayName {
    final parts = [make, model].where((e) => e != null && e!.trim().isNotEmpty);
    if (parts.isEmpty) return 'My EV';
    return parts.join(' ');
  }

  factory VehicleInfo.fromJson(Map<String, dynamic> json) {
    final id = json['id'];
    return VehicleInfo(
      id: id == null
          ? null
          : (id is int ? id : int.tryParse(id.toString())),
      make: json['make'] as String?,
      model: json['model'] as String?,
      year: json['year']?.toString(),
      serviceDate: json['service_date'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
        if (id != null) 'id': id,
        if (make != null) 'make': make,
        if (model != null) 'model': model,
        if (year != null) 'year': year,
        if (serviceDate != null) 'service_date': serviceDate,
      };
}

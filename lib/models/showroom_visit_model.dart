import 'my_car_model.dart';

/// The customer's car at the EVTOPIA showroom (GET /api/my-car/showroom).
class ShowroomData {
  const ShowroomData({this.active, this.history = const [], this.refreshSeconds = 15});

  /// The visit in progress (checked in, ready to pay, or paid and waiting to be collected).
  final ShowroomVisit? active;

  /// Past visits, newest first.
  final List<ShowroomVisit> history;

  /// How often the app should check again while a visit is in progress.
  final int refreshSeconds;

  static const empty = ShowroomData();

  factory ShowroomData.fromJson(Map<String, dynamic> json) {
    final active = json['active'];
    final history = json['history'];
    final seconds = json['refresh_seconds'];
    return ShowroomData(
      active: active is Map<String, dynamic> ? ShowroomVisit.fromJson(active) : null,
      history: history is List
          ? history.whereType<Map<String, dynamic>>().map(ShowroomVisit.fromJson).toList()
          : const [],
      refreshSeconds: seconds is num && seconds >= 5 ? seconds.toInt() : 15,
    );
  }
}

class ShowroomStep {
  const ShowroomStep({required this.key, required this.label, required this.done, this.at});

  final String key;
  final String label;
  final bool done;
  final DateTime? at;

  factory ShowroomStep.fromJson(Map<String, dynamic> json) => ShowroomStep(
        key: json['key']?.toString() ?? '',
        label: json['label']?.toString() ?? '',
        done: json['done'] == true,
        at: _date(json['at']),
      );
}

class ShowroomItem {
  const ShowroomItem({required this.name, required this.priceLabel});

  final String name;
  final String priceLabel;

  factory ShowroomItem.fromJson(Map<String, dynamic> json) => ShowroomItem(
        name: json['name']?.toString() ?? '',
        priceLabel: json['price_label']?.toString() ?? '',
      );
}

/// The My EV car a visit was for.
class ShowroomCar {
  const ShowroomCar({required this.id, required this.name, this.plate, this.logoUrl});

  final int id;
  final String name;
  final String? plate;
  final String? logoUrl;

  static ShowroomCar? fromJson(Object? json) {
    if (json is! Map<String, dynamic>) return null;
    final id = (json['id'] as num?)?.toInt();
    if (id == null) return null;
    String? opt(String k) {
      final v = json[k]?.toString();
      return v == null || v.isEmpty ? null : v;
    }

    return ShowroomCar(id: id, name: json['name']?.toString() ?? '', plate: opt('plate'), logoUrl: opt('logo_url'));
  }
}

class ShowroomVisit {
  const ShowroomVisit({
    required this.id,
    required this.status,
    required this.plate,
    required this.car,
    required this.headline,
    required this.message,
    required this.steps,
    required this.items,
    required this.subtotalLabel,
    required this.totalLabel,
    this.code,
    this.color,
    this.discountLabel,
    this.paymentLabel,
    this.checkedInAt,
    this.paidAt,
    this.collectedAt,
    this.km,
    this.batteryPercent,
    this.vehicle,
    this.reports = const [],
    this.reportsPending = 0,
    this.receiptUrl,
    this.imageUrl,
  });

  /// Photo of the car (the one My EV shows), or null.
  final String? imageUrl;

  /// Km and battery % when the car arrived.
  final int? km;
  final int? batteryPercent;

  /// The My EV car this visit was for.
  final ShowroomCar? vehicle;

  /// Diagnose reports from this visit that EVTOPIA approved (open as PDF).
  final List<DiagnoseReportModel> reports;

  /// Reports from this visit still being checked by EVTOPIA.
  final int reportsPending;

  /// The paid receipt (web page), once paid.
  final String? receiptUrl;

  final int id;
  final String? code;

  /// in_service, finished (ready, waiting for payment), paid, out (collected).
  final String status;
  final String plate;
  final String car;
  final String? color;
  final String headline;
  final String message;
  final List<ShowroomStep> steps;
  final List<ShowroomItem> items;
  final String subtotalLabel;
  final String? discountLabel;
  final String totalLabel;
  final String? paymentLabel;
  final DateTime? checkedInAt;
  final DateTime? paidAt;
  final DateTime? collectedAt;

  bool get inService => status == 'in_service';
  bool get waitingForPayment => status == 'finished';
  bool get paid => status == 'paid';
  bool get collected => status == 'out';

  /// Index of the step the car is at now (the first one not done yet).
  int get currentStep {
    final i = steps.indexWhere((s) => !s.done);
    return i == -1 ? steps.length - 1 : i;
  }

  /// Changes whenever anything the customer sees changes (used to animate updates).
  String get signature => '$id|$status|$totalLabel|${items.length}|${reports.length}|$reportsPending';

  factory ShowroomVisit.fromJson(Map<String, dynamic> json) {
    final steps = json['steps'];
    final items = json['items'];
    String? opt(String k) {
      final v = json[k]?.toString();
      return v == null || v.isEmpty ? null : v;
    }

    return ShowroomVisit(
      id: (json['id'] as num?)?.toInt() ?? 0,
      code: opt('code'),
      status: json['status']?.toString() ?? '',
      plate: json['plate']?.toString() ?? '',
      car: json['car']?.toString() ?? '',
      color: opt('color'),
      headline: json['headline']?.toString() ?? '',
      message: json['message']?.toString() ?? '',
      steps: steps is List
          ? steps.whereType<Map<String, dynamic>>().map(ShowroomStep.fromJson).toList()
          : const [],
      items: items is List
          ? items.whereType<Map<String, dynamic>>().map(ShowroomItem.fromJson).toList()
          : const [],
      subtotalLabel: json['subtotal_label']?.toString() ?? '',
      discountLabel: opt('discount_label'),
      totalLabel: json['total_label']?.toString() ?? '',
      paymentLabel: opt('payment_label'),
      checkedInAt: _date(json['checked_in_at']),
      paidAt: _date(json['paid_at']),
      collectedAt: _date(json['collected_at']),
      km: (json['km'] as num?)?.toInt(),
      batteryPercent: (json['battery_percent'] as num?)?.toInt(),
      vehicle: ShowroomCar.fromJson(json['vehicle']),
      reports: json['reports'] is List
          ? (json['reports'] as List).whereType<Map<String, dynamic>>().map(DiagnoseReportModel.fromJson).toList()
          : const [],
      reportsPending: (json['reports_pending'] as num?)?.toInt() ?? 0,
      receiptUrl: opt('receipt_url'),
      imageUrl: opt('image_url'),
    );
  }
}

DateTime? _date(Object? raw) {
  if (raw == null) return null;
  return DateTime.tryParse(raw.toString())?.toLocal();
}

import 'package:dio/dio.dart';

import '../core/constants/api_constants.dart';
import '../core/network/api_client.dart';

/// Service request payload matching evtopia-ecom ServiceRequestController store().
class ServiceRequestPayload {
  const ServiceRequestPayload({
    required this.name,
    required this.phone,
    required this.carModel,
    required this.requestedDate,
    required this.requestedTime,
    this.description,
    this.serviceId,
  });

  final String name;
  final String phone;
  final String carModel;
  final String requestedDate; // YYYY-MM-DD
  final String requestedTime;
  final String? description;
  final int? serviceId;

  Map<String, dynamic> toJson() => {
        'name': name,
        'phone': phone,
        'car_model': carModel,
        'requested_date': requestedDate,
        'requested_time': requestedTime,
        if (description != null && description!.isNotEmpty) 'description': description,
        if (serviceId != null) 'service_id': serviceId,
      };
}

/// Response from POST /api/service-requests (auth required).
class ServiceRequestResponse {
  const ServiceRequestResponse({
    required this.success,
    this.message,
  });

  final bool success;
  final String? message;

  factory ServiceRequestResponse.fromJson(Map<String, dynamic> json) {
    return ServiceRequestResponse(
      success: json['success'] == true,
      message: json['message']?.toString(),
    );
  }
}

/// Model for a submitted service request from GET /api/service-requests.
class ServiceRequestItem {
  const ServiceRequestItem({
    required this.id,
    this.carModel,
    this.name,
    this.phone,
    this.requestedDate,
    this.requestedTime,
    this.description,
    this.status,
    this.serviceTitle,
    this.createdAt,
  });

  final int id;
  final String? carModel;
  final String? name;
  final String? phone;
  final String? requestedDate;
  final String? requestedTime;
  final String? description;
  final String? status;
  final String? serviceTitle;
  final String? createdAt;

  factory ServiceRequestItem.fromJson(Map<String, dynamic> json) {
    final id = json['id'];
    String? title;
    final svc = json['service'];
    if (svc is Map<String, dynamic>) {
      title = (svc['title'] ?? svc['name']) as String?;
    }

    return ServiceRequestItem(
      id: (id is int) ? id : int.tryParse(id?.toString() ?? '0') ?? 0,
      carModel: json['car_model'] as String?,
      name: json['name'] as String?,
      phone: json['phone'] as String?,
      requestedDate: json['requested_date'] as String?,
      requestedTime: json['requested_time'] as String?,
      description: json['description'] as String?,
      status: json['status'] as String?,
      serviceTitle: title,
      createdAt: json['created_at'] as String?,
    );
  }
}

/// Calls evtopia-ecom GET & POST /api/service-requests (requires auth).
class ServiceRequestService {
  ServiceRequestService(this._api);

  final ApiClient _api;

  /// Submit a service request. Requires authenticated user (Bearer token).
  Future<ServiceRequestResponse?> submitRequest(ServiceRequestPayload payload) async {
    try {
      final response = await _api.dio.post<Map<String, dynamic>>(
        ApiConstants.serviceRequestsPath,
        data: payload.toJson(),
      );
      if (response.statusCode != 200 && response.statusCode != 201) return null;
      final data = response.data;
      if (data == null) return null;
      return ServiceRequestResponse.fromJson(data);
    } on DioException {
      rethrow;
    }
  }

  /// Fetch user's service requests from GET /api/service-requests.
  Future<List<ServiceRequestItem>> fetchMyRequests() async {
    try {
      final response = await _api.dio.get<Map<String, dynamic>>(
        ApiConstants.serviceRequestsPath,
      );
      if (response.statusCode == 200 && response.data != null) {
        final body = response.data!;
        final data = body['data'];
        List items = const [];
        if (data is Map<String, dynamic> && data['data'] is List) {
          items = data['data'] as List;
        } else if (data is List) {
          items = data;
        }
        return items
            .whereType<Map<String, dynamic>>()
            .map(ServiceRequestItem.fromJson)
            .toList();
      }
      return const [];
    } on DioException {
      rethrow;
    }
  }
}

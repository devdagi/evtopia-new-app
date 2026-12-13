import 'package:dio/dio.dart';
import '../core/i18n/app_strings.dart';

class ApiErrorDetails {
  const ApiErrorDetails({
    required this.message,
    this.retryAfterSeconds,
  });

  final String message;
  final int? retryAfterSeconds;
}

int? parseRetryAfterSeconds(DioException e) {
  final data = e.response?.data;
  if (data is Map) {
    final value = data['retry_after'];
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value);
  }

  final header = e.response?.headers.value('retry-after');
  if (header != null) {
    return int.tryParse(header);
  }

  return null;
}

String? extractApiMessage(dynamic data) {
  if (data is Map<String, dynamic>) {
    return data['message'] as String? ?? data['error'] as String?;
  }
  return null;
}

ApiErrorDetails parseApiError(
  DioException e, {
  String fallback = 'Something went wrong.',
}) {
  final data = e.response?.data;
  final message = extractApiMessage(data);
  final status = e.response?.statusCode;

  if (status == 429) {
    return ApiErrorDetails(
      message: message ?? 'Please wait before trying again.'.tr,
      retryAfterSeconds: parseRetryAfterSeconds(e) ?? 10,
    );
  }

  if (message != null &&
      (status == 403 || status == 401 || status == 400 || status == 422)) {
    return ApiErrorDetails(message: message);
  }

  if (e.type == DioExceptionType.connectionTimeout ||
      e.type == DioExceptionType.receiveTimeout ||
      e.type == DioExceptionType.connectionError) {
    return ApiErrorDetails(message: 'Network error. Check your connection.'.tr);
  }

  return ApiErrorDetails(message: message ?? e.message ?? fallback.tr);
}

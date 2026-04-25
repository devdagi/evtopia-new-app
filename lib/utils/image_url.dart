import '../core/constants/api_constants.dart';

/// Build full URL for image if path is relative.
String imageUrl(String? path) {
  if (path == null || path.isEmpty) return '';
  if (path.startsWith('http://') || path.startsWith('https://')) return path;
  final base = ApiConstants.baseUrl.replaceFirst(RegExp(r'/$'), '');
  final p = path.startsWith('/') ? path : '/$path';
  return '$base$p';
}

/// Format a price number with comma separators. e.g. 1234567 → "1,234,567"
String formatPrice(num value) {
  return value
      .toStringAsFixed(0)
      .replaceAllMapped(RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'), (m) => '${m[1]},');
}

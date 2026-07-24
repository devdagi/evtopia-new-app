import 'package:dio/dio.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';

import '../widgets/optimized_network_image.dart';

/// Shared helpers so pull-to-refresh / refresh buttons never serve stale API or image cache.
class ForceRefresh {
  ForceRefresh._();

  /// Bust browser/proxy/HTTP caches on Dio GETs.
  static Options? dioOptions({required bool forceRefresh}) {
    if (!forceRefresh) return null;
    return Options(
      headers: const {
        'Cache-Control': 'no-cache',
        'Pragma': 'no-cache',
      },
    );
  }

  /// Extra query param so intermediaries cannot reuse a prior response.
  static Map<String, dynamic> queryParams({
    required bool forceRefresh,
    Map<String, dynamic>? base,
  }) {
    final map = <String, dynamic>{...?base};
    if (forceRefresh) {
      map['_ts'] = DateTime.now().millisecondsSinceEpoch;
    }
    return map;
  }

  /// Clear disk + memory image caches (full wipe).
  static Future<void> clearImageCaches() async {
    try {
      await DefaultCacheManager().emptyCache();
    } on Object {
      // ignore
    }
    try {
      PaintingBinding.instance.imageCache.clear();
      PaintingBinding.instance.imageCache.clearLiveImages();
    } on Object {
      // ignore
    }
  }

  /// Evict specific URLs, then optionally wipe everything if [alsoClearAll] is true.
  static Future<void> evictUrls(
    Iterable<String?> urls, {
    bool alsoClearAll = false,
  }) async {
    for (final url in urls) {
      if (url == null || url.isEmpty) continue;
      await OptimizedNetworkImage.evict(url);
    }
    if (alsoClearAll) {
      await clearImageCaches();
    }
  }
}

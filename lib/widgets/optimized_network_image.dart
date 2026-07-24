import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import 'skeleton_loader.dart';

/// Disk-cached network image that decodes near display size to reduce memory and jank.
///
/// Pass [cacheWidth] / [cacheHeight] in logical pixels; they are scaled by device
/// pixel ratio for [CachedNetworkImage.memCacheWidth] / [memCacheHeight].
/// When omitted, defaults to ~400 logical px wide so list cards stay light.
class OptimizedNetworkImage extends StatelessWidget {
  const OptimizedNetworkImage({
    super.key,
    required this.url,
    this.cacheWidth,
    this.cacheHeight,
    this.fit = BoxFit.cover,
    this.errorBuilder,
    this.width,
    this.height,
  });

  final String url;
  /// Logical display width hint for decode/cache sizing.
  final double? cacheWidth;
  /// Logical display height hint for decode/cache sizing.
  final double? cacheHeight;
  final BoxFit fit;
  final ImageErrorWidgetBuilder? errorBuilder;
  final double? width;
  final double? height;

  static const double _defaultLogicalWidth = 400;

  /// Remove a URL from the disk/memory image cache (e.g. after pull-to-refresh).
  static Future<void> evict(String url) async {
    if (url.isEmpty) return;
    try {
      await CachedNetworkImage.evictFromCache(url);
    } on Object {
      // Ignore eviction failures.
    }
  }

  @override
  Widget build(BuildContext context) {
    if (url.isEmpty) {
      return errorBuilder?.call(context, Object(), StackTrace.current) ??
          const ColoredBox(color: Colors.grey, child: SizedBox.expand());
    }

    final dpr = MediaQuery.devicePixelRatioOf(context);
    final logicalW = cacheWidth ?? width ?? _defaultLogicalWidth;
    final memW = ((logicalW * dpr).round()).clamp(1, 4096).toInt();
    final int? memH = cacheHeight != null
        ? ((cacheHeight! * dpr).round()).clamp(1, 4096).toInt()
        : (height != null
            ? ((height! * dpr).round()).clamp(1, 4096).toInt()
            : null);

    Widget defaultError(BuildContext context, Object error, StackTrace? stack) {
      return errorBuilder?.call(context, error, stack) ??
          ColoredBox(
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
            child: const SizedBox.expand(),
          );
    }

    return CachedNetworkImage(
      imageUrl: url,
      width: width,
      height: height,
      fit: fit,
      memCacheWidth: memW,
      memCacheHeight: memH,
      fadeInDuration: const Duration(milliseconds: 200),
      fadeOutDuration: const Duration(milliseconds: 100),
      placeholder: (context, _) => const _ImagePlaceholder(),
      errorWidget: (context, _, error) =>
          defaultError(context, error, StackTrace.current),
    );
  }
}

class _ImagePlaceholder extends StatelessWidget {
  const _ImagePlaceholder();

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final base = isDark ? Colors.grey.shade800 : Colors.grey.shade300;
    return Shimmer(
      child: ColoredBox(
        color: base,
        child: const SizedBox.expand(),
      ),
    );
  }
}

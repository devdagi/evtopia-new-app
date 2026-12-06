import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'optimized_network_image.dart';

/// Renders brand logos from network. Android cannot decode SVG via [Image.network],
/// so SVG URLs use [SvgPicture.network]; raster formats use [OptimizedNetworkImage].
class BrandLogoImage extends StatelessWidget {
  const BrandLogoImage({
    super.key,
    required this.url,
    this.width,
    this.height,
    this.fit = BoxFit.contain,
    this.color,
  });

  final String url;
  final double? width;
  final double? height;
  final BoxFit fit;
  final Color? color;

  bool get _isSvg {
    final path = url.split('?').first.toLowerCase();
    return path.endsWith('.svg');
  }

  @override
  Widget build(BuildContext context) {
    if (url.isEmpty) {
      return Icon(
        Icons.electric_car_rounded,
        size: height ?? width ?? 40,
        color: color ?? Colors.white54,
      );
    }

    if (_isSvg) {
      return SvgPicture.network(
        url,
        width: width,
        height: height,
        fit: fit,
        colorFilter: color == null
            ? null
            : ColorFilter.mode(color!, BlendMode.srcIn),
        placeholderBuilder: (_) => SizedBox(
          width: width,
          height: height,
          child: const Center(
            child: SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          ),
        ),
      );
    }

    final size = height ?? width ?? 40;
    return OptimizedNetworkImage(
      url: url,
      width: width,
      height: height,
      // Limit the width only, so wide or tall logos keep their shape (setting both
      // would squash them into a square); 2x keeps them sharp in small tiles.
      cacheWidth: (width ?? height ?? 64) * 2,
      fit: fit,
      errorBuilder: (_, __, ___) => Icon(
        Icons.electric_car_rounded,
        size: size,
        color: color ?? Colors.white54,
      ),
    );
  }
}

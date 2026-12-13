import 'package:flutter/material.dart';

import '../utils/image_url.dart';
import 'optimized_network_image.dart';
import '../core/i18n/app_strings.dart';

/// Compact dealer chip for product cards (logo + showroom name).
class DealerBadge extends StatelessWidget {
  const DealerBadge({
    super.key,
    this.name,
    this.logo,
    this.compact = true,
  });

  final String? name;
  final String? logo;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final label = (name != null && name!.isNotEmpty) ? name! : 'Dealer'.tr;
    final url = imageUrl(logo);
    final padH = compact ? 6.0 : 10.0;
    final padV = compact ? 3.0 : 5.0;
    final fontSize = compact ? 9.5 : 11.0;
    final logoSize = compact ? 14.0 : 18.0;

    return Container(
      constraints: BoxConstraints(maxWidth: compact ? 140 : 200),
      padding: EdgeInsets.symmetric(horizontal: padH, vertical: padV),
      decoration: BoxDecoration(
        color: const Color(0xFF0F172A).withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(8),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.2),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (url.isNotEmpty)
            ClipRRect(
              borderRadius: BorderRadius.circular(logoSize),
              child: OptimizedNetworkImage(
                url: url,
                width: logoSize,
                height: logoSize,
                fit: BoxFit.cover,
                cacheWidth: 48,
              ),
            )
          else
            Container(
              width: logoSize,
              height: logoSize,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.15),
                shape: BoxShape.circle,
              ),
              child: Text(
                label.isNotEmpty ? label[0].toUpperCase() : '?',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: fontSize - 1,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          SizedBox(width: compact ? 4 : 6),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: Colors.white,
                fontSize: fontSize,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

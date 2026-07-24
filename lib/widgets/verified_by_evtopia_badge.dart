import 'package:flutter/material.dart';

/// Compact green badge: "Verified By EVTOPIA".
class VerifiedByEvtopiaBadge extends StatelessWidget {
  const VerifiedByEvtopiaBadge({
    super.key,
    this.compact = false,
  });

  /// Smaller padding/font for list cards.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final padH = compact ? 6.0 : 10.0;
    final padV = compact ? 3.0 : 5.0;
    final fontSize = compact ? 9.0 : 11.0;
    final iconSize = compact ? 11.0 : 14.0;

    return Container(
      padding: EdgeInsets.symmetric(horizontal: padH, vertical: padV),
      decoration: BoxDecoration(
        color: const Color(0xFF2E7D32),
        borderRadius: BorderRadius.circular(compact ? 6 : 8),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.18),
            blurRadius: 4,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.verified_rounded, size: iconSize, color: Colors.white),
          SizedBox(width: compact ? 3 : 5),
          Text(
            'Verified By EVTOPIA',
            style: TextStyle(
              color: Colors.white,
              fontSize: fontSize,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.2,
            ),
          ),
        ],
      ),
    );
  }
}

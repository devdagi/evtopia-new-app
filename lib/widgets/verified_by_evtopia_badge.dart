import 'package:flutter/material.dart';

/// Premium glassmorphic emerald badge: "Verified by EVTOPIA".
class VerifiedByEvtopiaBadge extends StatelessWidget {
  const VerifiedByEvtopiaBadge({
    super.key,
    this.compact = false,
  });

  /// Smaller padding/font for list cards and image overlays.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final padH = compact ? 8.0 : 12.0;
    final padV = compact ? 4.0 : 6.0;
    final fontSize = compact ? 9.0 : 11.0;
    final iconSize = compact ? 12.0 : 15.0;

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(50),
        boxShadow: [
          // Soft ambient emerald glow
          BoxShadow(
            color: const Color(0xFF10B981).withValues(alpha: 0.4),
            blurRadius: compact ? 8 : 12,
            spreadRadius: 0,
            offset: const Offset(0, 2),
          ),
          // Subtle drop shadow for depth over light or dark background
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.2),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(50),
        child: Container(
          padding: EdgeInsets.symmetric(horizontal: padH, vertical: padV),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color(0xFF10B981), // Emerald 500
                Color(0xFF059669), // Emerald 600
                Color(0xFF047857), // Emerald 700
              ],
            ),
            borderRadius: BorderRadius.circular(50),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.35),
              width: 0.8,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Icon(
                Icons.verified_rounded,
                size: iconSize,
                color: Colors.white,
                shadows: [
                  Shadow(
                    color: Colors.black.withValues(alpha: 0.3),
                    blurRadius: 2,
                    offset: const Offset(0, 1),
                  ),
                ],
              ),
              SizedBox(width: compact ? 4.0 : 6.0),
              RichText(
                text: TextSpan(
                  children: [
                    TextSpan(
                      text: 'VERIFIED BY ',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.92),
                        fontSize: fontSize,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.5,
                        shadows: [
                          Shadow(
                            color: Colors.black.withValues(alpha: 0.3),
                            blurRadius: 2,
                            offset: const Offset(0, 1),
                          ),
                        ],
                      ),
                    ),
                    TextSpan(
                      text: 'EVTOPIA',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: fontSize,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.8,
                        shadows: [
                          Shadow(
                            color: Colors.black.withValues(alpha: 0.3),
                            blurRadius: 2,
                            offset: const Offset(0, 1),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}


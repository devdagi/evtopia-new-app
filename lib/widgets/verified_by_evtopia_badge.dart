import 'package:flutter/material.dart';
import '../core/i18n/app_strings.dart';

/// Premium glassmorphic blue badge: "Verified by EVTOPIA".
class VerifiedByEvtopiaBadge extends StatelessWidget {
  const VerifiedByEvtopiaBadge({
    super.key,
    this.compact = false,
  });

  /// Smaller padding/font for list cards and image overlays.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final padH = compact ? 7.0 : 12.0;
    final padV = compact ? 3.5 : 6.0;
    final fontSize = compact ? 9.5 : 11.0;
    final iconSize = compact ? 11.0 : 15.0;

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(50),
        boxShadow: [
          // Soft ambient blue glow
          BoxShadow(
            color: const Color(0xFF2563EB).withValues(alpha: 0.4),
            blurRadius: compact ? 6 : 12,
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
                Color(0xFF3B82F6), // Blue 500
                Color(0xFF2563EB), // Blue 600
                Color(0xFF1D4ED8), // Blue 700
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
              SizedBox(width: compact ? 3.5 : 6.0),
              if (compact)
                Text(
                  'Verified'.tr,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: fontSize,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.3,
                    shadows: [
                      Shadow(
                        color: Colors.black.withValues(alpha: 0.3),
                        blurRadius: 2,
                        offset: const Offset(0, 1),
                      ),
                    ],
                  ),
                )
              else
                RichText(
                  text: TextSpan(
                    children: [
                      TextSpan(
                        text: 'VERIFIED BY '.tr,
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


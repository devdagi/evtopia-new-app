import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/article_language_provider.dart';

/// EN / አማ switch for articles. [onLight] styles it for a light header
/// (the default suits the dark photo headers).
class ArticleLanguageToggle extends ConsumerWidget {
  const ArticleLanguageToggle({super.key, this.onLight = false});

  final bool onLight;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lang = ref.watch(articleLanguageProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final light = onLight && !isDark;
    final pillOn = light ? const Color(0xFF22272A) : Colors.white;
    final textOn = light ? Colors.white : const Color(0xFF0E1A14);
    final textOff = light ? const Color(0xFF22272A) : Colors.white;
    Widget option(String code, String label) {
      final selected = lang == code;
      return Semantics(
        button: true,
        selected: selected,
        label: code == 'am' ? 'Amharic' : 'English',
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            if (selected) return;
            HapticFeedback.selectionClick();
            ref.read(articleLanguageProvider.notifier).set(code);
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: selected ? pillOn : Colors.transparent,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: selected ? textOn : textOff,
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: light ? Colors.white : Colors.black.withValues(alpha: 0.28),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: light ? const Color(0xFFE6E8EB) : Colors.white.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [option('en', 'EN'), option('am', 'አማ')],
      ),
    );
  }
}

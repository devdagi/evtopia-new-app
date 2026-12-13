import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/i18n/app_strings.dart';
import '../providers/app_language_provider.dart';

/// Name of a language in its own script, as shown in the picker.
String languageName(String code) => code == 'am' ? 'አማርኛ' : 'English';

/// Bottom sheet to switch the whole app between English and Amharic.
void showLanguagePickerSheet(BuildContext context, WidgetRef ref) {
  final current = ref.read(appLanguageProvider);
  final theme = Theme.of(context);

  showModalBottomSheet<void>(
    context: context,
    backgroundColor: theme.colorScheme.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (sheetContext) {
      Widget option(String code, String subtitle) {
        final selected = code == current;
        return Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: ListTile(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: BorderSide(
                color: selected
                    ? theme.colorScheme.primary
                    : theme.colorScheme.outlineVariant.withValues(alpha: 0.5),
              ),
            ),
            tileColor: selected ? theme.colorScheme.primary.withValues(alpha: 0.08) : null,
            leading: CircleAvatar(
              radius: 18,
              backgroundColor: theme.colorScheme.primary.withValues(alpha: selected ? 0.16 : 0.08),
              child: Text(
                code == 'am' ? 'አ' : 'En',
                style: TextStyle(color: theme.colorScheme.primary, fontWeight: FontWeight.w800, fontSize: 14),
              ),
            ),
            title: Text(languageName(code), style: const TextStyle(fontWeight: FontWeight.w600)),
            subtitle: Text(subtitle),
            trailing: selected ? Icon(Icons.check_circle_rounded, color: theme.colorScheme.primary) : null,
            onTap: () async {
              HapticFeedback.selectionClick();
              Navigator.pop(sheetContext);
              await ref.read(appLanguageProvider.notifier).set(code);
            },
          ),
        );
      }

      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: theme.colorScheme.outlineVariant,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Choose language'.tr,
                style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 6),
              Text(
                'The whole app changes, including articles.'.tr,
                style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              option('en', 'English'),
              option('am', 'Amharic'),
            ],
          ),
        ),
      );
    },
  );
}

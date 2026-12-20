import 'package:flutter/material.dart';

import '../services/app_strings.dart';
import '../services/document_i18n.dart';

/// Asks which language an invoice / receipt / report should be printed in.
/// Returns 'ar', 'fr' or 'en', or null when the user dismisses the sheet.
/// The app language is pre-selected, so most of the time one tap is enough.
Future<String?> pickDocumentLanguage(BuildContext context) {
  final current = DocumentI18n.defaultLanguage();
  const options = [
    ('ar', 'العربية'),
    ('fr', 'Français'),
    ('en', 'English'),
  ];
  return showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(AppStrings.current('لغة المستند'),
                style: Theme.of(ctx).textTheme.titleLarge),
            const SizedBox(height: 4),
            Text(
              AppStrings.current('اختر لغة الفاتورة أو التقرير قبل الطباعة أو المشاركة'),
              style: Theme.of(ctx).textTheme.bodyMedium?.copyWith(color: Colors.black54),
            ),
            const SizedBox(height: 8),
            for (final option in options)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  option.$1 == current ? Icons.radio_button_checked : Icons.radio_button_off,
                  color: option.$1 == current ? const Color(0xFF176B57) : null,
                ),
                title: Text(option.$2),
                onTap: () => Navigator.pop(ctx, option.$1),
              ),
          ],
        ),
      ),
    ),
  );
}

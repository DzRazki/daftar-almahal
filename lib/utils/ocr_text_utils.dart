/// Shared normalization helpers for Arabic/French invoice and profile OCR.
class OcrTextUtils {
  static String normalizeDigits(String value) {
    const arabic = '٠١٢٣٤٥٦٧٨٩';
    const persian = '۰۱۲۳۴۵۶۷۸۹';
    var result = value;
    for (var i = 0; i < 10; i++) {
      result = result.replaceAll(arabic[i], '$i').replaceAll(persian[i], '$i');
    }
    return result;
  }

  static String normalizeArabic(String value) => normalizeDigits(value)
      .replaceAll('أ', 'ا')
      .replaceAll('إ', 'ا')
      .replaceAll('آ', 'ا')
      .replaceAll('ى', 'ي');

  /// Parses common Algerian/French formats such as 1250,50, 1 250,00,
  /// 1.250,00 and 1,250.00 without treating a thousands separator as decimal.
  static double? parseLocalizedNumber(String value) {
    var text = normalizeDigits(value).toLowerCase()
        .replaceAll('٫', ',')
        .replaceAll('٬', '')
        .replaceAll('\u00A0', '')
        .replaceAll(RegExp(r'[\s\u202F]'), '')
        .replaceAll(RegExp(r'(dzd|da|دج)'), '')
        .replaceAll(RegExp(r'[^0-9, .+\-]'), '');
    text = text.replaceAll(' ', '');
    if (text.isEmpty) return null;

    final comma = text.lastIndexOf(',');
    final dot = text.lastIndexOf('.');
    if (comma >= 0 && dot >= 0) {
      if (comma > dot) {
        text = text.replaceAll('.', '').replaceAll(',', '.');
      } else {
        text = text.replaceAll(',', '');
      }
    } else if (comma >= 0) {
      final decimals = text.length - comma - 1;
      text = decimals == 1 || decimals == 2
          ? text.replaceAll(',', '.')
          : text.replaceAll(',', '');
    } else if (dot >= 0) {
      final decimals = text.length - dot - 1;
      if (decimals == 3 && RegExp(r'^\d{1,3}(?:\.\d{3})+$').hasMatch(text)) {
        text = text.replaceAll('.', '');
      }
    }
    final parsed = double.tryParse(text);
    return parsed != null && parsed.isFinite ? parsed : null;
  }

  /// Extracts conservative purchase-invoice suggestions from OCR text.
  /// Rows are never persisted here; callers must show them for review.
  static List<Map<String, Object?>> parseInvoiceRows(String rawText) {
    final lines = rawText.split(RegExp(r'\r?\n'));
    final numberPattern = RegExp(r'\d+(?:[ .\u00A0\u202F]\d{3})*(?:[.,]\d{1,2})?');
    String normalizedHeader = '';
    for (final raw in lines) {
      final candidate = normalizeArabic(raw).toLowerCase();
      final hasQuantity = candidate.contains('qte') || candidate.contains('qté') ||
          candidate.contains('quantite') || candidate.contains('quantité') || candidate.contains('الكمية') ||
          candidate.contains('كمية');
      final hasUnitPrice = candidate.contains('p.u') ||
          candidate.contains('pu') || candidate.contains('prix unitaire') ||
          candidate.contains('سعر الوحدة') || candidate.contains('ثمن الوحدة');
      if (hasQuantity && hasUnitPrice) {
        normalizedHeader = candidate;
        break;
      }
    }

    int headerPosition(List<String> labels) {
      var found = -1;
      for (final label in labels) {
        final position = normalizedHeader.indexOf(label);
        if (position >= 0 && (found < 0 || position < found)) found = position;
      }
      return found;
    }

    final hasHeader = normalizedHeader.isNotEmpty;
    final quantityHeader = headerPosition(['qte', 'qté', 'quantite', 'quantité', 'الكمية', 'كمية']);
    final unitHeader = headerPosition(['prix unitaire', 'p.u', 'pu', 'سعر الوحدة', 'ثمن الوحدة']);
    final totalHeader = headerPosition(['montant', 'total', 'المبلغ', 'الإجمالي', 'المجموع']);
    final hasCodeColumn = hasHeader && (
        normalizedHeader.contains('reference') ||
        normalizedHeader.contains('référence') ||
        normalizedHeader.contains('code') ||
        normalizedHeader.contains('باركود') ||
        normalizedHeader.contains('رمز'));

    final parsed = <Map<String, Object?>>[];
    for (final rawLine in lines) {
      final line = rawLine.trim();
      if (line.length < 4) continue;
      final lower = normalizeArabic(line).toLowerCase();
      if (lower == normalizedHeader ||
          lower.contains('sous-total') || lower.contains('net a payer') ||
          lower.contains('tva') || lower.contains('taxe') ||
          lower.contains('المجموع') || lower.contains('الإجمالي') ||
          lower.contains('الضريبة') || lower.contains('المبلغ المستحق')) {
        continue;
      }

      final matches = numberPattern.allMatches(normalizeDigits(line)).toList();
      if (matches.length < 2) continue;
      final values = matches
          .map((match) => parseLocalizedNumber(match.group(0) ?? ''))
          .toList();
      if (values.any((value) => value == null)) continue;
      var numericValues = values.cast<double>();
      if (hasCodeColumn && numericValues.length >= 4) {
        numericValues = numericValues.skip(1).toList();
      }
      if (numericValues.length < 2) continue;

      double quantity;
      double unitCost;
      double? lineTotal;
      if (hasHeader && quantityHeader >= 0 && unitHeader >= 0 &&
          totalHeader >= 0 && numericValues.length >= 3) {
        final ordered = <MapEntry<int, String>>[
          MapEntry(quantityHeader, 'quantity'),
          MapEntry(unitHeader, 'unit'),
          MapEntry(totalHeader, 'total'),
        ]..sort((a, b) => a.key.compareTo(b.key));
        final byColumn = <String, double>{};
        for (var i = 0; i < ordered.length; i++) {
          if (i < numericValues.length) byColumn[ordered[i].value] = numericValues[i];
        }
        quantity = byColumn['quantity'] ?? numericValues.first;
        unitCost = byColumn['unit'] ?? numericValues[1];
        lineTotal = byColumn['total'];
      } else {
        quantity = numericValues.first;
        unitCost = numericValues[1];
        if (numericValues.length >= 3) lineTotal = numericValues.last;
      }

      final name = line.replaceAll(numberPattern, ' ')
          .replaceAll(RegExp(r'[|:;•*]+'), ' ')
          .replaceAll(RegExp(r'\s+'), ' ').trim();
      if (name.length < 2 || RegExp(r'^[-./\s]+ ||
          quantity <= 0 || unitCost < 0) continue;

      final expectedTotal = quantity * unitCost;
      final totalMatches = lineTotal == null
          ? null
          : (expectedTotal - lineTotal).abs() <=
              (lineTotal.abs() * 0.01).clamp(0.05, 1.0);
      parsed.add({
        'product_name': name,
        'quantity': quantity,
        'unit_cost': unitCost,
        'ocr_line_total': lineTotal,
        'ocr_total_matches': totalMatches,
      });
      if (parsed.length >= 30) break;
    }
    return parsed;
  }
}).hasMatch(name) ||
          quantity <= 0 || unitCost < 0) continue;

      final expectedTotal = quantity * unitCost;
      final totalMatches = lineTotal == null
          ? null
          : (expectedTotal - lineTotal).abs() <=
              (lineTotal.abs() * 0.01).clamp(0.05, 1.0);
      parsed.add({
        'product_name': name,
        'quantity': quantity,
        'unit_cost': unitCost,
        'ocr_line_total': lineTotal,
        'ocr_total_matches': totalMatches,
      });
      if (parsed.length >= 30) break;
    }
    return parsed;
  }
}
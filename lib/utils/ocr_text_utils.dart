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
    var hasHeader = false;
    for (final raw in lines) {
      final header = normalizeArabic(raw).toLowerCase();
      final hasQuantity = header.contains('qte') || header.contains('qté') ||
          header.contains('quantite') || header.contains('quantité') ||
          header.contains('الكمية') || header.contains('كمية');
      final hasUnitPrice = header.contains('p.u') || header.contains('pu') ||
          header.contains('prix unitaire') || header.contains('سعر الوحدة') ||
          header.contains('ثمن الوحدة');
      if (hasQuantity && hasUnitPrice) {
        hasHeader = true;
        break;
      }
    }

    // OCR frequently inserts spaces between the quantity and the unit price.
    // Tokenize decimal/integer values separately, then read the numeric columns
    // from the right: line total, unit price, quantity.
    final numberToken = RegExp(r'\d+(?:[.,]\d{1,2})?');
    final parsed = <Map<String, Object?>>[];
    for (final rawLine in lines) {
      final line = rawLine.trim();
      if (line.length < 4) continue;
      final lower = normalizeArabic(line).toLowerCase();
      if (lower.contains('sous-total') || lower.contains('net a payer') ||
          lower.contains('tva') || lower.contains('taxe') ||
          lower.contains('المجموع') || lower.contains('الإجمالي') ||
          lower.contains('الضريبة') || lower.contains('المبلغ المستحق')) {
        continue;
      }

      final normalizedLine = normalizeDigits(line);
      final matches = numberToken.allMatches(normalizedLine).toList();
      if (matches.length < 2) continue;
      final tokens = matches.map((m) => m.group(0)!).toList();
      final values = tokens.map(parseLocalizedNumber).toList();
      if (values.any((v) => v == null)) continue;

      if (tokens.length == 2) {
        final quantity = values[0]!;
        final unitCost = values[1]!;
        final name = normalizedLine.substring(0, matches[0].start)
            .replaceAll(RegExp(r'[|:;•*]+'), ' ')
            .replaceAll(RegExp(r'\\s+'), ' ').trim();
        if (name.length >= 2 && quantity > 0 && unitCost >= 0) {
          parsed.add({
            'product_name': name,
            'quantity': quantity,
            'unit_cost': unitCost,
            'ocr_line_total': null,
            'ocr_total_matches': null,
            'has_detected_header': hasHeader,
          });
        }
        continue;
      }

      // The last amount is the line total; the previous amount is unit price.
      // If OCR split a thousands-grouped unit price ("1 250,00"), merge that
      // group only when another numeric token remains for the quantity.
      var totalIndex = tokens.length - 1;
      var unitIndex = totalIndex - 1;
      if (unitIndex < 1) continue;
      var quantityIndex = unitIndex - 1;
      var unitCost = values[unitIndex]!;
      final possibleThousands = tokens[quantityIndex];
      final unitToken = tokens[unitIndex];
      if (quantityIndex >= 1 &&
          RegExp(r'^\d{1,3}$').hasMatch(possibleThousands) &&
          RegExp(r'^\d{3}[.,]\d{1,2}$').hasMatch(unitToken)) {
        unitCost = parseLocalizedNumber(possibleThousands + unitToken)!;
        quantityIndex -= 1;
      }
      if (quantityIndex < 0) continue;
      final quantity = values[quantityIndex]!;
      final lineTotal = values[totalIndex]!;
      if (quantity <= 0 || unitCost < 0) continue;

      // The product description is everything before the first numeric column.
      final nameEnd = matches[quantityIndex].start;
      final name = normalizedLine.substring(0, nameEnd)
          .replaceAll(RegExp(r'[|:;•*]+'), ' ')
          .replaceAll(RegExp(r'\s+'), ' ').trim();
      if (name.length < 2 || RegExp(r'^[-./\s]+$').hasMatch(name)) continue;

      final expectedTotal = quantity * unitCost;
      final totalMatches = (expectedTotal - lineTotal).abs() <=
          (lineTotal.abs() * 0.01).clamp(0.05, 1.0);
      parsed.add({
        'product_name': name,
        'quantity': quantity,
        'unit_cost': unitCost,
        'ocr_line_total': lineTotal,
        'ocr_total_matches': totalMatches,
        'has_detected_header': hasHeader,
      });
      if (parsed.length >= 30) break;
    }
    return parsed;
  }
}

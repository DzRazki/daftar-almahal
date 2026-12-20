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
    var headerIndex = -1;
    for (var i = 0; i < lines.length; i++) {
      final header = normalizeArabic(lines[i]).toLowerCase();
      // OCR often drops accents and punctuation (Qté -> Qte, P.U -> PU).
      final compactHeader = header
          .replaceAll('é', 'e')
          .replaceAll('è', 'e')
          .replaceAll('ê', 'e')
          .replaceAll('à', 'a')
          .replaceAll('ù', 'u')
          .replaceAll(RegExp(r"[’']"), '')
          .replaceAll(RegExp(r'[^a-z0-9\u0600-\u06FF]+'), ' ');
      final compactWithoutSpaces = compactHeader.replaceAll(RegExp(r'\\s+'), '');
      final hasQuantity = compactHeader.contains('qte') ||
          compactHeader.contains('quantite') ||
          compactHeader.contains('الكمية') || compactHeader.contains('كمية');
      final hasUnitPrice = compactHeader.contains('prix') ||
          compactWithoutSpaces.contains('pu') ||
          compactHeader.contains('unit price') ||
          compactHeader.contains('purchase price') ||
          compactHeader.contains('سعر الشراء') ||
          compactHeader.contains('سعر الوحدة') ||
          compactHeader.contains('ثمن الشراء') ||
          compactHeader.contains('ثمن الوحدة');
      if (hasQuantity && hasUnitPrice) {
        headerIndex = i;
        break;
      }
    }

    // Never interpret dates, invoice numbers, phone numbers or store details
    // above the item-table header as product quantities or prices.
    if (headerIndex < 0) return <Map<String, Object?>>[];

    final headerLine = lines[headerIndex];
    final hasColumnSeparators = RegExp(r'[|;\t]').hasMatch(headerLine);
    if (hasColumnSeparators) {
      final headers = headerLine.split(RegExp(r'\s*[|;\t]\s*'));
      String normalizedHeader(String value) =>
          normalizeArabic(value).toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();
      final normalizedHeaders = headers.map(normalizedHeader).toList();
      bool matchesAny(String value, List<String> aliases) =>
          aliases.any((alias) => value.contains(normalizedHeader(alias)));

      final quantityColumn = normalizedizedIndex(normalizedHeaders, (h) =>
          matchesAny(h, ['qte', 'qté', 'quantité', 'الكمية', 'كمية']));
      final priceColumn = normalizedizedIndex(normalizedHeaders, (h) =>
          matchesAny(h, ["p.u", 'prix achat', "prix d'achat", 'prix unitaire',
            'purchase price', 'unit price', 'سعر الشراء', 'سعر الوحدة', 'ثمن الشراء', 'ثمن الوحدة']));
      final nameColumn = normalizedizedIndex(normalizedHeaders, (h) =>
          matchesAny(h, ['désignation', 'designation', 'article', 'produit',
            'product', 'اسم الصنف', 'الصنف', 'المنتج']));
      final totalColumn = normalizedizedIndex(normalizedHeaders, (h) =>
          matchesAny(h, ['total', 'montant', 'المجموع', 'الإجمالي']));

      if (quantityColumn >= 0 && priceColumn >= 0 && nameColumn >= 0) {
        final parsed = <Map<String, Object?>>[];
        for (final rawLine in lines.skip(headerIndex + 1)) {
          final line = rawLine.trim();
          if (line.length < 2) continue;
          final lower = normalizeArabic(line).toLowerCase();
          if (lower.contains('sous-total') || lower.contains('net a payer') ||
              lower.contains('tva') || lower.contains('taxe') ||
              lower.contains('المجموع') || lower.contains('الإجمالي') ||
              lower.contains('الضريبة') || lower.contains('المبلغ المستحق')) {
            continue;
          }
          final cells = line.split(RegExp(r'\s*[|;\t]\s*'));
          if (cells.length <= [quantityColumn, priceColumn, nameColumn,
              if (totalColumn >= 0) totalColumn].reduce((a, b) => a > b ? a : b)) {
            continue;
          }
          final name = cells[nameColumn].trim()
              .replaceAll(RegExp(r'\s+'), ' ');
          final quantity = parseLocalizedNumber(cells[quantityColumn]);
          final unitCost = parseLocalizedNumber(cells[priceColumn]);
          final lineTotal = totalColumn >= 0
              ? parseLocalizedNumber(cells[totalColumn])
              : null;
          if (name.length < 2 || quantity == null || quantity <= 0 ||
              unitCost == null || unitCost < 0) {
            continue;
          }
          final totalMatches = lineTotal == null
              ? null
              : ((quantity * unitCost) - lineTotal).abs() <=
                  (lineTotal.abs() * 0.01).clamp(0.05, 1.0);
          parsed.add({
            'product_name': name,
            'quantity': quantity,
            'unit_cost': unitCost,
            'ocr_line_total': lineTotal,
            'ocr_total_matches': totalMatches,
            'has_detected_header': true,
          });
          if (parsed.length >= 30) break;
        }
        if (parsed.isNotEmpty) return parsed;
      }
    }

    // Fallback for OCR output where column separators were lost. This format
    // cannot safely identify numeric values embedded in product names, so it
    // is deliberately conservative and expects the description before values.
    final numberToken = RegExp(r'\d+(?:[.,]\d{1,2})?');
    final parsed = <Map<String, Object?>>[];
    for (final rawLine in lines.skip(headerIndex + 1)) {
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
      final starts = matches.map((m) => m.start).toList();
      final values = tokens.map(parseLocalizedNumber).toList();
      if (values.any((v) => v == null)) continue;
      bool isThousandsPair(int left, int right) =>
          left >= 0 &&
          RegExp(r'^\d{1,3}$').hasMatch(tokens[left]) &&
          RegExp(r'^\d{3}[.,]\d{1,2}$').hasMatch(tokens[right]);
      if (tokens.length >= 4 && isThousandsPair(tokens.length - 2, tokens.length - 1)) {
        final left = tokens.length - 2;
        tokens[left] = tokens[left] + tokens[left + 1];
        values[left] = parseLocalizedNumber(tokens[left]);
        tokens.removeAt(left + 1);
        values.removeAt(left + 1);
        starts.removeAt(left + 1);
      }
      if (tokens.length >= 4 && isThousandsPair(tokens.length - 3, tokens.length - 2)) {
        final left = tokens.length - 3;
        tokens[left] = tokens[left] + tokens[left + 1];
        values[left] = parseLocalizedNumber(tokens[left]);
        tokens.removeAt(left + 1);
        values.removeAt(left + 1);
        starts.removeAt(left + 1);
      }
      if (tokens.length < 2 || values.any((v) => v == null)) continue;
      final quantity = values[0]!;
      final unitCost = values[1]!;
      final lineTotal = tokens.length >= 3 ? values[2] : null;
      if (quantity <= 0 || unitCost < 0) continue;
      final name = normalizedLine.substring(0, starts[0])
          .replaceAll(RegExp(r'[|:;•*]+'), ' ')
          .replaceAll(RegExp(r'\s+'), ' ').trim();
      if (name.length < 2 || RegExp(r'^[-./\s]+$').hasMatch(name)) continue;
      final totalMatches = lineTotal == null
          ? null
          : ((quantity * unitCost) - lineTotal).abs() <=
              (lineTotal.abs() * 0.01).clamp(0.05, 1.0);
      parsed.add({
        'product_name': name,
        'quantity': quantity,
        'unit_cost': unitCost,
        'ocr_line_total': lineTotal,
        'ocr_total_matches': totalMatches,
        'has_detected_header': true,
      });
      if (parsed.length >= 30) break;
    }
    return parsed;
  }

  static int normalizedizedIndex(
    List<String> headers,
    bool Function(String header) predicate,
  ) => headers.indexWhere(predicate);

}

import 'invoice_columns.dart';

/// Result of reading an invoice photo's text.
///
/// [rejectCode] explains why [rows] is empty: `no_header` (no item table found),
/// `only_sale_price` (the table has a selling price but no purchase price) or
/// `no_purchase_price` (a quantity/total table without any purchase price).
/// An invoice without a purchase price is never imported, even if it has totals.
class OcrInvoiceParseResult {
  final List<Map<String, Object?>> rows;
  final String? rejectCode;
  const OcrInvoiceParseResult(this.rows, this.rejectCode);
}

/// Shared normalization helpers for Arabic/French/English invoice and profile OCR.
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

  /// Parses common Algerian/French/English formats such as 1250,50, 1 250,00,
  /// 1.250,00, 1,250.00 and 0,125 without treating a thousands separator as a
  /// decimal separator. Returns null when there is no number.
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
      final integerPart = text.substring(0, comma).replaceAll(RegExp(r'^[+\-]'), '');
      final single = ','.allMatches(text).length == 1;
      final isDecimal = single &&
          (decimals == 1 ||
              decimals == 2 ||
              decimals > 3 ||
              (decimals == 3 && integerPart == '0'));
      text = isDecimal ? text.replaceAll(',', '.') : text.replaceAll(',', '');
    } else if (dot >= 0) {
      final decimals = text.length - dot - 1;
      final unsigned = text.replaceAll(RegExp(r'^[+\-]'), '');
      if (decimals == 3 &&
          !unsigned.startsWith('0.') &&
          RegExp(r'^\d{1,3}(?:\.\d{3})+$').hasMatch(unsigned)) {
        text = text.replaceAll('.', '');
      }
    }
    final parsed = double.tryParse(text);
    return parsed != null && parsed.isFinite ? parsed : null;
  }

  // Grouped numbers (1,250.50 / 1.250,00) are one token; plain decimals (250,00) another.
  static final RegExp _numberToken =
      RegExp(r'\d{1,3}(?:[.,]\d{3})+(?:[.,]\d{1,2})?|\d+(?:[.,]\d+)?');
  static final RegExp _letter = RegExp(r'[A-Za-z\u00C0-\u024F\u0600-\u06FF]');
  static const _optionalColumns = {
    InvoiceColumn.total,
    InvoiceColumn.tax,
    InvoiceColumn.sellPrice,
  };

  /// Extracts purchase-invoice suggestions from OCR text (Arabic, French or
  /// English). Rows are never persisted here; callers must show them for review.
  ///
  /// How it works: the header line (quantity + price columns) tells which
  /// numeric columns exist and in what order; each product row is then read
  /// from the side where its numbers are (after the name for LTR invoices,
  /// before it for RTL ones). The selling price is never used as the cost.
  /// A product name the OCR could not read: no Arabic letters and no Latin
  /// word of three letters or more ("as 5 ji 4"). Short real names such as
  /// "Eau" or "Riz" are kept.
  static bool isGarbledName(String name) {
    if (RegExp(r'[\u0600-\u06FF]').hasMatch(name)) return false;
    return !RegExp(r'[A-Za-z\u00C0-\u024F]{3,}').hasMatch(name);
  }

  static String _rowKey(Map<String, Object?> row) => '${row['quantity']}|${row['unit_cost']}';

  /// Names read by a second, Arabic-only OCR pass for rows whose name is
  /// garbled in the first pass. Rows are matched by quantity and unit price.
  static Map<String, String> arabicNameFixes(String primaryText, String arabicText) {
    final primary = parseInvoice(normalizeDigits(primaryText)).rows;
    if (!primary.any((row) => isGarbledName('${row['product_name']}'))) {
      return const <String, String>{};
    }
    final fixes = <String, String>{};
    for (final row in parseInvoice(normalizeDigits(arabicText)).rows) {
      final name = '${row['product_name']}';
      if (RegExp(r'[\u0600-\u06FF]').hasMatch(name)) fixes.putIfAbsent(_rowKey(row), () => name);
    }
    return {
      for (final row in primary)
        if (isGarbledName('${row['product_name']}') && fixes.containsKey(_rowKey(row)))
          _rowKey(row): fixes[_rowKey(row)]!,
    };
  }

  /// Key under which [arabicNameFixes] stores the name of [row].
  static String nameFixKey(Map<String, Object?> row) => _rowKey(row);

  static List<Map<String, Object?>> parseInvoiceRows(String rawText) =>
      parseInvoice(rawText).rows;

  /// Same as [parseInvoiceRows] but also tells why nothing was imported.
  static OcrInvoiceParseResult parseInvoice(String rawText) {
    final lines = rawText.split(RegExp(r'\r?\n'));
    final scan = _findHeader(lines);
    final header = scan.header;
    // Never interpret dates, invoice numbers, phone numbers or store details
    // above the item-table header as product quantities or prices.
    if (header == null) {
      final labeled = _parseLabeledRows(lines);
      if (labeled.rows.isNotEmpty) return labeled;
      return OcrInvoiceParseResult(
        <Map<String, Object?>>[],
        _labeledRejectCode(lines) ?? scan.rejectCode,
      );
    }

    final parsed = <Map<String, Object?>>[];
    final body = lines.skip(header.index + 1).toList();
    final rowNumbers = _isNumberedTable(lines[header.index], body) ? _RowNumbering() : null;
    for (final rawLine in body) {
      final line = rawLine.trim();
      if (line.length < 4) continue;
      if (InvoiceColumns.isSummaryLabel(line)) continue;
      final row = _parseRow(normalizeDigits(line), header.columns, rowNumbers);
      if (row == null) continue;
      parsed.add(row);
      if (parsed.length >= 100) break;
    }
    _inferMissingQuantities(parsed, header.columns);
    if (parsed.isNotEmpty) return OcrInvoiceParseResult(parsed, null);

    // Some OCR engines preserve labeled fields per item instead of a table header.
    final labeled = _parseLabeledRows(lines);
    return labeled.rows.isNotEmpty
        ? labeled
        : OcrInvoiceParseResult(<Map<String, Object?>>[], _labeledRejectCode(lines) ?? scan.rejectCode);
  }

  /// Reads invoices whose OCR text puts the field label beside every value,
  /// for example: "- Milk | Qty: 10 | Purchase price: 820 | Total: 8,200".
  /// Field order is irrelevant; a purchase price is mandatory and is never
  /// inferred from a line total or a selling price.
  static OcrInvoiceParseResult _parseLabeledRows(List<String> lines) {
    final rows = <Map<String, Object?>>[];
    for (final rawLine in lines) {
      var line = normalizeDigits(rawLine).trim();
      if (line.length < 4 || InvoiceColumns.isSummaryLabel(line)) continue;
      line = line.replaceFirst(RegExp(r'^[-•*]+\s*'), '');
      final parts = line.split(RegExp(r'\s*[|;]\s*'));
      if (parts.length < 3) continue;

      String? name;
      double? quantity;
      double? purchasePrice;
      double? unitPrice;
      double? salePrice;
      double? total;
      for (var i = 0; i < parts.length; i++) {
        final part = parts[i].trim();
        if (part.isEmpty) continue;
        final separator = part.indexOf(RegExp(r'[:：]'));
        if (separator < 0) {
          if (i == 0 && name == null) name = part;
          continue;
        }
        final label = part.substring(0, separator).trim();
        final value = part.substring(separator + 1).trim();
        final kind = InvoiceColumns.classifyCell(label);
        if (kind == InvoiceColumn.name) {
          name = value;
          continue;
        }
        final number = parseLocalizedNumber(value);
        if (number == null) continue;
        switch (kind) {
          case InvoiceColumn.quantity:
            quantity ??= number;
            break;
          case InvoiceColumn.purchasePrice:
            purchasePrice ??= number;
            break;
          case InvoiceColumn.unitPrice:
            unitPrice ??= number;
            break;
          case InvoiceColumn.sellPrice:
            salePrice ??= number;
            break;
          case InvoiceColumn.total:
            total ??= number;
            break;
          case InvoiceColumn.name:
          case InvoiceColumn.tax:
          case null:
            break;
        }
      }

      final cost = purchasePrice ?? unitPrice;
      final cleanName = (name ?? '').replaceFirst(RegExp(r'^\d+\s*[.):]\s*'), '').trim();
      if (cleanName.length < 2 || !_letter.hasMatch(cleanName) ||
          quantity == null || quantity <= 0 || cost == null || cost < 0) {
        continue;
      }
      final matches = total == null
          ? null
          : (quantity * cost - total).abs() <= (total.abs() * 0.01).clamp(0.05, 1.0);
      final matchesSale = total != null && salePrice != null && matches == false &&
          (quantity * salePrice - total).abs() <= (total.abs() * 0.01).clamp(0.05, 1.0);
      rows.add({
        'product_name': cleanName,
        'quantity': quantity,
        'unit_cost': cost,
        'purchase_price': cost,
        'sale_price': salePrice,
        'price_source': purchasePrice != null ? 'purchase' : 'unit',
        'ocr_line_total': total,
        'ocr_total_matches': matches,
        'total_matches_sale_price': matchesSale,
        'warnings': <String>[
          if (matches == false) 'total_mismatch',
          if (matchesSale) 'total_matches_sale_price',
        ],
        'has_detected_header': false,
      });
      if (rows.length >= 100) break;
    }
    return OcrInvoiceParseResult(rows, null);
  }

  static String? _labeledRejectCode(List<String> lines) {
    var hasQuantity = false;
    var hasSalePrice = false;
    var hasTotal = false;
    for (final rawLine in lines) {
      final parts = rawLine.split(RegExp(r'\s*[|;]\s*'));
      for (final part in parts) {
        final separator = part.indexOf(RegExp(r'[:：]'));
        if (separator < 0) continue;
        final kind = InvoiceColumns.classifyCell(part.substring(0, separator).trim());
        hasQuantity |= kind == InvoiceColumn.quantity;
        hasSalePrice |= kind == InvoiceColumn.sellPrice;
        hasTotal |= kind == InvoiceColumn.total;
      }
    }
    if (hasQuantity && hasSalePrice) return 'only_sale_price';
    if (hasQuantity && hasTotal) return 'no_purchase_price';
    return null;
  }

  /// Finds the item-table header. A header is accepted only when it has a
  /// quantity column AND a purchase / unit price column. Tables that have just
  /// a selling price, or only quantity + total, are refused: a cost would have
  /// to be guessed from totals that may be sales totals.
  static _HeaderScan _findHeader(List<String> lines) {
    String? reject;
    final limit = lines.length < 80 ? lines.length : 80;
    for (var i = 0; i < limit; i++) {
      final hits = InvoiceColumns.scan(InvoiceColumns.tokens(lines[i]));
      final kinds = hits.map((hit) => hit.kind).toSet();
      if (!kinds.contains(InvoiceColumn.quantity)) continue;
      final hasCost = kinds.contains(InvoiceColumn.purchasePrice) ||
          kinds.contains(InvoiceColumn.unitPrice);
      if (!hasCost) {
        final looksLikeItemTable = kinds.contains(InvoiceColumn.sellPrice) ||
            (kinds.contains(InvoiceColumn.total) && kinds.contains(InvoiceColumn.name));
        if (looksLikeItemTable) {
          reject ??= kinds.contains(InvoiceColumn.sellPrice) ? 'only_sale_price' : 'no_purchase_price';
        }
        continue;
      }
      final ordered = <InvoiceColumn>[];
      for (final hit in hits) {
        if (hit.kind == InvoiceColumn.name) continue;
        if (!ordered.contains(hit.kind)) ordered.add(hit.kind);
      }
      return _HeaderScan(_OcrHeader(i, ordered), null);
    }
    return _HeaderScan(null, reject ?? 'no_header');
  }

  /// Reads one row by the header's column order; when that does not give a
  /// quantity × price that matches the row's own total, the arithmetic reader
  /// ([_arithmeticRow]) gets a chance, as OCR garbles headers and cell order.
  static Map<String, Object?>? _parseRow(
    String text,
    List<InvoiceColumn> columns, [
    _RowNumbering? rowNumbers,
  ]) {
    final before = rowNumbers?.snapshot();
    final standard = _parseRowByHeader(text, columns, rowNumbers);
    if (standard != null && standard['ocr_total_matches'] == true) return standard;
    final after = rowNumbers?.snapshot();
    if (before != null) rowNumbers!.restore(before);
    final arithmetic = _arithmeticRow(_splitGluedNumbers(text), columns, rowNumbers);
    if (arithmetic != null) return arithmetic;
    if (after != null) rowNumbers!.restore(after);
    return standard;
  }

  static Map<String, Object?>? _parseRowByHeader(
    String text,
    List<InvoiceColumn> columns, [
    _RowNumbering? rowNumbers,
  ]) {
    text = _splitGluedNumbers(text);
    final letters = _letter.allMatches(text).toList();
    if (letters.isEmpty) return null;
    final firstLetter = letters.first.start;
    final lastLetter = letters.last.end;

    final all = _numberToken
        .allMatches(text)
        .map((m) => _Token(m.group(0)!, m.start, m.end))
        .toList();
    final before = all.where((t) => t.end <= firstLetter).toList();
    final after = all.where((t) => t.start >= lastLetter).toList();

    final bool numbersAtEnd;
    if (after.length >= 2 && (before.length < 2 || after.length >= before.length)) {
      numbersAtEnd = true;
    } else if (before.length >= 2) {
      numbersAtEnd = false;
    } else {
      return null;
    }
    final region = numbersAtEnd ? after : before;

    // Try the full column list first, then drop trailing optional columns
    // (line total, tax, selling price) when the row has fewer numbers.
    var candidate = List<InvoiceColumn>.of(columns);
    List<_Token>? selected;
    while (true) {
      final merged = _mergeThousands(text, region, candidate.length);
      if (merged.length >= candidate.length) {
        selected = numbersAtEnd
            ? merged.sublist(merged.length - candidate.length)
            : merged.sublist(0, candidate.length);
        break;
      }
      // A blank tax cell is far more common than a blank line total, so the
      // tax column goes first; otherwise the last optional column.
      var drop = candidate.indexOf(InvoiceColumn.tax);
      if (drop < 0) drop = candidate.lastIndexWhere(_optionalColumns.contains);
      if (drop < 0) break;
      candidate = List<InvoiceColumn>.of(candidate)..removeAt(drop);
      if (candidate.length < 2) break;
    }
    if (selected == null || candidate.length < 2) return null;

    final values = <InvoiceColumn, double>{};
    for (var i = 0; i < candidate.length; i++) {
      final number = parseLocalizedNumber(selected[i].text);
      if (number == null) return null;
      values.putIfAbsent(candidate[i], () => number);
    }

    final quantity = values[InvoiceColumn.quantity];
    if (quantity == null || quantity <= 0) return null;
    final lineTotal = values[InvoiceColumn.total];
    final salePrice = values[InvoiceColumn.sellPrice];
    var source = 'purchase';
    double? unitCost = values[InvoiceColumn.purchasePrice];
    if (unitCost == null && values.containsKey(InvoiceColumn.unitPrice)) {
      unitCost = values[InvoiceColumn.unitPrice];
      source = 'unit';
    }
    // The cost always comes from a purchase / unit price column, never from a
    // total or from the selling price.
    if (unitCost == null || !unitCost.isFinite || unitCost < 0) return null;

    var rawName = numbersAtEnd
        ? text.substring(0, selected.first.start)
        : text.substring(selected.last.end);
    rawName = rawName.replaceFirst(RegExp(r'^\s*\d{1,3}\s*[|.):\-]\s*'), '');
    // A "N°" column read without any separator ("1 Lait 10 90 900"): drop the
    // row number only when it continues the table's own 1, 2, 3... sequence,
    // so names such as "7 Up" keep their digit.
    if (rowNumbers != null && numbersAtEnd) {
      rawName = rowNumbers.stripLeadingIndex(rawName);
    }
    final name = rawName
        // Table gridlines come out as stray "_" and "|" between the words.
        .replaceAll(RegExp(r'(^|\s)_+(?=\s|$)'), ' ')
        .replaceAll(RegExp(r'[|:;•*]+'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (name.length < 2 || !_letter.hasMatch(name)) return null;
    if (InvoiceColumns.isSummaryLabel(name)) return null;

    bool? totalMatches;
    var totalMatchesSalePrice = false;
    if (lineTotal != null) {
      final tolerance = (lineTotal.abs() * 0.01).clamp(0.05, 1.0);
      totalMatches = (quantity * unitCost - lineTotal).abs() <= tolerance;
      totalMatchesSalePrice = salePrice != null &&
          !totalMatches &&
          (quantity * salePrice - lineTotal).abs() <= tolerance;
    }
    final warnings = <String>[
      if (totalMatches == false) 'total_mismatch',
      if (totalMatchesSalePrice) 'total_matches_sale_price',
    ];
    return {
      'product_name': name,
      'quantity': quantity,
      'unit_cost': unitCost,
      'purchase_price': unitCost,
      'sale_price': salePrice,
      'price_source': source,
      'ocr_line_total': lineTotal,
      'ocr_total_matches': totalMatches,
      'total_matches_sale_price': totalMatchesSalePrice,
      'warnings': warnings,
      'has_detected_header': true,
    };
  }

  /// Header-independent reading of "name  quantity  price  total": when three
  /// consecutive numbers at the end (or, for right-to-left OCR order, at the
  /// start) of the line satisfy quantity × price = total, they are the
  /// quantity, price and total whatever the (often garbled) header looked like.
  /// This stops a quantity such as "10" from being swallowed by the name and
  /// the price and total from being shifted one column.
  static Map<String, Object?>? _arithmeticRow(
    String text,
    List<InvoiceColumn> columns,
    _RowNumbering? rowNumbers,
  ) {
    final tokens = _numberToken
        .allMatches(text)
        .map((m) => _Token(m.group(0)!, m.start, m.end))
        .toList();
    if (tokens.length < 3) return null;
    final values = [for (final t in tokens) parseLocalizedNumber(t.text)];

    bool fits(double? a, double? b, double? c) {
      if (a == null || b == null || c == null) return false;
      if (a <= 0 || b <= 0 || c <= 0 || a > 1000000) return false;
      final tolerance = (c * 0.01).clamp(0.05, 1.0);
      return (a * b - c).abs() <= tolerance;
    }

    final quantityAt = columns.indexOf(InvoiceColumn.quantity);
    var costAt = columns.indexOf(InvoiceColumn.purchasePrice);
    if (costAt < 0) costAt = columns.indexOf(InvoiceColumn.unitPrice);
    final quantityFirst = quantityAt < 0 || costAt < 0 || quantityAt < costAt;

    final n = tokens.length;
    double quantity;
    double cost;
    double total;
    String rawName;
    if (fits(values[n - 3], values[n - 2], values[n - 1]) &&
        !_letter.hasMatch(text.substring(tokens[n - 1].end))) {
      quantity = quantityFirst ? values[n - 3]! : values[n - 2]!;
      cost = quantityFirst ? values[n - 2]! : values[n - 3]!;
      total = values[n - 1]!;
      rawName = text.substring(0, tokens[n - 3].start);
      if (rowNumbers != null) rawName = rowNumbers.stripLeadingIndex(rawName);
    } else if (fits(values[2], values[1], values[0]) &&
        !_letter.hasMatch(text.substring(0, tokens[0].start))) {
      quantity = quantityFirst ? values[2]! : values[1]!;
      cost = quantityFirst ? values[1]! : values[2]!;
      total = values[0]!;
      rawName = text.substring(tokens[2].end);
    } else {
      return null;
    }

    rawName = rawName.replaceFirst(RegExp(r'^\s*\d{1,3}\s*[|.):\-]\s*'), '');
    final name = rawName
        .replaceAll(RegExp(r'(^|\s)_+(?=\s|$)'), ' ')
        .replaceAll(RegExp(r'[|:;•*]+'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (name.length < 2 || !_letter.hasMatch(name)) return null;
    if (InvoiceColumns.isSummaryLabel(name)) return null;
    // "- Milk | Qty: 10 | Price: 820 | Total: 8,200" is a labeled row, not a
    // table row: leave it to the labeled reader.
    if (InvoiceColumns.scan(InvoiceColumns.tokens(name)).isNotEmpty) return null;
    return {
      'product_name': name,
      'quantity': quantity,
      'unit_cost': cost,
      'purchase_price': cost,
      'sale_price': null,
      'price_source': 'purchase',
      'ocr_line_total': total,
      'ocr_total_matches': true,
      'total_matches_sale_price': false,
      'warnings': <String>[],
      'has_detected_header': true,
    };
  }

  // Two table cells read as one word: "280.005,600.00" is "280.00" + "5,600.00".
  static final RegExp _numberRun = RegExp(r'[\d.,]{6,}');
  static final RegExp _validSingleNumber = RegExp(
      r'^(?:\d+|\d+[.,]\d+|\d{1,3}(?:\.\d{3})+(?:,\d+)?|\d{1,3}(?:,\d{3})+(?:\.\d+)?)$');
  static final RegExp _gluedPair =
      RegExp(r'(\d[.,]\d{2})(?=\d{1,3}(?:[.,]\d{3})*[.,]\d{2}$)');

  /// Splits digit runs that are not one valid number but two numbers whose
  /// separating space OCR lost. A run that parses as a single number
  /// ("1.234.567,89") is left alone.
  static String _splitGluedNumbers(String text) => text.replaceAllMapped(_numberRun, (match) {
        var result = match.group(0)!;
        if (_validSingleNumber.hasMatch(result)) return result;
        for (var i = 0; i < 3; i++) {
          final parts = result.split(' ');
          final last = parts.last;
          if (_validSingleNumber.hasMatch(last)) break;
          final replaced = last.replaceFirstMapped(_gluedPair, (m) => '${m.group(1)} ');
          if (replaced == last) break;
          parts[parts.length - 1] = replaced;
          result = parts.join(' ');
        }
        return result;
      });

  /// A quantity the OCR failed to read leaves a row with only two numbers
  /// (cost and line total), which would be misread as quantity and cost. When
  /// most rows of a "quantity, price, total" table do carry a total, such a
  /// row is re-read as cost + total and the quantity is total ÷ cost (only if
  /// that is a whole number of at least 2). The row is flagged for review.
  static void _inferMissingQuantities(List<Map<String, Object?>> rows, List<InvoiceColumn> columns) {
    if (columns.length != 3 ||
        columns[0] != InvoiceColumn.quantity ||
        !(columns[1] == InvoiceColumn.purchasePrice || columns[1] == InvoiceColumn.unitPrice) ||
        columns[2] != InvoiceColumn.total) {
      return;
    }
    final withTotal = rows.where((row) => row['ocr_line_total'] != null).length;
    if (rows.length < 2 || withTotal * 2 <= rows.length) return;
    for (final row in rows) {
      if (row['ocr_line_total'] != null) continue;
      final first = (row['quantity'] as num).toDouble();
      final second = (row['unit_cost'] as num).toDouble();
      if (first <= 0 || second <= first) continue;
      final ratio = second / first;
      final whole = ratio.roundToDouble();
      if (whole < 2 || (ratio - whole).abs() > 0.01) continue;
      row['quantity'] = whole;
      row['unit_cost'] = first;
      row['purchase_price'] = first;
      row['ocr_line_total'] = second;
      row['ocr_total_matches'] = true;
      row['warnings'] = <String>[...?(row['warnings'] as List?)?.cast<String>(), 'quantity_inferred'];
    }
  }

  /// OCR often splits "1 250,00" into "1" and "250,00". While there are more
  /// numbers than columns, rejoin such pairs from the right.
  static List<_Token> _mergeThousands(String text, List<_Token> tokens, int need) {
    final result = List<_Token>.of(tokens);
    var i = result.length - 2;
    while (result.length > need && i >= 0) {
      final left = result[i];
      final right = result[i + 1];
      final gap = text.substring(left.end, right.start);
      if ((gap == ' ' || gap == '\u00A0') &&
          RegExp(r'^\d{1,3}$').hasMatch(left.text) &&
          RegExp(r'^\d{3}(?:[.,]\d{1,2})?$').hasMatch(right.text)) {
        result[i] = _Token('${left.text}${right.text}', left.start, right.end);
        result.removeAt(i + 1);
      }
      i--;
    }
    return result;
  }
}

/// True when the item table has a row-number column: either its header says
/// so ("N°", "No", "#", "رقم") or the rows visibly start 1, then 2.
bool _isNumberedTable(String headerLine, List<String> body) {
  final normalizedHeader = OcrTextUtils.normalizeDigits(headerLine);
  if (RegExp(r'(^|[\s|])(n\s?[°º]|no\.?|num|#|رقم)(?=[\s|.]|$)', caseSensitive: false)
      .hasMatch(normalizedHeader)) {
    return true;
  }
  final first = RegExp(r'^\s*1\s+[^\d\s|.):\-]');
  final second = RegExp(r'^\s*2\s+[^\d\s|.):\-]');
  var sawOne = false;
  for (final raw in body) {
    final line = OcrTextUtils.normalizeDigits(raw);
    if (!sawOne) {
      sawOne = first.hasMatch(line);
    } else if (second.hasMatch(line)) {
      return true;
    }
  }
  return false;
}

/// Follows the "N°" sequence of a numbered invoice table.
class _RowNumbering {
  int _next = 1;
  bool _confirmed = false;

  (int, bool) snapshot() => (_next, _confirmed);

  void restore((int, bool) state) {
    _next = state.$1;
    _confirmed = state.$2;
  }

  /// Removes a leading row number that continues the sequence. The first row
  /// must be exactly 1; once confirmed, up to two missed rows are tolerated.
  String stripLeadingIndex(String rawName) {
    final match = RegExp(r'^\s*(\d{1,3})\s+(?=\S)').firstMatch(rawName);
    if (match == null) return rawName;
    final number = int.parse(match.group(1)!);
    final continues = number == _next || (_confirmed && number > _next && number <= _next + 2);
    if (!continues) return rawName;
    _confirmed = true;
    _next = number + 1;
    return rawName.substring(match.end);
  }
}

class _Token {
  final String text;
  final int start;
  final int end;
  const _Token(this.text, this.start, this.end);
}

class _OcrHeader {
  final int index;
  final List<InvoiceColumn> columns;
  const _OcrHeader(this.index, this.columns);
}

class _HeaderScan {
  final _OcrHeader? header;
  final String? rejectCode;
  const _HeaderScan(this.header, this.rejectCode);
}

/// Conservative OCR parsing for supplier purchase invoices.
/// OCR suggestions are never persisted without the user's review.
class OcrInvoiceParseResult {
  final List<Map<String, Object?>> rows;
  final String? rejectCode;
  const OcrInvoiceParseResult(this.rows, this.rejectCode);
}

enum _InvoiceCol { quantity, purchase, unit, sale, total, tax }

class _HeaderHit {
  final int start;
  final int end;
  final _InvoiceCol kind;
  const _HeaderHit(this.start, this.end, this.kind);
}

class _OcrNumber {
  final String text;
  final int start;
  final int end;
  const _OcrNumber(this.text, this.start, this.end);
}

class OcrTextUtils {
  static String normalizeDigits(String value) {
    const a = '٠١٢٣٤٥٦٧٨٩', p = '۰۱۲۳۴۵۶۷۸۹';
    var out = value;
    for (var i = 0; i < 10; i++) {
      out = out.replaceAll(a[i], '$i').replaceAll(p[i], '$i');
    }
    return out;
  }

  static String normalizeArabic(String value) => normalizeDigits(value)
      .replaceAll('أ', 'ا').replaceAll('إ', 'ا').replaceAll('آ', 'ا')
      .replaceAll('ى', 'ي');

  static String _normalizeHeader(String value) => normalizeArabic(value.toLowerCase())
      .replaceAll('à', 'a').replaceAll('â', 'a').replaceAll('ä', 'a')
      .replaceAll('ç', 'c').replaceAll('é', 'e').replaceAll('è', 'e')
      .replaceAll('ê', 'e').replaceAll('ë', 'e').replaceAll('î', 'i')
      .replaceAll('ï', 'i').replaceAll('ô', 'o').replaceAll('ù', 'u')
      .replaceAll('û', 'u').replaceAll('ü', 'u')
      .replaceAll(RegExp(r'[^a-z0-9\u0600-\u06FF]+'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ').trim();

  static double? parseLocalizedNumber(String value) {
    var s = normalizeDigits(value).toLowerCase()
        .replaceAll('٫', ',').replaceAll('٬', '')
        .replaceAll(RegExp(r'(dzd|da|دج)'), '')
        .replaceAll(RegExp(r'[\s\u00A0\u202F]'), '')
        .replaceAll(RegExp(r'[^0-9,.+\-]'), '');
    if (s.isEmpty) return null;
    final comma = s.lastIndexOf(','), dot = s.lastIndexOf('.');
    if (comma >= 0 && dot >= 0) {
      s = comma > dot ? s.replaceAll('.', '').replaceAll(',', '.') : s.replaceAll(',', '');
    } else if (comma >= 0) {
      final decimals = s.length - comma - 1;
      final integer = s.substring(0, comma).replaceAll(RegExp(r'^[+\-]'), '');
      final single = ','.allMatches(s).length == 1;
      final decimal = single && (decimals == 1 || decimals == 2 || decimals > 3 ||
          (decimals == 3 && integer == '0'));
      s = decimal ? s.replaceAll(',', '.') : s.replaceAll(',', '');
    } else if (dot >= 0) {
      final decimals = s.length - dot - 1;
      final unsigned = s.replaceAll(RegExp(r'^[+\-]'), '');
      if (decimals == 3 && !unsigned.startsWith('0.') &&
          RegExp(r'^\d{1,3}(?:\.\d{3})+$').hasMatch(unsigned)) {
        s = s.replaceAll('.', '');
      }
    }
    final n = double.tryParse(s);
    return n != null && n.isFinite ? n : null;
  }

  static const Map<_InvoiceCol, List<String>> _aliases = {
    _InvoiceCol.quantity: ['quantite', 'quantity', 'qte', 'qty', 'الكمية', 'كمية', 'العدد'],
    _InvoiceCol.purchase: ['prix d achat', 'prix achat', 'p a', 'purchase price', 'purchase cost',
      'buying price', 'cost price', 'unit cost', 'cout unitaire', 'prix de revient',
      'سعر الشراء', 'ثمن الشراء', 'سعر التكلفة', 'تكلفة الوحدة'],
    _InvoiceCol.sale: ['prix de vente', 'prix vente', 'prix public', 'selling price',
      'sales price', 'sale price', 'retail price', 'سعر البيع', 'ثمن البيع', 'سعر المستهلك'],
    _InvoiceCol.unit: ['prix unitaire', 'unit price', 'prix unit', 'p u', 'pu', 'price',
      'prix', 'سعر الوحدة', 'ثمن الوحدة', 'سعر الواحدة', 'سعر القطعة', 'الثمن', 'السعر'],
    _InvoiceCol.total: ['total ht', 'total ttc', 'line total', 'subtotal', 'total',
      'montant', 'amount', 'المجموع', 'الاجمالي', 'الإجمالي', 'المبلغ'],
    _InvoiceCol.tax: ['tva', 'taxe', 'vat', 'tax', 'الضريبة'],
  };

  static List<_InvoiceCol> _headerColumns(String line) {
    final h = ' ${_normalizeHeader(line)} ';
    final hits = <_HeaderHit>[];
    for (final entry in _aliases.entries) {
      for (final alias in entry.value) {
        final needle = ' ${_normalizeHeader(alias)} ';
        var from = 0;
        while (from < h.length) {
          final at = h.indexOf(needle, from);
          if (at < 0) break;
          hits.add(_HeaderHit(at + 1, at + needle.length - 1, entry.key));
          from = at + 1;
        }
      }
    }
    hits.sort((a, b) {
      final byStart = a.start.compareTo(b.start);
      return byStart != 0 ? byStart : b.end.compareTo(a.end);
    });
    final selected = <_HeaderHit>[];
    for (final hit in hits) {
      if (selected.any((x) => hit.start < x.end && hit.end > x.start)) continue;
      selected.add(hit);
    }
    selected.sort((a, b) => a.start.compareTo(b.start));
    final result = <_InvoiceCol>[];
    for (final hit in selected) {
      if (!result.contains(hit.kind)) result.add(hit.kind);
    }
    return result;
  }

  static bool _isSummary(String line) {
    final s = _normalizeHeader(line);
    return s.startsWith('sous total') || s.startsWith('total') ||
        s.startsWith('net a payer') || s.startsWith('tva') ||
        s.startsWith('taxe') || s.startsWith('المجموع') ||
        s.startsWith('الاجمالي') || s.startsWith('الإجمالي') ||
        s.startsWith('الضريبة') || s.startsWith('المبلغ المستحق');
  }

  static List<Map<String, Object?>> parseInvoiceRows(String rawText) =>
      parseInvoice(rawText).rows;

  static OcrInvoiceParseResult parseInvoice(String rawText) {
    final lines = rawText.split(RegExp(r'\r?\n'));
    var headerIndex = -1;
    List<_InvoiceCol> columns = [];
    var saleOnly = false;
    var quantityTotalOnly = false;
    for (var i = 0; i < lines.length && i < 80; i++) {
      final found = _headerColumns(lines[i]);
      final hasQty = found.contains(_InvoiceCol.quantity);
      final hasPurchase = found.contains(_InvoiceCol.purchase) || found.contains(_InvoiceCol.unit);
      if (!hasQty) continue;
      if (!hasPurchase) {
        if (found.contains(_InvoiceCol.sale)) saleOnly = true;
        if (found.contains(_InvoiceCol.total)) quantityTotalOnly = true;
        continue;
      }
      headerIndex = i;
      columns = found;
      break;
    }
    if (headerIndex < 0) {
      return OcrInvoiceParseResult([], saleOnly ? 'only_sale_price' :
          quantityTotalOnly ? 'no_purchase_price' : 'no_header');
    }

    final rows = <Map<String, Object?>>[];
    for (final raw in lines.skip(headerIndex + 1)) {
      final line = raw.trim();
      if (line.length < 3 || _isSummary(line)) continue;
      final parsed = _parseRow(line, columns);
      if (parsed != null) rows.add(parsed);
      if (rows.length >= 100) break;
    }
    return OcrInvoiceParseResult(rows, null);
  }

  static Map<String, Object?>? _parseRow(String line, List<_InvoiceCol> columns) {
    final letters = RegExp(r'[A-Za-z\u00C0-\u024F\u0621-\u064A\u066E-\u06D3\u06FA-\u06FC]').allMatches(line).toList();
    if (letters.isEmpty) return null;
    final firstLetter = letters.first.start, lastLetter = letters.last.end;

    // Keep space-separated number groups separate initially. For example,
    // "2 150,00" can mean quantity 2 + unit price 150,00, not 2150,00.
    final normalizedLine = normalizeDigits(line);
    final numberPattern = RegExp(r'\d+(?:[,.٫]\d+)?');
    final all = numberPattern.allMatches(normalizedLine)
        .map((m) => _OcrNumber(m.group(0)!, m.start, m.end)).toList();
    final before = all.where((n) => n.end <= firstLetter).toList();
    final after = all.where((n) => n.start >= lastLetter).toList();
    final rtl = before.length >= 2 && (after.length < 2 || before.length >= after.length);
    final initialRegion = rtl ? before : after;
    if (initialRegion.length < 2) return null;

    final variants = _numberVariants(normalizedLine, initialRegion, columns.length);
    if (variants.isEmpty) return null;
    Map<String, Object?>? best;
    num bestScore = -999999;

    for (final region in variants) {
      final candidates = <List<_InvoiceCol>>[];
      for (var mask = 1; mask < (1 << columns.length); mask++) {
        final candidate = <_InvoiceCol>[];
        for (var i = 0; i < columns.length; i++) {
          if ((mask & (1 << i)) != 0) candidate.add(columns[i]);
        }
        if (candidate.length != region.length) continue;
        if (!candidate.contains(_InvoiceCol.quantity)) continue;
        if (!candidate.contains(_InvoiceCol.purchase) && !candidate.contains(_InvoiceCol.unit)) continue;
        candidates.add(candidate);
      }

      for (final candidate in candidates) {
        final values = <_InvoiceCol, double>{};
        var valid = true;
        for (var i = 0; i < candidate.length; i++) {
          final value = parseLocalizedNumber(region[i].text);
          if (value == null) { valid = false; break; }
          values[candidate[i]] = value;
        }
        if (!valid) continue;
        final qty = values[_InvoiceCol.quantity]!;
        final cost = values[_InvoiceCol.purchase] ?? values[_InvoiceCol.unit]!;
        if (qty <= 0 || cost < 0) continue;
        final sale = values[_InvoiceCol.sale];
        final total = values[_InvoiceCol.total];
        final tolerance = total == null ? 0.05 : (total.abs() * 0.01).clamp(0.05, 1.0);
        final matchesCost = total != null && (qty * cost - total).abs() <= tolerance;
        final matchesSale = total != null && sale != null && (qty * sale - total).abs() <= tolerance;

        var score = candidate.length * 2 + (candidate.contains(_InvoiceCol.purchase) ? 8 : 0);
        if (matchesCost) score += 100;
        if (matchesSale && !matchesCost) score += 30;
        if (candidate.contains(_InvoiceCol.sale) && !matchesSale) score -= 12;
        if (candidate.contains(_InvoiceCol.total) && !matchesCost && !matchesSale) score -= 12;
        // Prefer the unmerged interpretation unless joining number groups
        // produces a stronger arithmetic match with the invoice line total.
        score -= initialRegion.length - region.length;
        if (initialRegion.length <= columns.length &&
            region.length < initialRegion.length && !matchesCost && !matchesSale) {
          score -= 1000;
        }
        if (score <= bestScore) continue;

        final selected = rtl ? region.take(candidate.length).toList()
            : region.skip(region.length - candidate.length).toList();
        final name = (rtl ? line.substring(selected.last.end) : line.substring(0, selected.first.start))
            .replaceAll(RegExp(r'^[\s|:;•*\d.)\-]+'), '')
            .replaceAll(RegExp(r'[|:;•*]+'), ' ')
            .replaceAll(RegExp(r'\s+'), ' ').trim();
        if (name.length < 2) continue;

        final optionalAmbiguous = region.length < columns.length &&
            ((candidate.contains(_InvoiceCol.sale) && !matchesSale) ||
             (candidate.contains(_InvoiceCol.total) && !matchesCost && !matchesSale));
        final totalMatches = total == null || optionalAmbiguous ? null : matchesCost;
        bestScore = score;
        best = {
          'product_name': name,
          'quantity': qty,
          'unit_cost': cost,
          'purchase_price': cost,
          'sale_price': optionalAmbiguous ? null : sale,
          'price_source': values.containsKey(_InvoiceCol.purchase) ? 'purchase' : 'unit',
          'ocr_line_total': optionalAmbiguous ? null : total,
          'ocr_total_matches': totalMatches,
          'total_matches_sale_price': !optionalAmbiguous && matchesSale && !matchesCost,
          'warnings': <String>[
            if (!optionalAmbiguous && totalMatches == false) 'total_mismatch',
            if (!optionalAmbiguous && matchesSale && !matchesCost) 'total_matches_sale_price',
          ],
          'has_detected_header': true,
        };
      }
    }
    return best;
  }

  static List<List<_OcrNumber>> _numberVariants(
    String line,
    List<_OcrNumber> source,
    int maxColumns,
  ) {
    final variants = <List<_OcrNumber>>[];
    final seen = <String>{};
    void visit(List<_OcrNumber> tokens) {
      final key = tokens.map((n) => '${n.start}:${n.end}').join(',');
      if (!seen.add(key)) return;
      if (tokens.length <= maxColumns) variants.add(tokens);
      if (tokens.length <= 2 || seen.length > 128) return;
      for (var i = tokens.length - 2; i >= 0; i--) {
        final left = tokens[i], right = tokens[i + 1];
        final gap = line.substring(left.end, right.start);
        if (!gap.trim().isEmpty || !RegExp(r'^\d{1,3}$').hasMatch(left.text) ||
            !RegExp(r'^\d{3}(?:[,.٫]\d{1,3})?$').hasMatch(right.text)) {
          continue;
        }
        final merged = List<_OcrNumber>.of(tokens)
          ..[i] = _OcrNumber('${left.text}${right.text}', left.start, right.end)
          ..removeAt(i + 1);
        visit(merged);
      }
    }
    visit(source);
    variants.sort((a, b) => b.length.compareTo(a.length));
    return variants;
  }
}

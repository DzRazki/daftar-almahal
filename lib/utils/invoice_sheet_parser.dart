import 'invoice_columns.dart';
import 'ocr_text_utils.dart';
import 'xlsx_reader.dart';

class ImportedInvoiceItem {
  final String name;
  final double quantity;
  final double unitCost;
  final double? salePrice;
  final double? lineTotal;

  /// True when a line total exists and differs from quantity × unit cost.
  final bool totalMismatch;

  /// True when the cost was computed as line total ÷ quantity because the
  /// price cell was empty.
  final bool costDerived;

  /// True when the line total equals quantity × selling price instead of
  /// quantity × the cost read: the purchase and selling columns may be swapped.
  final bool totalMatchesSalePrice;

  const ImportedInvoiceItem({
    required this.name,
    required this.quantity,
    required this.unitCost,
    this.salePrice,
    this.lineTotal,
    this.totalMismatch = false,
    this.costDerived = false,
    this.totalMatchesSalePrice = false,
  });

  Map<String, Object?> toMap() => {
        'product_name': name,
        'quantity': quantity,
        'unit_cost': unitCost,
        if (salePrice != null) 'sale_price': salePrice,
        if (lineTotal != null) 'line_total': lineTotal,
      };
}

class ImportedInvoice {
  final String supplierName;
  final String invoiceNumber;
  final String sheetName;
  final List<ImportedInvoiceItem> items;

  /// Warning code → count. Codes: skipped_rows, unresolved_formulas,
  /// total_mismatch, total_matches_sale_price, derived_cost.
  final Map<String, int> warnings;

  const ImportedInvoice({
    required this.supplierName,
    required this.invoiceNumber,
    required this.sheetName,
    required this.items,
    this.warnings = const {},
  });

  double get total => items.fold<double>(0, (sum, item) => sum + item.quantity * item.unitCost);

  /// Same shape the previous screen returned, so callers keep working.
  Map<String, Object?> toMap() => {
        'supplierName': supplierName,
        'invoiceNumber': invoiceNumber,
        'items': items.map((item) => item.toMap()).toList(),
        'sheetName': sheetName,
        'total': total,
        'warnings': warnings,
      };
}

/// Result of parsing one worksheet: either an invoice or the reason it was rejected.
class SheetParseResult {
  final ImportedInvoice? invoice;

  /// empty_sheet, no_header, no_price, only_sale_price, no_valid_rows, unresolved_formulas
  final String? rejectCode;

  const SheetParseResult.accepted(ImportedInvoice this.invoice) : rejectCode = null;
  const SheetParseResult.rejected(String this.rejectCode) : invoice = null;
}

class _Layout {
  final int headerRow;
  final Map<InvoiceColumn, int> columns;
  const _Layout(this.headerRow, this.columns);
}

class InvoiceSheetParser {
  InvoiceSheetParser._();

  static const maxItems = 300;
  static const _headerSearchRows = 30;

  static final RegExp _supplierLabel = RegExp(
    r'^\s*(?:fournisseur|supplier|vendor|المورد|اسم المورد|المزود)\s*[:：\-]?\s*(.*)$',
    caseSensitive: false,
  );
  static final RegExp _invoiceLabel = RegExp(
    r'^\s*(?:(?:facture|invoice|bill|فاتورة)\s*(?:n[°º]\.?|no\.?|number|numero|numéro|num|#|رقم)?|n[°º]\s*(?:de\s*)?facture|رقم\s*الفاتورة)\s*[:：#\-]?\s*(.*)$',
    caseSensitive: false,
  );
  static final RegExp _genericSheetName =
      RegExp(r'^(?:sheet|ورقة|feuil(?:le)?)\s*\d*$', caseSensitive: false);

  static double? _number(List<XlsxCell> row, int? column) {
    if (column == null || column < 0 || column >= row.length) return null;
    final cell = row[column];
    final value = cell.number ?? OcrTextUtils.parseLocalizedNumber(cell.text);
    return value != null && value.isFinite ? value : null;
  }

  static bool _isUnresolvedFormula(List<XlsxCell> row, int? column) {
    if (column == null || column < 0 || column >= row.length) return false;
    final cell = row[column];
    return cell.hasFormula && cell.number == null && cell.text.isEmpty;
  }

  static String _text(List<XlsxCell> row, int? column) {
    if (column == null || column < 0 || column >= row.length) return '';
    return row[column].text.trim();
  }

  static SheetParseResult parse(XlsxSheet sheet, {required String fallbackSupplier}) {
    final rows = sheet.rows;
    if (rows.isEmpty) return const SheetParseResult.rejected('empty_sheet');

    final layout = _findHeader(rows);
    if (layout == null) {
      return const SheetParseResult.rejected('no_header');
    }
    final columns = layout.columns;
    final nameColumn = columns[InvoiceColumn.name]!;
    final quantityColumn = columns[InvoiceColumn.quantity]!;
    final costColumn = columns[InvoiceColumn.purchasePrice] ?? columns[InvoiceColumn.unitPrice];
    final sellColumn = columns[InvoiceColumn.sellPrice];
    final totalColumn = columns[InvoiceColumn.total];

    // No purchase / unit price column: refuse, even if a total column exists. A
    // cost derived from totals could silently be the selling price.
    if (costColumn == null) {
      return SheetParseResult.rejected(sellColumn != null ? 'only_sale_price' : 'no_price');
    }

    final items = <ImportedInvoiceItem>[];
    var skipped = 0;
    var mismatches = 0;
    var derived = 0;
    var blockedByFormula = 0;
    var saleMatches = 0;

    for (var r = layout.headerRow + 1; r < rows.length && items.length < maxItems; r++) {
      final row = rows[r];
      if (row.every((cell) => cell.isEmpty)) continue;
      final name = _text(row, nameColumn);
      if (name.isEmpty) {
        // A label such as "Total" in another column is not a broken product row.
        if (!row.any((cell) => InvoiceColumns.isSummaryLabel(cell.text))) skipped++;
        continue;
      }
      if (InvoiceColumns.isSummaryLabel(name)) continue;

      final quantity = _number(row, quantityColumn);
      if (quantity == null || quantity <= 0) {
        if (quantity == null && _isUnresolvedFormula(row, quantityColumn)) blockedByFormula++;
        skipped++;
        continue;
      }
      final lineTotal = _number(row, totalColumn);
      final sale = _number(row, sellColumn);
      var cost = _number(row, costColumn);
      var costDerived = false;
      // An empty price cell may be derived from the line total only when the
      // sheet has no selling-price column (otherwise the total might be a sales total).
      if (cost == null && lineTotal != null && sellColumn == null) {
        cost = lineTotal / quantity;
        costDerived = true;
      }
      if (cost == null || !cost.isFinite || cost < 0) {
        if (cost == null && _isUnresolvedFormula(row, costColumn)) blockedByFormula++;
        skipped++;
        continue;
      }

      var mismatch = false;
      var matchesSalePrice = false;
      if (lineTotal != null) {
        final tolerance = (lineTotal.abs() * 0.01).clamp(0.05, 1.0);
        mismatch = (quantity * cost - lineTotal).abs() > tolerance;
        if (mismatch && sale != null && (quantity * sale - lineTotal).abs() <= tolerance) {
          matchesSalePrice = true;
        }
      }
      if (costDerived) derived++;
      if (mismatch) mismatches++;
      if (matchesSalePrice) saleMatches++;
      items.add(ImportedInvoiceItem(
        name: name,
        quantity: quantity,
        unitCost: cost,
        salePrice: sale,
        lineTotal: lineTotal,
        totalMismatch: mismatch,
        costDerived: costDerived,
        totalMatchesSalePrice: matchesSalePrice,
      ));
    }

    if (items.isEmpty) {
      return SheetParseResult.rejected(blockedByFormula > 0 ? 'unresolved_formulas' : 'no_valid_rows');
    }

    final metadata = _readMetadata(rows, layout.headerRow);
    var supplier = metadata.supplier;
    if (supplier.isEmpty) {
      final name = sheet.name.trim();
      supplier = _genericSheetName.hasMatch(name) ? fallbackSupplier : name;
    }
    return SheetParseResult.accepted(ImportedInvoice(
      supplierName: supplier,
      invoiceNumber: metadata.invoiceNumber,
      sheetName: sheet.name,
      items: items,
      warnings: {
        if (skipped > 0) 'skipped_rows': skipped,
        if (blockedByFormula > 0) 'unresolved_formulas': blockedByFormula,
        if (mismatches > 0) 'total_mismatch': mismatches,
        if (saleMatches > 0) 'total_matches_sale_price': saleMatches,
        if (derived > 0) 'derived_cost': derived,
      },
    ));
  }

  static _Layout? _findHeader(List<List<XlsxCell>> rows) {
    final limit = rows.length < _headerSearchRows ? rows.length : _headerSearchRows;
    for (var r = 0; r < limit; r++) {
      final columns = <InvoiceColumn, int>{};
      final row = rows[r];
      for (var c = 0; c < row.length; c++) {
        final text = row[c].text;
        if (text.trim().isEmpty) continue;
        final kind = InvoiceColumns.classifyCell(text);
        if (kind != null) columns.putIfAbsent(kind, () => c);
      }
      final hasPrice = columns.containsKey(InvoiceColumn.purchasePrice) ||
          columns.containsKey(InvoiceColumn.unitPrice) ||
          columns.containsKey(InvoiceColumn.total) ||
          columns.containsKey(InvoiceColumn.sellPrice);
      if (!columns.containsKey(InvoiceColumn.quantity) || !hasPrice) continue;

      if (!columns.containsKey(InvoiceColumn.name)) {
        final inferred = _inferNameColumn(rows, r, columns.values.toSet(), row.length);
        if (inferred == null) continue;
        columns[InvoiceColumn.name] = inferred;
      }
      return _Layout(r, columns);
    }
    return null;
  }

  /// The first unlabeled column whose cells below the header are mostly text.
  static int? _inferNameColumn(List<List<XlsxCell>> rows, int headerRow, Set<int> used, int width) {
    for (var c = 0; c < width; c++) {
      if (used.contains(c)) continue;
      var textual = 0;
      var seen = 0;
      for (var r = headerRow + 1; r < rows.length && seen < 6; r++) {
        if (c >= rows[r].length) continue;
        final cell = rows[r][c];
        if (cell.isEmpty) continue;
        seen++;
        if (cell.number == null && OcrTextUtils.parseLocalizedNumber(cell.text) == null) textual++;
      }
      if (seen > 0 && textual * 2 >= seen) return c;
    }
    return null;
  }

  static ({String supplier, String invoiceNumber}) _readMetadata(List<List<XlsxCell>> rows, int headerRow) {
    var supplier = '';
    var invoiceNumber = '';
    for (var r = 0; r < headerRow; r++) {
      final row = rows[r];
      for (var c = 0; c < row.length; c++) {
        final text = row[c].text.trim();
        if (text.isEmpty) continue;

        String valueFor(String inlineValue) {
          if (inlineValue.trim().isNotEmpty) return inlineValue.trim();
          for (var next = c + 1; next < row.length; next++) {
            final candidate = row[next].text.trim();
            if (candidate.isNotEmpty) return candidate;
          }
          return '';
        }

        if (supplier.isEmpty) {
          final match = _supplierLabel.firstMatch(text);
          if (match != null) supplier = valueFor(match.group(1) ?? '');
        }
        if (invoiceNumber.isEmpty) {
          final match = _invoiceLabel.firstMatch(text);
          if (match != null) {
            final value = valueFor(match.group(1) ?? '');
            final token = RegExp(r'[A-Za-z0-9][A-Za-z0-9./\-]*').firstMatch(value)?.group(0) ?? '';
            // Real invoice numbers contain a digit ("Facture d'achat" is a title).
            if (token.length >= 2 && RegExp(r'\d').hasMatch(token)) invoiceNumber = token;
          }
        }
      }
    }
    return (supplier: supplier, invoiceNumber: invoiceNumber);
  }
}

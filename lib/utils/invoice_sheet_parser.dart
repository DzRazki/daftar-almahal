import 'invoice_columns.dart';
import 'invoice_dates.dart';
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

  /// Barcode and expiry date when the sheet has such columns.
  final String barcode;
  final DateTime? expiryDate;

  const ImportedInvoiceItem({
    required this.name,
    required this.quantity,
    required this.unitCost,
    this.salePrice,
    this.lineTotal,
    this.totalMismatch = false,
    this.costDerived = false,
    this.totalMatchesSalePrice = false,
    this.barcode = '',
    this.expiryDate,
  });

  Map<String, Object?> toMap() => {
        'product_name': name,
        'quantity': quantity,
        'unit_cost': unitCost,
        if (salePrice != null) 'sale_price': salePrice,
        if (lineTotal != null) 'line_total': lineTotal,
        if (barcode.isNotEmpty) 'barcode': barcode,
        if (expiryDate != null) 'expiry_date': formatIsoDate(expiryDate!),
      };
}

class ImportedInvoice {
  final String supplierName;
  final String invoiceNumber;
  final String sheetName;
  final List<ImportedInvoiceItem> items;

  /// Invoice date when the sheet states one (a column or a label above the table).
  final DateTime? invoiceDate;

  /// Warning code → count. Codes: skipped_rows, unresolved_formulas,
  /// total_mismatch, total_matches_sale_price, derived_cost.
  final Map<String, int> warnings;

  const ImportedInvoice({
    required this.supplierName,
    required this.invoiceNumber,
    required this.sheetName,
    required this.items,
    this.invoiceDate,
    this.warnings = const {},
  });

  double get total => items.fold<double>(0, (sum, item) => sum + item.quantity * item.unitCost);

  /// Same shape the previous screen returned, so callers keep working.
  Map<String, Object?> toMap() => {
        'supplierName': supplierName,
        'invoiceNumber': invoiceNumber,
        'invoiceDate': invoiceDate == null ? null : formatIsoDate(invoiceDate!),
        'items': items.map((item) => item.toMap()).toList(),
        'sheetName': sheetName,
        'total': total,
        'warnings': warnings,
      };
}

/// Result of parsing one worksheet: either invoices or the reason it was rejected.
///
/// A sheet normally holds one invoice ([invoice]). A "one row per item" sheet
/// whose rows carry different invoice numbers yields one invoice per number:
/// the first is [invoice], the others are [extraInvoices].
class SheetParseResult {
  final ImportedInvoice? invoice;
  final List<ImportedInvoice> extraInvoices;

  /// empty_sheet, no_header, no_price, only_sale_price, no_valid_rows, unresolved_formulas
  final String? rejectCode;

  const SheetParseResult.accepted(ImportedInvoice this.invoice, {this.extraInvoices = const []})
      : rejectCode = null;
  const SheetParseResult.rejected(String this.rejectCode)
      : invoice = null,
        extraInvoices = const [];

  List<ImportedInvoice> get allInvoices => [if (invoice != null) invoice!, ...extraInvoices];
}

class _Layout {
  final int headerRow;
  final Map<InvoiceColumn, int> columns;
  final Map<InvoiceMeta, int> meta;
  const _Layout(this.headerRow, this.columns, this.meta);
}

/// Rows of one invoice while a sheet is being read.
class _Draft {
  String number = '';
  String supplier = '';
  DateTime? date;
  final items = <ImportedInvoiceItem>[];
  int skipped = 0;
  int mismatches = 0;
  int derived = 0;
  int blockedByFormula = 0;
  int saleMatches = 0;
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
  static final RegExp _dateLabel = RegExp(
    r'^\s*(?:date(?:\s+de)?(?:\s+facture)?|invoice\s+date|تاريخ\s+الفاتورة|التاريخ|تاريخ)\s*[:：\-]?\s*(.*)$',
    caseSensitive: false,
  );

  /// Sheet names that say "this is an invoice" rather than who the supplier is.
  static const _genericSheetWords = <String>{
    'sheet', 'feuil', 'feuille', 'ورقه', 'facture', 'factures', 'invoice', 'invoices',
    'achat', 'achats', 'purchase', 'purchases', 'bon', 'commande', 'data', 'donnees',
    'liste', 'import', 'فاتوره', 'فواتير', 'مشتريات', 'شراء', 'الشراء',
  };

  static bool _isGenericSheetName(String name) {
    final words = InvoiceColumns.tokens(name);
    if (words.isEmpty) return true;
    return words.every((word) {
      final base = word.replaceAll(RegExp(r'\d+$'), '');
      return base.isEmpty || _genericSheetWords.contains(base);
    });
  }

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

  /// A date cell: either an Excel day number or text such as 20/12/2026.
  static DateTime? _date(List<XlsxCell> row, int? column) {
    if (column == null || column < 0 || column >= row.length) return null;
    final cell = row[column];
    if (cell.number != null) return excelSerialToDate(cell.number!);
    return parseInvoiceDateText(cell.text);
  }

  static SheetParseResult parse(XlsxSheet sheet, {required String fallbackSupplier}) {
    final rows = sheet.rows;
    if (rows.isEmpty) return const SheetParseResult.rejected('empty_sheet');

    final layout = _findHeader(rows);
    if (layout == null) {
      return const SheetParseResult.rejected('no_header');
    }
    final columns = layout.columns;
    final meta = layout.meta;
    final nameColumn = columns[InvoiceColumn.name]!;
    final quantityColumn = columns[InvoiceColumn.quantity]!;
    final costColumn = columns[InvoiceColumn.purchasePrice] ?? columns[InvoiceColumn.unitPrice];
    final sellColumn = columns[InvoiceColumn.sellPrice];
    final totalColumn = columns[InvoiceColumn.total];
    final numberColumn = meta[InvoiceMeta.invoiceNumber];
    final supplierColumn = meta[InvoiceMeta.supplier];

    // No purchase / unit price column: refuse, even if a total column exists. A
    // cost derived from totals could silently be the selling price.
    if (costColumn == null) {
      return SheetParseResult.rejected(sellColumn != null ? 'only_sale_price' : 'no_price');
    }

    final drafts = <String, _Draft>{};
    var currentKey = '';
    var itemCount = 0;

    for (var r = layout.headerRow + 1; r < rows.length && itemCount < maxItems; r++) {
      final row = rows[r];
      if (row.every((cell) => cell.isEmpty)) continue;

      // Which invoice does this row belong to? Its own invoice number if it has
      // one, else its supplier, else the invoice of the previous row.
      final numberCell = _text(row, numberColumn);
      final supplierCell = _text(row, supplierColumn);
      final key = numberCell.isNotEmpty
          ? numberCell.toLowerCase()
          : (supplierCell.isNotEmpty ? '|${supplierCell.toLowerCase()}' : currentKey);
      _Draft draft() {
        currentKey = key;
        final d = drafts.putIfAbsent(key, _Draft.new);
        if (d.number.isEmpty) d.number = numberCell;
        if (d.supplier.isEmpty) d.supplier = supplierCell;
        d.date ??= _date(row, meta[InvoiceMeta.date]);
        return d;
      }

      final name = _text(row, nameColumn);
      if (name.isEmpty) {
        // A label such as "Total" in another column is not a broken product row.
        if (!row.any((cell) => InvoiceColumns.isSummaryLabel(cell.text))) draft().skipped++;
        continue;
      }
      if (InvoiceColumns.isSummaryLabel(name)) continue;

      final quantity = _number(row, quantityColumn);
      if (quantity == null || quantity <= 0) {
        final d = draft();
        if (quantity == null && _isUnresolvedFormula(row, quantityColumn)) d.blockedByFormula++;
        d.skipped++;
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
        final d = draft();
        if (cost == null && _isUnresolvedFormula(row, costColumn)) d.blockedByFormula++;
        d.skipped++;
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
      final d = draft();
      if (costDerived) d.derived++;
      if (mismatch) d.mismatches++;
      if (matchesSalePrice) d.saleMatches++;
      d.items.add(ImportedInvoiceItem(
        name: name,
        quantity: quantity,
        unitCost: cost,
        salePrice: sale,
        lineTotal: lineTotal,
        totalMismatch: mismatch,
        costDerived: costDerived,
        totalMatchesSalePrice: matchesSalePrice,
        barcode: _text(row, meta[InvoiceMeta.barcode]),
        expiryDate: _date(row, meta[InvoiceMeta.expiry]),
      ));
      itemCount++;
    }

    final withItems = drafts.values.where((d) => d.items.isNotEmpty).toList();
    if (withItems.isEmpty) {
      final blocked = drafts.values.any((d) => d.blockedByFormula > 0);
      return SheetParseResult.rejected(blocked ? 'unresolved_formulas' : 'no_valid_rows');
    }

    final metadata = _readMetadata(rows, layout.headerRow);
    var defaultSupplier = metadata.supplier;
    if (defaultSupplier.isEmpty) {
      final sheetName = sheet.name.trim();
      defaultSupplier = _isGenericSheetName(sheetName) ? fallbackSupplier : sheetName;
    }

    final invoices = [
      for (final d in withItems)
        ImportedInvoice(
          supplierName: d.supplier.isNotEmpty ? d.supplier : defaultSupplier,
          invoiceNumber: d.number.isNotEmpty ? d.number : metadata.invoiceNumber,
          invoiceDate: d.date ?? metadata.date,
          sheetName: sheet.name,
          items: d.items,
          warnings: {
            if (d.skipped > 0) 'skipped_rows': d.skipped,
            if (d.blockedByFormula > 0) 'unresolved_formulas': d.blockedByFormula,
            if (d.mismatches > 0) 'total_mismatch': d.mismatches,
            if (d.saleMatches > 0) 'total_matches_sale_price': d.saleMatches,
            if (d.derived > 0) 'derived_cost': d.derived,
          },
        ),
    ];
    return SheetParseResult.accepted(invoices.first, extraInvoices: invoices.sublist(1));
  }

  static _Layout? _findHeader(List<List<XlsxCell>> rows) {
    final limit = rows.length < _headerSearchRows ? rows.length : _headerSearchRows;
    for (var r = 0; r < limit; r++) {
      final columns = <InvoiceColumn, int>{};
      final meta = <InvoiceMeta, int>{};
      final row = rows[r];
      for (var c = 0; c < row.length; c++) {
        final text = row[c].text;
        if (text.trim().isEmpty) continue;
        final kind = InvoiceColumns.classifyCell(text);
        if (kind != null) {
          columns.putIfAbsent(kind, () => c);
        } else {
          final info = InvoiceColumns.classifyMetaCell(text);
          if (info != null) meta.putIfAbsent(info, () => c);
        }
      }
      final hasPrice = columns.containsKey(InvoiceColumn.purchasePrice) ||
          columns.containsKey(InvoiceColumn.unitPrice) ||
          columns.containsKey(InvoiceColumn.total) ||
          columns.containsKey(InvoiceColumn.sellPrice);
      if (!columns.containsKey(InvoiceColumn.quantity) || !hasPrice) continue;

      if (!columns.containsKey(InvoiceColumn.name)) {
        final used = <int>{...columns.values, ...meta.values};
        final inferred = _inferNameColumn(rows, r, used, row.length);
        if (inferred == null) continue;
        columns[InvoiceColumn.name] = inferred;
      }
      return _Layout(r, columns, meta);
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

  static ({String supplier, String invoiceNumber, DateTime? date}) _readMetadata(
      List<List<XlsxCell>> rows, int headerRow) {
    var supplier = '';
    var invoiceNumber = '';
    DateTime? date;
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
        if (date == null) {
          final match = _dateLabel.firstMatch(text);
          if (match != null) {
            final cell = row.skip(c + 1).firstWhere((x) => !x.isEmpty, orElse: () => XlsxCell.empty);
            final inline = (match.group(1) ?? '').trim();
            date = inline.isNotEmpty
                ? parseInvoiceDateText(inline)
                : (cell.number != null ? excelSerialToDate(cell.number!) : parseInvoiceDateText(cell.text));
          }
        }
      }
    }
    return (supplier: supplier, invoiceNumber: invoiceNumber, date: date);
  }
}

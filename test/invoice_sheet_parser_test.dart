import 'dart:io';

import 'package:daftar_almahal/utils/invoice_columns.dart';
import 'package:daftar_almahal/utils/invoice_sheet_parser.dart';
import 'package:daftar_almahal/utils/xlsx_reader.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, SheetParseResult> parseFixture(String name) {
  final workbook = XlsxReader.read(File('test/fixtures/xlsx/$name').readAsBytesSync());
  return {
    for (final sheet in workbook.sheets)
      sheet.name: InvoiceSheetParser.parse(sheet, fallbackSupplier: 'FALLBACK'),
  };
}

List<XlsxCell> cells(List<Object?> values) => values
    .map((v) => v is num ? XlsxCell(text: '$v', number: v.toDouble()) : XlsxCell(text: '${v ?? ''}'))
    .toList();

XlsxSheet sheetOf(List<List<Object?>> rows, {String name = 'Feuil1'}) =>
    XlsxSheet(name: name, hidden: false, rows: rows.map(cells).toList());

void main() {
  group('InvoiceColumns', () {
    test('classifies French, English and Arabic headers', () {
      expect(InvoiceColumns.classifyCell('Désignation'), InvoiceColumn.name);
      expect(InvoiceColumns.classifyCell('Qté'), InvoiceColumn.quantity);
      expect(InvoiceColumns.classifyCell('Prix d\'achat HT'), InvoiceColumn.purchasePrice);
      expect(InvoiceColumns.classifyCell('Prix de vente'), InvoiceColumn.sellPrice);
      expect(InvoiceColumns.classifyCell('P.U'), InvoiceColumn.unitPrice);
      expect(InvoiceColumns.classifyCell('Unit cost'), InvoiceColumn.purchasePrice);
      expect(InvoiceColumns.classifyCell('Selling price'), InvoiceColumn.sellPrice);
      expect(InvoiceColumns.classifyCell('سعر الشراء'), InvoiceColumn.purchasePrice);
      expect(InvoiceColumns.classifyCell('سعر البيع'), InvoiceColumn.sellPrice);
      expect(InvoiceColumns.classifyCell('الإجمالي'), InvoiceColumn.total);
      expect(InvoiceColumns.classifyCell('Total TVA'), InvoiceColumn.tax,
          reason: 'a tax total must not be read as the line total');
      expect(InvoiceColumns.classifyCell('Remarque'), isNull);
    });

    test('recognises totals / tax lines but not products', () {
      expect(InvoiceColumns.isSummaryLabel('Total HT'), isTrue);
      expect(InvoiceColumns.isSummaryLabel('المجموع'), isTrue);
      expect(InvoiceColumns.isSummaryLabel('TVA 19%'), isTrue);
      expect(InvoiceColumns.isSummaryLabel('Lait longue durée'), isFalse);
    });
  });

  group('Excel invoices from real files', () {
    test('formulas without cached values import correctly (root cause of the crash)', () {
      final result = parseFixture('formulas_no_cache.xlsx')['Facture']!;
      final invoice = result.invoice!;
      expect(invoice.supplierName, 'Marché Central');
      expect(invoice.invoiceNumber, 'FA-2026/12');
      expect(invoice.items.map((i) => i.name), ['Lait longue durée', 'Huile 5L', 'Sucre']);
      expect(invoice.items.map((i) => i.unitCost), [90, 1250.5, 80]);
      expect(invoice.items.map((i) => i.quantity), [10, 4, 25]);
      expect(invoice.items[1].lineTotal, 5002);
      expect(invoice.total, closeTo(7902, 1e-9));
      // quantity 0 and the empty-name row are skipped; "Total" is ignored silently.
      expect(invoice.warnings, {'skipped_rows': 2});
    });

    test('French, English and Arabic sheets in one workbook; sheets without a table are rejected', () {
      final results = parseFixture('multilang_sheets.xlsx');
      expect(results['FR']!.invoice!.items.single.unitCost, 480);
      expect(results['EN']!.invoice!.items.single.unitCost, 12.5);
      expect(results['AR']!.invoice!.items.single.unitCost, 45);
      expect(results['Notes']!.invoice, isNull);
      expect(results['Notes']!.rejectCode, 'no_header');
    });

    test('never confuses the selling price with the purchase price', () {
      final results = parseFixture('sale_price_trap.xlsx');
      final items = results['Achat']!.invoice!.items;
      expect(items.map((i) => i.unitCost), [120, 60], reason: 'cost comes from "Prix d\'achat"');
      expect(items.map((i) => i.salePrice), [180, 90]);
      // A sheet that only has selling prices (and sale totals) is refused.
      expect(results['SalesOnly']!.invoice, isNull);
      expect(results['SalesOnly']!.rejectCode, 'only_sale_price');
    });

    test('reads thousands/decimal separators in several locales and Arabic digits', () {
      final items = parseFixture('localized_numbers.xlsx')['Nombres']!.invoice!.items;
      expect(items.map((i) => i.unitCost), [1250, 1250, 1250, 350.5, 800]);
      expect(items.map((i) => i.quantity), [2, 1, 3, 10, 0.125]);
      expect(items.every((i) => !i.totalMismatch), isTrue);
    });

    test('skips incomplete rows, derives a missing price from the total, ignores summary rows', () {
      final invoice = parseFixture('partial_rows.xlsx')['Partiel']!.invoice!;
      expect(invoice.items.map((i) => i.name), ['Valide A', 'Prix vide mais total', 'Valide B']);
      final derived = invoice.items[1];
      expect(derived.unitCost, 25);
      expect(derived.costDerived, isTrue);
      // missing quantity, text quantity, negative price, no price and no total
      expect(invoice.warnings, {'skipped_rows': 4, 'derived_cost': 1});
    });

    test('hand-made packages with inline strings parse like any other', () {
      final invoice = parseFixture('inline_strings_single_quotes.xlsx')['Facture & Co']!.invoice!;
      expect(invoice.supplierName, 'Facture & Co');
      expect(invoice.items.single.name, 'Thé vert');
      expect(invoice.items.single.unitCost, 8.5);
      expect(invoice.warnings, {'skipped_rows': 1});
    });
  });

  group('Excel invoices from in-memory sheets', () {
    test('an empty sheet and a header-only sheet are rejected with distinct codes', () {
      expect(InvoiceSheetParser.parse(const XlsxSheet(name: 'X', hidden: false, rows: []),
          fallbackSupplier: 'S').rejectCode, 'empty_sheet');
      final headerOnly = sheetOf([
        ['Désignation', 'Qté', 'Prix achat'],
      ]);
      expect(InvoiceSheetParser.parse(headerOnly, fallbackSupplier: 'S').rejectCode, 'no_valid_rows');
    });

    test('formulas that cannot be evaluated are reported, not crashed on', () {
      final sheet = XlsxSheet(name: 'F', hidden: false, rows: [
        cells(['Désignation', 'Qté', 'Prix achat']),
        [
          const XlsxCell(text: 'Lait'),
          const XlsxCell(formula: 'SUM(A1:A3)'),
          const XlsxCell(text: '5', number: 5),
        ],
      ]);
      final result = InvoiceSheetParser.parse(sheet, fallbackSupplier: 'S');
      expect(result.invoice, isNull);
      expect(result.rejectCode, 'unresolved_formulas');
    });

    test('purchase price wins over a generic unit price column', () {
      final sheet = sheetOf([
        ['Article', 'Qté', 'Prix unitaire', 'Prix achat'],
        ['X', 2, 99, 40],
      ]);
      expect(InvoiceSheetParser.parse(sheet, fallbackSupplier: 'S').invoice!.items.single.unitCost, 40);
    });

    test('an unlabeled name column is inferred from the text cells', () {
      final sheet = sheetOf([
        ['', 'Qté', 'Prix achat'],
        ['Lait', 3, 10],
      ]);
      final invoice = InvoiceSheetParser.parse(sheet, fallbackSupplier: 'S').invoice!;
      expect(invoice.items.single.name, 'Lait');
      expect(invoice.items.single.quantity, 3);
    });

    test('recognizes common Algerian invoice header variants', () {
      final sheet = sheetOf([
        ['Désignation article', 'Qté livrée', 'P.U.A'],
        ['Lait poudre', 4, 820],
        ['Huile végétale', 2, 950],
      ]);
      final invoice = InvoiceSheetParser.parse(sheet, fallbackSupplier: 'S').invoice!;
      expect(invoice.items.map((item) => item.name), ['Lait poudre', 'Huile végétale']);
      expect(invoice.items.map((item) => item.quantity), [4, 2]);
      expect(invoice.items.map((item) => item.unitCost), [820, 950]);
    });

    test('generic sheet names fall back to the supplier chosen in the app', () {
      final sheet = sheetOf([
        ['Article', 'Qté', 'Prix achat'],
        ['Lait', 1, 10],
      ], name: 'Sheet1');
      expect(InvoiceSheetParser.parse(sheet, fallbackSupplier: 'Marché').invoice!.supplierName, 'Marché');
    });

    test('a total that equals quantity × selling price flags a possible column mix-up', () {
      final sheet = sheetOf([
        ['Article', 'Qté', 'Prix achat', 'Prix vente', 'Total'],
        ['Jus', 6, 120, 180, 1080],
      ]);
      final invoice = InvoiceSheetParser.parse(sheet, fallbackSupplier: 'S').invoice!;
      final item = invoice.items.single;
      expect(item.unitCost, 120);
      expect(item.totalMismatch, isTrue);
      expect(item.totalMatchesSalePrice, isTrue);
      expect(invoice.warnings['total_matches_sale_price'], 1);
    });

    test('a sheet with quantity and total but no purchase price is refused, even with totals', () {
      final sheet = sheetOf([
        ['Désignation', 'Qté', 'Total'],
        ['Lait', 10, 900],
      ]);
      final result = InvoiceSheetParser.parse(sheet, fallbackSupplier: 'S');
      expect(result.invoice, isNull);
      expect(result.rejectCode, 'no_price');
    });

    test('a selling price + total without any purchase price is refused as only_sale_price', () {
      final sheet = sheetOf([
        ['Désignation', 'Qté', 'Prix vente', 'Total'],
        ['Lait', 10, 90, 900],
      ]);
      expect(InvoiceSheetParser.parse(sheet, fallbackSupplier: 'S').rejectCode, 'only_sale_price');
    });

    test('with a selling-price column, an empty purchase cell is skipped, never derived from a total', () {
      final sheet = sheetOf([
        ['Désignation', 'Qté', 'Prix achat', 'Prix vente', 'Total'],
        ['Lait', 10, null, 90, 900],
        ['Huile', 2, 50, 70, 100],
      ]);
      final invoice = InvoiceSheetParser.parse(sheet, fallbackSupplier: 'S').invoice!;
      expect(invoice.items.map((i) => i.name), ['Huile']);
      expect(invoice.warnings, {'skipped_rows': 1});
    });
  });
}

import 'package:daftar_almahal/utils/invoice_columns.dart';
import 'package:daftar_almahal/utils/invoice_dates.dart';
import 'package:daftar_almahal/utils/invoice_sheet_parser.dart';
import 'package:daftar_almahal/utils/xlsx_reader.dart';
import 'package:flutter_test/flutter_test.dart';

XlsxSheet sheetNamed(String name, List<List<Object?>> rows) => XlsxSheet(
      name: name,
      hidden: false,
      rows: [
        for (final row in rows)
          [
            for (final v in row)
              v is num ? XlsxCell(text: '$v', number: v.toDouble()) : XlsxCell(text: '${v ?? ''}'),
          ],
      ],
    );

const _flatHeader = [
  'N° facture', 'Date', 'Nom fournisseur', 'Téléphone fournisseur', 'Adresse fournisseur',
  'Nom produit', 'Quantité', 'Prix achat unitaire (DZD)', 'Prix vente unitaire (DZD)',
  'Code-barres', 'Date péremption', 'TVA (%)', 'Montant payé (DZD)',
];

void main() {
  group('Flat "one row per item" Excel layout', () {
    final sheet = sheetNamed('Facture_Achat', [
      _flatHeader,
      ['ACH-2026-001', '20/12/2026', 'SARL El Waha Distribution', '0551234567', 'Oran', 'زيت نباتي 1 لتر', 10, 120, 160, '', '31/12/2027', 19, 0],
      ['ACH-2026-001', '20/12/2026', 'SARL El Waha Distribution', '0551234567', 'Oran', 'سكر أبيض 1 كغ', 6, 250, 300, '', '31/12/2027', 19, 0],
    ]);

    test('reads number, supplier, date and items from the columns', () {
      final result = InvoiceSheetParser.parse(sheet, fallbackSupplier: 'Fallback');
      final invoice = result.invoice!;
      expect(invoice.invoiceNumber, 'ACH-2026-001');
      expect(invoice.supplierName, 'SARL El Waha Distribution');
      expect(invoice.invoiceDate, DateTime(2026, 12, 20));
      expect(invoice.items.map((i) => i.name), ['زيت نباتي 1 لتر', 'سكر أبيض 1 كغ']);
      expect(invoice.items.map((i) => i.quantity), [10, 6]);
      expect(invoice.items.map((i) => i.unitCost), [120, 250]);
      expect(invoice.items.map((i) => i.salePrice), [160, 300]);
      expect(invoice.total, 2700);
      expect(result.extraInvoices, isEmpty);
    });

    test('"Montant payé" is not the line total, so no false mismatch warning', () {
      final invoice = InvoiceSheetParser.parse(sheet, fallbackSupplier: 'F').invoice!;
      expect(invoice.warnings['total_mismatch'], isNull);
      expect(InvoiceColumns.classifyCell('Montant payé (DZD)'), isNot(InvoiceColumn.total));
    });

    test('expiry date is carried to the item', () {
      final item = InvoiceSheetParser.parse(sheet, fallbackSupplier: 'F').invoice!.items.first;
      expect(item.expiryDate, DateTime(2027, 12, 31));
      expect(item.toMap()['expiry_date'], '2027-12-31');
    });

    test('different invoice numbers produce separate invoices', () {
      final two = sheetNamed('Facture_Achat', [
        _flatHeader,
        ['A-1', '01/01/2026', 'Sup 1', '', '', 'Lait', 2, 100, 0, '', '', 0, 0],
        ['A-2', '02/01/2026', 'Sup 2', '', '', 'Eau', 3, 50, 0, '', '', 0, 0],
      ]);
      final result = InvoiceSheetParser.parse(two, fallbackSupplier: 'F');
      expect(result.allInvoices.map((i) => i.invoiceNumber), ['A-1', 'A-2']);
      expect(result.allInvoices.map((i) => i.supplierName), ['Sup 1', 'Sup 2']);
    });

    test('a generic sheet name never becomes the supplier', () {
      final noSupplier = sheetNamed('Facture_Achat', [
        ['Désignation', 'Qté', 'Prix achat'],
        ['Lait', 2, 100],
      ]);
      final invoice = InvoiceSheetParser.parse(noSupplier, fallbackSupplier: 'Fournisseur choisi').invoice!;
      expect(invoice.supplierName, 'Fournisseur choisi');
    });
  });

  group('Invoice dates', () {
    test('day-first and ISO formats', () {
      expect(parseInvoiceDateText('20/12/2025'), DateTime(2025, 12, 20));
      expect(parseInvoiceDateText('2025-12-20'), DateTime(2025, 12, 20));
      expect(parseInvoiceDateText('05.03.2026'), DateTime(2026, 3, 5));
      expect(parseInvoiceDateText('31/02/2026'), isNull);
      expect(parseInvoiceDateText('no date'), isNull);
    });

    test('labelled date wins, including the truncated Arabic label from OCR', () {
      expect(findInvoiceDateInText('التار : : 20/12/2025'), DateTime(2025, 12, 20));
      expect(findInvoiceDateInText('Date: 03/04/2026\nExp 01/01/2030'), DateTime(2026, 4, 3));
      expect(findInvoiceDateInText('rien ici'), isNull);
    });

    test('Excel serial numbers', () {
      expect(excelSerialToDate(46011), DateTime(2025, 12, 20));
      expect(excelSerialToDate(5), isNull);
    });

    test('formatIsoDate pads', () {
      expect(formatIsoDate(DateTime(2026, 3, 5)), '2026-03-05');
    });
  });
}

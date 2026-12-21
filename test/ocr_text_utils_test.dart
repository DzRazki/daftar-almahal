import 'package:flutter_test/flutter_test.dart';
import 'package:daftar_almahal/utils/ocr_text_utils.dart';

void main() {
  group('OcrTextUtils.parseInvoiceRows', () {
    test('ignores invoice metadata and dates above the item table header', () {
      const text = '''
Fournisseur: Marché Central
Facture N°: 2026-12-17
Date: 17/12/2026
Qte | Désignation | P.U | Total
Lait longue durée | 10 | 90 | 900
''';

      final rows = OcrTextUtils.parseInvoiceRows(text);

      expect(rows, hasLength(1));
      expect(rows.single['product_name'], contains('Lait longue durée'));
      expect(rows.single['quantity'], 10);
      expect(rows.single['unit_cost'], 90);
      expect(rows.single['ocr_line_total'], 900);
      expect(rows.single['ocr_total_matches'], isTrue);
    });

    test('returns no product rows when quantity and unit-price headers are absent', () {
      const text = '''
Facture N°: 2026-12-17
Date: 17/12/2026
Total: 4 300 DA
''';

      expect(OcrTextUtils.parseInvoiceRows(text), isEmpty);
    });
    test('uses detected columns when their order differs and product name contains digits', () {
      const text = '''
Fournisseur: El Waha
Facture N°: ACH-2026-001
Désignation | Prix d'achat | Quantité | Total ligne
Huile végétale 1L | 120,00 | 10 | 1 200,00
Sucre 1kg | 250 | 6 | 1 500
TVA 19% | | | 513
Total TTC | | | 3 213
''';

      final rows = OcrTextUtils.parseInvoiceRows(text);

      expect(rows, hasLength(2));
      expect(rows[0]['product_name'], 'Huile végétale 1L');
      expect(rows[0]['quantity'], 10);
      expect(rows[0]['unit_cost'], 120);
      expect(rows[0]['ocr_line_total'], 1200);
      expect(rows[0]['ocr_total_matches'], isTrue);
      expect(rows[1]['product_name'], 'Sucre 1kg');
      expect(rows[1]['quantity'], 6);
      expect(rows[1]['unit_cost'], 250);
    });

    test('recognizes Arabic purchase price headings and reordered quantity column', () {
      const text = '''
اسم الصنف | سعر الشراء | الكمية | الإجمالي
زيت 1 لتر | ١٢٠٫٥٠ | ١٠ | ١٢٠٥
''';

      final rows = OcrTextUtils.parseInvoiceRows(text);

      expect(rows, hasLength(1));
      expect(rows.single['product_name'], 'زيت 1 لتر');
      expect(rows.single['quantity'], 10);
      expect(rows.single['unit_cost'], 120.5);
      expect(rows.single['ocr_line_total'], 1205);
      expect(rows.single['ocr_total_matches'], isTrue);
    });

    test('supports French unit price and purchase price header aliases', () {
      for (final heading in ["Prix d'achat", 'Prix achat', 'Prix unitaire', 'Unit price', 'Purchase price']) {
        final text = '''
Désignation | Quantité | $heading | Total
Café 250g | 2 | 300 | 600
''';
        final rows = OcrTextUtils.parseInvoiceRows(text);
        expect(rows, hasLength(1), reason: heading);
        expect(rows.single['product_name'], 'Café 250g', reason: heading);
        expect(rows.single['quantity'], 2, reason: heading);
        expect(rows.single['unit_cost'], 300, reason: heading);
      }
    });

  });

  group('OCR purchase/selling price safety', () {
    test('keeps purchase and selling prices separate', () {
      const text = '''
Désignation Qté Prix achat Prix vente Total HT
Sucre 25 80 100 2000
''';
      final row = OcrTextUtils.parseInvoiceRows(text).single;
      expect(row['unit_cost'], 80);
      expect(row['purchase_price'], 80);
      expect(row['sale_price'], 100);
      expect(row['ocr_total_matches'], isTrue);
    });

    test('refuses a selling-price-only invoice', () {
      const text = '''
Désignation Qté Prix vente Total
Biscuit 10 90 900
''';
      expect(OcrTextUtils.parseInvoiceRows(text), isEmpty);
      expect(OcrTextUtils.parseInvoice(text).rejectCode, 'only_sale_price');
    });

    test('does not shift total into the missing selling-price column', () {
      const text = '''
Désignation Qté Prix achat Prix vente Total
Lait 10 90 900
''';
      final row = OcrTextUtils.parseInvoiceRows(text).single;
      expect(row['unit_cost'], 90);
      expect(row['sale_price'], isNull);
      expect(row['ocr_line_total'], 900);
      expect(row['ocr_total_matches'], isTrue);
    });

    test('warns when the line total matches quantity times selling price', () {
      const text = '''
Désignation Qté Prix achat Prix vente Total
Jus 6 120 180 1080
''';
      final row = OcrTextUtils.parseInvoiceRows(text).single;
      expect(row['unit_cost'], 120);
      expect(row['sale_price'], 180);
      expect(row['ocr_total_matches'], isFalse);
      expect(row['total_matches_sale_price'], isTrue);
    });

    test('parses Arabic RTL rows and Arabic-Indic digits', () {
      const text = '''
المجموع الكمية سعر الشراء سعر البيع اسم الصنف
600 ١٠ ٦٠ ٩٠ بسكويت
''';
      final row = OcrTextUtils.parseInvoiceRows(text).single;
      expect(row['quantity'], 10);
      expect(row['unit_cost'], 60);
      expect(row['sale_price'], 90);
      expect(row['ocr_line_total'], 600);
    });

    test('parses localized decimal and grouped amounts', () {
      expect(OcrTextUtils.parseLocalizedNumber('1,250.50'), 1250.5);
      expect(OcrTextUtils.parseLocalizedNumber('1.250,00'), 1250);
      expect(OcrTextUtils.parseLocalizedNumber('0,125'), 0.125);
      expect(OcrTextUtils.parseLocalizedNumber('١٢٣٫٥'), 123.5);
    });
  });

}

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
  });

  group('OcrTextUtils.parseInvoiceRows (purchase vs sale price, languages, formats)', () {
    double cost(Map<String, Object?> row) => (row['unit_cost'] as num).toDouble();

    test('French: reads the purchase price, keeps the selling price separate', () {
      const text = '''
Désignation   Qté   Prix achat   Prix vente   Total HT
Huile de table 5L   4   1 250,00   1 400,00   5 000,00
Sucre cristallisé   25   80   100   2 000,00
Sous-total   7 000,00
TVA 19%   1 330,00
Net à payer   8 330,00
''';
      final rows = OcrTextUtils.parseInvoiceRows(text);
      expect(rows.map((r) => r['product_name']), ['Huile de table 5L', 'Sucre cristallisé']);
      expect(rows.map(cost), [1250, 80]);
      expect(rows.map((r) => r['sale_price']), [1400, 100]);
      expect(rows.map((r) => r['price_source']), ['purchase', 'purchase']);
      expect(rows.every((r) => r['ocr_total_matches'] == true), isTrue);
    });

    test('column order is read from the header: selling price before purchase price', () {
      const text = '''
Article | Prix vente | Qté | Prix achat | Total
Biscuit chocolat | 90 | 10 | 60 | 600
''';
      final row = OcrTextUtils.parseInvoiceRows(text).single;
      expect(cost(row), 60);
      expect(row['sale_price'], 90);
      expect(row['quantity'], 10);
    });

    test('recognizes common Algerian French and Arabic purchase-column labels', () {
      const french = '''
Désignation article | Qté livrée | P.U.A
Lait en poudre | 4 | 820
Huile végétale | 2 | 950
''';
      final frRows = OcrTextUtils.parseInvoice(french).rows;
      expect(frRows.map((row) => row['product_name']), ['Lait en poudre', 'Huile végétale']);
      expect(frRows.map((row) => row['quantity']), [4, 2]);
      expect(frRows.map(cost), [820, 950]);

      const arabic = '''
اسم المنتوج | الكمية المستلمة | سعر شراء الوحدة
حليب بودرة | 4 | 820
زيت نباتي | 2 | 950
''';
      final arRows = OcrTextUtils.parseInvoice(arabic).rows;
      expect(arRows.map((row) => row['product_name']), ['حليب بودرة', 'زيت نباتي']);
      expect(arRows.map((row) => row['quantity']), [4, 2]);
      expect(arRows.map(cost), [820, 950]);
    });

    test('a header with only a selling price is never imported as costs', () {
      const text = '''
Désignation   Qté   Prix vente   Total
Biscuit   10   90   900
''';
      expect(OcrTextUtils.parseInvoiceRows(text), isEmpty);
    });

    test('English headers and 1,250.50 style numbers', () {
      const text = '''
Item   Qty   Unit cost   Selling price   Amount
Green tea 100g   12   2.50   4.00   30.00
Olive oil 1L   3   1,250.50   1,500.00   3,751.50
Total   3,781.50
''';
      final rows = OcrTextUtils.parseInvoiceRows(text);
      expect(rows, hasLength(2));
      expect(cost(rows[0]), 2.5);
      expect(cost(rows[1]), 1250.5);
      expect(rows[1]['product_name'], 'Olive oil 1L');
      expect(rows[1]['ocr_line_total'], 3751.5);
    });

    test('Arabic right-to-left rows (numbers first) and Arabic-Indic digits', () {
      const rtl = '''
المجموع   الكمية   سعر الشراء   سعر البيع   اسم الصنف
600   10   60   90   بسكويت شوكولا
5002   4   1250,5   1400   زيت المائدة
''';
      final rows = OcrTextUtils.parseInvoiceRows(rtl);
      expect(rows.map((r) => r['product_name']), ['بسكويت شوكولا', 'زيت المائدة']);
      expect(rows.map(cost), [60, 1250.5]);
      expect(rows.map((r) => r['sale_price']), [90, 1400]);

      const digits = 'اسم الصنف الكمية سعر الشراء الإجمالي\nعصير برتقال ١٢ ٤٥ ٥٤٠\n';
      final row = OcrTextUtils.parseInvoiceRows(digits).single;
      expect(row['quantity'], 12);
      expect(cost(row), 45);
      expect(row['ocr_line_total'], 540);
    });

    test('rejoins OCR-split thousands groups', () {
      const text = '''
Désignation   Qté   P.U   Total
Farine 25kg   2   1 250,00   2 500,00
Riz   1   950   950
''';
      final rows = OcrTextUtils.parseInvoiceRows(text);
      expect(rows.map(cost), [1250, 950]);
      expect(rows.map((r) => r['ocr_line_total']), [2500, 950]);
    });

    test('digits inside product names and leading row numbers do not become columns', () {
      const text = '''
N°  Désignation  Qté  Prix achat  Total
1 | Eau minérale 1,5L | 6 | 25 | 150
2 | Pack 12 yaourts | 3 | 180,50 | 541,50
''';
      final rows = OcrTextUtils.parseInvoiceRows(text);
      expect(rows.map((r) => r['product_name']), ['Eau minérale 1,5L', 'Pack 12 yaourts']);
      expect(rows.map((r) => r['quantity']), [6, 3]);
      expect(rows.map(cost), [25, 180.5]);
    });

    test('a row without the optional total column is still read', () {
      const text = '''
Désignation   Qté   Prix achat   Total
Lait   10   90
''';
      final row = OcrTextUtils.parseInvoiceRows(text).single;
      expect(row['quantity'], 10);
      expect(cost(row), 90);
      expect(row['ocr_total_matches'], isNull);
    });

    test('flags a total that matches quantity × selling price (possible swapped columns)', () {
      const text = '''
Désignation   Qté   Prix achat   Prix vente   Total
Jus   6   120   180   1080
''';
      final row = OcrTextUtils.parseInvoiceRows(text).single;
      expect(cost(row), 120);
      expect(row['ocr_total_matches'], isFalse);
      expect(row['total_matches_sale_price'], isTrue);
    });

    test('ignores incomplete, text-only and numeric-only lines', () {
      const text = '''
Désignation   Qté   Prix achat   Total
Lait 10
Merci de votre confiance
12 45 90 120
''';
      expect(OcrTextUtils.parseInvoiceRows(text), isEmpty);
    });
  });

  group('OcrTextUtils labeled invoice rows', () {
    test('reads the supplied Arabic labeled-line invoice without a table header', () {
      const text = '''
مركز التسوق العائلي الخير
فاتورة شراء
رقم الفاتورة: 2025/047
التاريخ: 20/12/2025
الأصناف:
- حليب بودرة | الكمية: 10 | سعر الشراء: 820.00 | المجموع: 8,200.00
- زيت نباتي | الكمية: 5 | سعر الشراء: 950.00 | المجموع: 4,750.00
- سكر | الكمية: 20 | سعر الشراء: 280.00 | المجموع: 5,600.00
المجموع الفرعي: 18,550.00
الضريبة (19%): 3,514.50
المجموع الكلي: 22,064.50 دج
''';
      final rows = OcrTextUtils.parseInvoice(text).rows;
      expect(rows, hasLength(3));
      expect(rows.map((row) => row['product_name']), ['حليب بودرة', 'زيت نباتي', 'سكر']);
      expect(rows.map((row) => row['quantity']), [10, 5, 20]);
      expect(rows.map((row) => row['unit_cost']), [820, 950, 280]);
      expect(rows.map((row) => row['ocr_line_total']), [8200, 4750, 5600]);
      expect(rows.every((row) => row['ocr_total_matches'] == true), isTrue);
    });

    test('field order and supported language labels can vary between suppliers', () {
      const text = '''
Produit: Lait | Prix d'achat: 1250,50 | Qté: 2 | Montant: 2 501,00
Item: Green tea | Amount: 30.00 | Unit cost: 2.50 | Qty: 12
''';
      final rows = OcrTextUtils.parseInvoice(text).rows;
      expect(rows, hasLength(2));
      expect(rows[0]['product_name'], 'Lait');
      expect(rows[0]['quantity'], 2);
      expect(rows[0]['unit_cost'], 1250.5);
      expect(rows[1]['product_name'], 'Green tea');
      expect(rows[1]['quantity'], 12);
      expect(rows[1]['unit_cost'], 2.5);
    });

    test('does not use a selling price or line total as purchase cost', () {
      const saleOnly = 'Biscuit | Quantité: 10 | Prix de vente: 90 | Total: 900';
      final result = OcrTextUtils.parseInvoice(saleOnly);
      expect(result.rows, isEmpty);
      expect(result.rejectCode, 'only_sale_price');

      const totalOnly = 'Lait | Quantité: 10 | Total: 900';
      final noCost = OcrTextUtils.parseInvoice(totalOnly);
      expect(noCost.rows, isEmpty);
      expect(noCost.rejectCode, 'no_purchase_price');
    });
  });

  group('OcrTextUtils.parseInvoice (refusal rules and fields)', () {
    test('a table with quantity and total but no purchase price is refused, even with totals', () {
      const text = '''
Désignation   Qté   Total
Lait   10   900
''';
      final result = OcrTextUtils.parseInvoice(text);
      expect(result.rows, isEmpty);
      expect(result.rejectCode, 'no_purchase_price');
      expect(OcrTextUtils.parseInvoiceRows(text), isEmpty);
    });

    test('a selling-price-only table (even with a total column) is refused as only_sale_price', () {
      const text = '''
Désignation   Qté   Prix vente   Total
Biscuit   10   90   900
''';
      final result = OcrTextUtils.parseInvoice(text);
      expect(result.rows, isEmpty);
      expect(result.rejectCode, 'only_sale_price');

      const arabic = 'اسم الصنف الكمية سعر البيع الإجمالي\nعصير 12 60 720\n';
      expect(OcrTextUtils.parseInvoice(arabic).rejectCode, 'only_sale_price');
    });

    test('text without an item table reports no_header', () {
      const text = 'Facture N°: 2026-12-17\nTotal: 4 300 DA\n';
      final result = OcrTextUtils.parseInvoice(text);
      expect(result.rows, isEmpty);
      expect(result.rejectCode, 'no_header');
    });

    test('an invalid header line does not hide a valid header below it', () {
      const text = '''
Désignation Qté Total
Désignation Qté Prix achat Total
Lait 10 90 900
''';
      final result = OcrTextUtils.parseInvoice(text);
      expect(result.rejectCode, isNull);
      expect(result.rows.single['unit_cost'], 90);
    });

    test('purchase and selling prices come out as separate fields', () {
      const text = '''
Désignation   Qté   Prix achat   Prix vente   Total HT
Sucre   25   80   100   2 000,00
''';
      final row = OcrTextUtils.parseInvoice(text).rows.single;
      expect(row['purchase_price'], 80);
      expect(row['unit_cost'], 80);
      expect(row['sale_price'], 100);
      expect(row['price_source'], 'purchase');
      expect(row['ocr_total_matches'], isTrue);
      expect(row['total_matches_sale_price'], isFalse);
      expect(row['warnings'], isEmpty);
    });

    test('a total equal to quantity × selling price raises the specific warning', () {
      const text = '''
Désignation   Qté   Prix achat   Prix vente   Total
Jus   6   120   180   1080
''';
      final row = OcrTextUtils.parseInvoice(text).rows.single;
      expect(row['unit_cost'], 120, reason: 'the cost is never replaced by the selling price');
      expect(row['ocr_total_matches'], isFalse);
      expect(row['total_matches_sale_price'], isTrue);
      expect(row['warnings'], ['total_mismatch', 'total_matches_sale_price']);
    });

    test('a plain mismatch (not explained by the selling price) only raises total_mismatch', () {
      const text = '''
Désignation   Qté   Prix achat   Prix vente   Total
Jus   6   120   180   999
''';
      final row = OcrTextUtils.parseInvoice(text).rows.single;
      expect(row['warnings'], ['total_mismatch']);
      expect(row['total_matches_sale_price'], isFalse);
    });
  });

  group('OcrTextUtils.parseLocalizedNumber', () {
    test('handles French, German, English, Arabic and fractional formats', () {
      expect(OcrTextUtils.parseLocalizedNumber('1 250,00'), 1250);
      expect(OcrTextUtils.parseLocalizedNumber('1.250,00'), 1250);
      expect(OcrTextUtils.parseLocalizedNumber('1,250.00'), 1250);
      expect(OcrTextUtils.parseLocalizedNumber('1.250'), 1250);
      expect(OcrTextUtils.parseLocalizedNumber('1,234,567'), 1234567);
      expect(OcrTextUtils.parseLocalizedNumber('12,5'), 12.5);
      expect(OcrTextUtils.parseLocalizedNumber('12.5'), 12.5);
      expect(OcrTextUtils.parseLocalizedNumber('0,125'), 0.125);
      expect(OcrTextUtils.parseLocalizedNumber('0.125'), 0.125);
      expect(OcrTextUtils.parseLocalizedNumber('١٢٣٫٥'), 123.5);
      expect(OcrTextUtils.parseLocalizedNumber('4 300 DA'), 4300);
      expect(OcrTextUtils.parseLocalizedNumber('-5'), -5);
    });

    test('returns null when there is no number', () {
      expect(OcrTextUtils.parseLocalizedNumber(''), isNull);
      expect(OcrTextUtils.parseLocalizedNumber('abc'), isNull);
    });
  });
}

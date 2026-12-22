import 'package:daftar_almahal/utils/invoice_columns.dart';
import 'package:daftar_almahal/utils/ocr_text_utils.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('garbled Arabic tax and total labels are summary lines', () {
    for (final line in ['الضريبية )%19( 3,514.50', 'الضربية (19%) 3,514.50', '3,514.50)%19( الضريبة', 'المجموع الفرعي 18,550.00', 'المجموع الكلي 22,064.50 دج']) {
      expect(InvoiceColumns.isSummaryLabel(line), isTrue, reason: line);
    }
  });

  test('real product names are not summary lines', () {
    expect(InvoiceColumns.isSummaryLabel('حليب بودرة 10 820.00 8,200.00'), isFalse);
    expect(InvoiceColumns.isSummaryLabel('زيت نباتي'), isFalse);
    expect(InvoiceColumns.isSummaryLabel('سكر'), isFalse);
  });

  test('tax line is never imported as an item', () {
    const text = '''
الصنف | الكمية | سعر الشراء | المجموع
حليب بودرة | 10 | 820.00 | 8,200.00
سكر | 20 | 280.00 | 5,600.00
المجموع الفرعي 18,550.00
الضريبية )%19( 3,514.50
المجموع الكلي 22,064.50
''';
    final rows = OcrTextUtils.parseInvoiceRows(text);
    expect(rows.map((r) => r['product_name']), ['حليب بودرة', 'سكر']);
  });
}

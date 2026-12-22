import 'package:daftar_almahal/utils/ocr_text_utils.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('OCR table rows from a PSM 6 style read', () {
    test('glued price and total are split', () {
      const text = '''
الصنف | الكمية | سعر الشراء | المجموع
سكر أبيض 1 كغ 2 140.00 280.00
زيت نباتي 4 1,400.00 5,600.00
''';
      final rows = OcrTextUtils.parseInvoiceRows(text);
      expect(rows, isNotEmpty);
      final oil = rows.firstWhere((r) => '${r['product_name']}'.contains('زيت'));
      expect(oil['quantity'], 4);
      expect(oil['unit_cost'], 1400);
    });

    test('stray underscores are removed from product names', () {
      const text = '''
الصنف | الكمية | سعر الشراء | المجموع
_ سكر أبيض 2 140.00 280.00
''';
      final rows = OcrTextUtils.parseInvoiceRows(text);
      expect(rows, isNotEmpty);
      expect('${rows.first['product_name']}'.contains('_'), isFalse);
    });
  });
}

import 'package:daftar_almahal/utils/ocr_text_utils.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // Text as Tesseract returns it for the bordered "رقم | الصنف | الكمية | سعر الشراء | الإجمالي" table.
  const text = '''
 التاريخ :            20/12/2025 لمورد : شركةالجزير
               رقم              |امئف الكمية سعر الشراءالإجمالي
 1 حليب طويل الأمد1 لتر     10 120.001,200.00
 2            سكر1كغ     20 100.002,000.00
 3 زيت المائدة 1       لتر     15 350.005,250.00
 5 معجون        طماطم     24     90.002,160.00
                                   ٠ 5ت المجموع الصافي15,410.00
 المبلغ المدفوع : 18,341.90            د.ج )19%( TVA2,931.90
 طريقة الدقع :         نقد | المجموع الكلي18,341.90
''';

  test('quantity, price and total are found by arithmetic, name keeps no digits of the row', () {
    final rows = OcrTextUtils.parseInvoiceRows(text);
    expect(rows.length, 4);
    final milk = rows[0];
    expect(milk['quantity'], 10);
    expect(milk['unit_cost'], 120);
    expect(milk['ocr_line_total'], 1200);
    expect(milk['product_name'], 'حليب طويل الأمد1 لتر');
    expect(rows[1]['quantity'], 20);
    expect(rows[1]['unit_cost'], 100);
    expect(rows[2]['quantity'], 15);
    expect(rows[2]['unit_cost'], 350);
    expect(rows[3]['quantity'], 24);
    expect(rows[3]['unit_cost'], 90);
  });

  test('total-first (right-to-left) order is understood too', () {
    const rtl = '''
الكمية | سعر الشراء | الإجمالي
1,200.00 120.00 10 حليب بودرة
2,000.00 100.00 20 سكر
''';
    final rows = OcrTextUtils.parseInvoiceRows(rtl);
    expect(rows.map((r) => r['quantity']), [10, 20]);
    expect(rows.map((r) => r['unit_cost']), [120, 100]);
  });
}

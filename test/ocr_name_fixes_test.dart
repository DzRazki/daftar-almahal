import 'package:daftar_almahal/utils/ocr_text_utils.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('garbled-name detection keeps short real names', () {
    expect(OcrTextUtils.isGarbledName('as 5 ji 4'), isTrue);
    expect(OcrTextUtils.isGarbledName('Eau'), isFalse);
    expect(OcrTextUtils.isGarbledName('Riz 5 kg'), isFalse);
    expect(OcrTextUtils.isGarbledName('أرز5 كغ'), isFalse);
  });

  test('an Arabic-only pass supplies the name of the garbled row', () {
    const first = '''
الصنف الكمية سعر الشراء الإجمالي
1 سكر 1 كغ 20 100.00 2,000.00
4 as 5 ji 10 480.00 4,800.00
''';
    const arabic = '''
الصنف الكمية سعر الشراء الإجمالي
1 سكر 1 كغ 20 100.00 2,000.00
4 أرز5 كغ 10 480.00 4,800.00
''';
    final fixes = OcrTextUtils.arabicNameFixes(first, arabic);
    expect(fixes.values.single, contains('أرز'));
  });
}

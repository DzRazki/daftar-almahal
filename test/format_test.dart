import 'package:flutter_test/flutter_test.dart';
import 'package:daftar_almahal/utils/format.dart';
import 'package:daftar_almahal/utils/ocr_text_utils.dart';

void main() {
  group('parseAmount', () {
    test('accepts positive decimal with comma separator', () {
      expect(parseAmount('125,50'), 125.5);
    });
    test('accepts positive whole amount with spaces', () {
      expect(parseAmount('1 250'), 1250);
    });
    test('rejects zero, negative and invalid values', () {
      expect(parseAmount('0'), isNull);
      expect(parseAmount('-12'), isNull);
      expect(parseAmount('abc'), isNull);
    });
  });

  group('OCR localized numbers', () {
    test('parses French and Arabic grouped amounts', () {
      expect(OcrTextUtils.parseLocalizedNumber('1 250,00'), 1250);
      expect(OcrTextUtils.parseLocalizedNumber('1.250,00'), 1250);
      expect(OcrTextUtils.parseLocalizedNumber('1,250.00'), 1250);
      expect(OcrTextUtils.parseLocalizedNumber('١٢٥٠,٥٠'), 1250.5);
    });

    test('normalizes Arabic and Persian digits and rejects invalid text', () {
      expect(OcrTextUtils.normalizeDigits('١٢٣٤۵'), '12345');
      expect(OcrTextUtils.parseLocalizedNumber('غير معروف'), isNull);
    });
  });
}

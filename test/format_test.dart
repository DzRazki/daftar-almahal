import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:daftar_almahal/services/app_locale.dart';
import 'package:daftar_almahal/utils/format.dart';
import 'package:daftar_almahal/utils/ocr_text_utils.dart';

void main() {
  group('localized currency formatting', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    test('uses the selected currency for Arabic, French and English', () async {
      await AppLocale.setLanguage('ar');
      expect(currencyLabel(), 'دج');
      expect(formatMoney(1250), endsWith('دج'));

      await AppLocale.setLanguage('fr');
      expect(currencyLabel(), 'DA');
      expect(formatMoney(1250), endsWith('DA'));
      expect(formatMoney(1250), isNot(contains('دج')));

      await AppLocale.setLanguage('en');
      expect(currencyLabel(), 'DZD');
      expect(formatMoney(1250), endsWith('DZD'));
      expect(formatMoney(1250), isNot(contains('دج')));
    });
  });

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

    test('parses invoice rows by detected quantity and unit-price columns', () {
      final rows = OcrTextUtils.parseInvoiceRows(
        'Désignation Qté P.U Montant\nJus Orange 2 150,00 300,00\nRiz 3 120,00 350,00',
      );
      expect(rows, hasLength(2));
      expect(rows[0]['product_name'], 'Jus Orange');
      expect(rows[0]['quantity'], 2);
      expect(rows[0]['unit_cost'], 150);
      expect(rows[0]['ocr_line_total'], 300);
      expect(rows[0]['ocr_total_matches'], isTrue);
      expect(rows[1]['ocr_total_matches'], isFalse);
    });

    test('parses Arabic invoice table headings', () {
      final rows = OcrTextUtils.parseInvoiceRows(
        'الصنف الكمية سعر الوحدة المبلغ\nعصير 2 150,00 300,00',
      );
      expect(rows, hasLength(1));
      expect(rows.single['quantity'], 2);
      expect(rows.single['unit_cost'], 150);
      expect(rows.single['ocr_total_matches'], isTrue);
    });

    test('keeps quantity separate from unit price and supports grouped unit prices', () {
      final rows = OcrTextUtils.parseInvoiceRows(
        'Désignation Qté P.U Montant\nEau 2 150,00 300,00\nHuile 3 1 250,00 3 750,00',
      );
      expect(rows, hasLength(2));
      expect(rows[0]['quantity'], 2);
      expect(rows[0]['unit_cost'], 150);
      expect(rows[0]['ocr_total_matches'], isTrue);
      expect(rows[1]['quantity'], 3);
      expect(rows[1]['unit_cost'], 1250);
      expect(rows[1]['ocr_line_total'], 3750);
      expect(rows[1]['ocr_total_matches'], isTrue);
    });

    test('normalizes Arabic and Persian digits and rejects invalid text', () {
      expect(OcrTextUtils.normalizeDigits('١٢٣٤۵'), '12345');
      expect(OcrTextUtils.parseLocalizedNumber('غير معروف'), isNull);
    });
  });
}

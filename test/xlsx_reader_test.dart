import 'dart:io';
import 'dart:typed_data';

import 'package:daftar_almahal/utils/xlsx_reader.dart';
import 'package:flutter_test/flutter_test.dart';

Uint8List fixture(String name) => File('test/fixtures/xlsx/$name').readAsBytesSync();

void main() {
  group('XlsxReader on valid workbooks', () {
    test('reads openpyxl files whose formulas have NO cached values (the old crash)', () {
      final workbook = XlsxReader.read(fixture('formulas_no_cache.xlsx'));
      expect(workbook.sheets, hasLength(1));
      final sheet = workbook.sheets.single;
      expect(sheet.name, 'Facture');

      // Row 5 (index 4): Lait longue durée | 10 | 90 | 110 | =B5*C5
      final milk = sheet.rows[4];
      expect(milk[0].text, 'Lait longue durée');
      expect(milk[1].number, 10);
      expect(milk[4].hasFormula, isTrue);
      expect(milk[4].number, 900, reason: 'B5*C5 is evaluated because no result is stored');

      // A formula whose operand is another number: =D7*0.8 with D7 = 100.
      expect(sheet.rows[6][2].number, closeTo(80, 1e-9));
    });

    test('counts formulas it cannot evaluate instead of failing', () {
      final sheet = XlsxReader.read(fixture('formulas_no_cache.xlsx')).sheets.single;
      // Only =SUM(E5:E9) is beyond the supported single-operation formulas.
      expect(sheet.unresolvedFormulas, 1);
      expect(sheet.rows.last.last.isEmpty, isTrue);
      expect(sheet.rows.last.last.hasFormula, isTrue);
    });

    test('keeps Arabic, accented and multi-sheet content', () {
      final workbook = XlsxReader.read(fixture('multilang_sheets.xlsx'));
      expect(workbook.sheets.map((s) => s.name), ['FR', 'EN', 'AR', 'Notes']);
      expect(workbook.sheets[2].rows.first.map((c) => c.text),
          ['اسم الصنف', 'الكمية', 'سعر الشراء', 'سعر البيع', 'الإجمالي']);
      expect(workbook.sheets[0].rows[1][0].text, 'Café moulu');
    });

    test('reads inline strings, single-quoted attributes and XML entities', () {
      final sheet = XlsxReader.read(fixture('inline_strings_single_quotes.xlsx')).sheets.single;
      expect(sheet.name, 'Facture & Co');
      expect(sheet.rows[1][0].text, 'Thé vert', reason: 'rich-text runs are concatenated');
      expect(sheet.rows[2][0].text, 'Menthe & miel');
      // A stored result wins over re-evaluating the formula.
      expect(sheet.rows[1][2].number, 8.5);
      // A self-closing empty cell stays empty.
      expect(sheet.rows[2][2].isEmpty, isTrue);
    });

    test('numbers stay numbers and text stays text (no locale guessing in the reader)', () {
      final sheet = XlsxReader.read(fixture('localized_numbers.xlsx')).sheets.single;
      expect(sheet.rows[1][2].number, isNull);
      expect(sheet.rows[1][2].text, '1 250,00');
      expect(sheet.rows[5][1].number, 0.125);
    });
  });

  group('XlsxReader on invalid input', () {
    test('plain text is not a workbook', () {
      expect(() => XlsxReader.read(fixture('not_a_zip.xlsx')),
          throwsA(isA<XlsxFormatException>()));
    });

    test('the legacy .xls signature gets a specific message', () {
      expect(
        () => XlsxReader.read(fixture('old_xls_header.xlsx')),
        throwsA(isA<XlsxFormatException>().having((e) => e.message, 'message', contains('.xls'))),
      );
    });

    test('a zip without xl/workbook.xml is rejected', () {
      expect(
        () => XlsxReader.read(fixture('zip_without_workbook.xlsx')),
        throwsA(isA<XlsxFormatException>().having((e) => e.message, 'message', contains('workbook'))),
      );
    });

    test('a truncated file is rejected cleanly', () {
      expect(() => XlsxReader.read(fixture('truncated.xlsx')),
          throwsA(isA<XlsxFormatException>()));
    });

    test('empty and tiny inputs are rejected', () {
      expect(() => XlsxReader.read(Uint8List(0)), throwsA(isA<XlsxFormatException>()));
      expect(() => XlsxReader.read(Uint8List.fromList([1, 2, 3])), throwsA(isA<XlsxFormatException>()));
    });
  });
}

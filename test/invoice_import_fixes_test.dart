import 'dart:typed_data';

import 'package:daftar_almahal/utils/invoice_columns.dart';
import 'package:daftar_almahal/utils/invoice_sheet_parser.dart';
import 'package:daftar_almahal/utils/ocr_image_prep.dart';
import 'package:daftar_almahal/utils/ocr_text_utils.dart';
import 'package:daftar_almahal/utils/xlsx_reader.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

XlsxSheet sheetOf(List<List<Object?>> rows) => XlsxSheet(
      name: 'Feuil1',
      hidden: false,
      rows: [
        for (final row in rows)
          [
            for (final v in row)
              v is num ? XlsxCell(text: '$v', number: v.toDouble()) : XlsxCell(text: '${v ?? ''}'),
          ],
      ],
    );

void main() {
  group('Header classification', () {
    test('code / reference columns are never taken as the product name', () {
      expect(InvoiceColumns.classifyCell('Code article'), isNull);
      expect(InvoiceColumns.classifyCell('Réf. produit'), isNull);
      expect(InvoiceColumns.classifyCell('Désignation'), InvoiceColumn.name);
      expect(InvoiceColumns.classifyCell('Article'), InvoiceColumn.name);
    });

    test('an Excel sheet with a "Code article" column reads names from the designation column', () {
      final sheet = sheetOf([
        ['Code article', 'Désignation', 'Qté', 'Prix achat'],
        ['A001', 'Lait', 10, 90],
        ['A002', 'Huile 5L', 4, 1250],
      ]);
      final invoice = InvoiceSheetParser.parse(sheet, fallbackSupplier: 'S').invoice!;
      expect(invoice.items.map((i) => i.name), ['Lait', 'Huile 5L']);
      expect(invoice.items.map((i) => i.unitCost), [90, 1250]);
    });

    test('extra quantity / price header spellings are recognised', () {
      expect(InvoiceColumns.classifyCell('Nb'), InvoiceColumn.quantity);
      expect(InvoiceColumns.classifyCell('PUHT'), InvoiceColumn.unitPrice);
      expect(InvoiceColumns.classifyCell('PAHT'), InvoiceColumn.purchasePrice);
    });
  });

  group('Summary lines versus product names', () {
    test('real totals are still skipped', () {
      for (final text in [
        'Total HT',
        'Sous-total',
        'Sous-total HT 7 000,00',
        'Grand total TTC',
        'Net à payer',
        'Total: 4 300 DA',
        'TOTAL',
        'Totaux',
        'TVA 19%',
        'Remise 5%',
        'المجموع',
      ]) {
        expect(InvoiceColumns.isSummaryLabel(text), isTrue, reason: text);
      }
    });

    test('products that merely start with a summary word are kept', () {
      for (final text in [
        'Total Quartz 5W30',
        'Sous-vêtement homme',
        'Grand-mère pâtes',
        'Net Zero lessive',
      ]) {
        expect(InvoiceColumns.isSummaryLabel(text), isFalse, reason: text);
      }
    });

    test('an OCR invoice keeps a product called "Total Quartz"', () {
      const text = '''
Désignation   Qté   Prix achat   Total
Total Quartz 5W30   4   2 500,00   10 000,00
Total HT   10 000,00
''';
      final rows = OcrTextUtils.parseInvoiceRows(text);
      expect(rows, hasLength(1));
      expect(rows.single['product_name'], 'Total Quartz 5W30');
      expect(rows.single['unit_cost'], 2500);
    });
  });

  group('OCR row numbers and blank tax cells', () {
    test('a numbered table without separators loses only its own row numbers', () {
      const text = '''
N°  Désignation  Qté  Prix achat  Total
1 Eau minérale 1,5L   6   25   150
2 Pack 12 yaourts   3   180,50   541,50
3 7 Up canette   24   50   1200
''';
      final rows = OcrTextUtils.parseInvoiceRows(text);
      expect(rows.map((r) => r['product_name']),
          ['Eau minérale 1,5L', 'Pack 12 yaourts', '7 Up canette']);
      expect(rows.map((r) => r['quantity']), [6, 3, 24]);
    });

    test('an unnumbered table keeps a leading digit that belongs to the name', () {
      const text = '''
Désignation  Qté  Prix achat  Total
1 Kg sucre cristallisé   5   130   650
7 Up canette   24   50   1200
''';
      final rows = OcrTextUtils.parseInvoiceRows(text);
      expect(rows.map((r) => r['product_name']), ['1 Kg sucre cristallisé', '7 Up canette']);
    });

    test('a blank TVA cell drops the TVA column, not the line total', () {
      const text = '''
Désignation  Qté  P.U  TVA  Total
Lait   10   90   900
''';
      final row = OcrTextUtils.parseInvoiceRows(text).single;
      expect(row['quantity'], 10);
      expect(row['unit_cost'], 90);
      expect(row['ocr_line_total'], 900);
      expect(row['ocr_total_matches'], isTrue);
    });
  });

  group('OcrImagePrep', () {
    test('returns null for bytes that are not an image', () {
      expect(OcrImagePrep.prepareBytes(Uint8List.fromList([1, 2, 3, 4])), isNull);
    });

    test('enlarges a small photo and converts it to grayscale', () {
      final source = img.Image(width: 400, height: 200);
      img.fill(source, color: img.ColorRgb8(200, 30, 30));
      final out = OcrImagePrep.prepareBytes(Uint8List.fromList(img.encodePng(source)))!;
      final decoded = img.decodePng(out)!;
      expect(decoded.width, 2000);
      expect(decoded.height, 1000);
      if (decoded.numChannels >= 3) {
        final pixel = decoded.getPixel(10, 10);
        expect(pixel.r, pixel.g);
        expect(pixel.g, pixel.b);
      }
    });

    test('applies the EXIF rotation of a sideways phone photo', () {
      final source = img.Image(width: 1600, height: 800);
      img.fill(source, color: img.ColorRgb8(255, 255, 255));
      source.exif.imageIfd.orientation = 6; // rotate 90° clockwise
      final out = OcrImagePrep.prepareBytes(Uint8List.fromList(img.encodeJpg(source)))!;
      final decoded = img.decodePng(out)!;
      expect(decoded.height, greaterThan(decoded.width), reason: 'upright after rotation');
      expect(decoded.height, 2000);
      expect(decoded.width, 1000);
    });
  });
}

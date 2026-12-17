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
}

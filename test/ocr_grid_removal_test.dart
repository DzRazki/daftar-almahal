import 'dart:typed_data';

import 'package:daftar_almahal/utils/ocr_image_prep.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const w = 400;
  const h = 300;

  Uint8List page() => Uint8List(w * h)..fillRange(0, w * h, 235);

  test('long thin table lines are erased, small text-like marks stay', () {
    final lum = page();
    // horizontal line, vertical line, and a short "letter" stroke
    for (var x = 20; x < 380; x++) { lum[100 * w + x] = 20; lum[101 * w + x] = 20; }
    for (var y = 20; y < 280; y++) { lum[y * w + 200] = 20; lum[y * w + 201] = 20; }
    for (var y = 150; y < 160; y++) { lum[y * w + 300] = 20; }
    final out = OcrImagePrep.removeGridLines(lum, w, h);
    expect(out[100 * w + 100], 255);
    expect(out[150 * w + 200], 255);
    expect(out[155 * w + 300], 0);
  });

  test('a thick dark header band is kept (it is not a line)', () {
    final lum = page();
    for (var y = 40; y < 70; y++) {
      for (var x = 20; x < 380; x++) { lum[y * w + x] = 30; }
    }
    final out = OcrImagePrep.removeGridLines(lum, w, h);
    expect(out[55 * w + 100], 0);
  });
}

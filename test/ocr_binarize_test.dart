import 'dart:typed_data';

import 'package:daftar_almahal/utils/ocr_image_prep.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

void main() {
  test('Otsu threshold separates dark ink from light paper', () {
    final histogram = List<int>.filled(256, 0)
      ..[30] = 100
      ..[220] = 900;
    final t = OcrImagePrep.otsuThreshold(histogram);
    expect(t, inInclusiveRange(30, 219));
  });

  test('binarizeBytes outputs only black and white pixels', () {
    final image = img.Image(width: 20, height: 20);
    for (final p in image) {
      final dark = p.x < 10;
      p.r = dark ? 40 : 230;
      p.g = dark ? 40 : 230;
      p.b = dark ? 40 : 230;
    }
    final out = OcrImagePrep.binarizeBytes(Uint8List.fromList(img.encodePng(image)))!;
    final decoded = img.decodePng(out)!;
    for (final p in decoded) {
      expect(p.r == 0 || p.r == 255, isTrue);
    }
    expect(decoded.getPixel(2, 2).r, 0);
    expect(decoded.getPixel(18, 2).r, 255);
  });
}

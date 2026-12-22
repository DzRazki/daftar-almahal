import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';

/// Prepares a camera / gallery photo of an invoice for Tesseract.
///
/// Why: phone photos are usually stored sideways with an EXIF rotation flag
/// that Tesseract ignores (so the text is read rotated and comes out as
/// garbage), are 12+ megapixels, and are in colour. Reading the raw file makes
/// table rows unreliable. This fixes the orientation, scales the picture to a
/// size Tesseract reads well and converts it to grayscale.
class OcrImagePrep {
  OcrImagePrep._();

  /// Photos whose longer side is below this are enlarged (small text).
  static const int minLongSide = 2000;

  /// Photos whose longer side is above this are reduced (memory and speed).
  static const int maxLongSide = 3200;

  /// Returns the path of a prepared PNG, or [sourcePath] when the image cannot
  /// be decoded (the caller then reads the original, as before).
  static Future<String> prepare(String sourcePath, {String name = 'invoice_ocr_prepared'}) async {
    try {
      final bytes = await File(sourcePath).readAsBytes();
      final prepared = await compute(prepareBytes, bytes);
      if (prepared == null) return sourcePath;
      final directory = await getTemporaryDirectory();
      final path = '${directory.path}/$name.png';
      await File(path).writeAsBytes(prepared, flush: true);
      return path;
    } catch (_) {
      return sourcePath;
    }
  }

  /// Pure, isolate-safe part: bytes in, PNG bytes out (null if undecodable).
  static Uint8List? prepareBytes(Uint8List bytes) {
    var image = img.decodeImage(bytes);
    if (image == null) return null;
    image = img.bakeOrientation(image);

    final longSide = math.max(image.width, image.height);
    final portrait = image.height >= image.width;
    if (longSide < minLongSide) {
      image = portrait
          ? img.copyResize(image, height: minLongSide, interpolation: img.Interpolation.cubic)
          : img.copyResize(image, width: minLongSide, interpolation: img.Interpolation.cubic);
    } else if (longSide > maxLongSide) {
      image = portrait
          ? img.copyResize(image, height: maxLongSide, interpolation: img.Interpolation.average)
          : img.copyResize(image, width: maxLongSide, interpolation: img.Interpolation.average);
    }
    image = img.grayscale(image);
    return Uint8List.fromList(img.encodePng(image));
  }
}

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

  /// Black-and-white version for a second OCR attempt: pale text, shaded table
  /// rows and photo shadows often vanish in plain grayscale but survive a hard
  /// threshold. Returns [sourcePath] when the image cannot be decoded.
  static Future<String> prepareBinarized(String sourcePath) async {
    try {
      final bytes = await File(sourcePath).readAsBytes();
      final prepared = await compute(binarizeBytes, bytes);
      if (prepared == null) return sourcePath;
      final directory = await getTemporaryDirectory();
      final path = '${directory.path}/invoice_ocr_binary.png';
      await File(path).writeAsBytes(prepared, flush: true);
      return path;
    } catch (_) {
      return sourcePath;
    }
  }

  /// Pure, isolate-safe: PNG/JPEG bytes in, thresholded PNG bytes out.
  static Uint8List? binarizeBytes(Uint8List bytes) {
    final image = img.decodeImage(bytes);
    if (image == null) return null;
    final gray = img.grayscale(image);
    final histogram = List<int>.filled(256, 0);
    for (final pixel in gray) {
      histogram[pixel.r.toInt().clamp(0, 255)]++;
    }
    final threshold = otsuThreshold(histogram);
    for (final pixel in gray) {
      final value = pixel.r > threshold ? 255 : 0;
      pixel.r = value;
      pixel.g = value;
      pixel.b = value;
    }
    return Uint8List.fromList(img.encodePng(gray));
  }

  /// Otsu's method: the gray level that best separates ink from paper.
  static int otsuThreshold(List<int> histogram) {
    final total = histogram.fold<int>(0, (a, b) => a + b);
    if (total == 0) return 128;
    var sumAll = 0.0;
    for (var i = 0; i < 256; i++) { sumAll += i * histogram[i]; }
    var sumBackground = 0.0;
    var weightBackground = 0;
    var best = 128;
    var bestVariance = -1.0;
    for (var t = 0; t < 256; t++) {
      weightBackground += histogram[t];
      if (weightBackground == 0) continue;
      final weightForeground = total - weightBackground;
      if (weightForeground == 0) break;
      sumBackground += t * histogram[t];
      final meanBackground = sumBackground / weightBackground;
      final meanForeground = (sumAll - sumBackground) / weightForeground;
      final variance = weightBackground.toDouble() * weightForeground *
          (meanBackground - meanForeground) * (meanBackground - meanForeground);
      if (variance > bestVariance) {
        bestVariance = variance;
        best = t;
      }
    }
    return best;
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

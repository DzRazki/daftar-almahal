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

  /// Black-and-white version with the table grid (long thin horizontal and
  /// vertical lines) erased. Tesseract treats a bordered table body as a
  /// drawing and silently skips its rows; without the borders every row is
  /// read as ordinary text. Returns [sourcePath] when the image can't be read.
  static Future<String> prepareWithoutGrid(String sourcePath) async {
    try {
      final bytes = await File(sourcePath).readAsBytes();
      final prepared = await compute(removeGridBytes, bytes);
      if (prepared == null) return sourcePath;
      final directory = await getTemporaryDirectory();
      final path = '${directory.path}/invoice_ocr_nogrid.png';
      await File(path).writeAsBytes(prepared, flush: true);
      return path;
    } catch (_) {
      return sourcePath;
    }
  }

  /// Pure, isolate-safe: image bytes in, grid-free black/white PNG bytes out.
  static Uint8List? removeGridBytes(Uint8List bytes) {
    final decoded = img.decodeImage(bytes);
    if (decoded == null) return null;
    final gray = img.grayscale(decoded);
    final width = gray.width;
    final height = gray.height;
    final channels = gray.numChannels;
    final raw = gray.getBytes();
    final luminance = Uint8List(width * height);
    for (var i = 0; i < luminance.length; i++) {
      luminance[i] = raw[i * channels];
    }
    final cleaned = removeGridLines(luminance, width, height);
    final result = img.Image.fromBytes(
      width: width,
      height: height,
      bytes: cleaned.buffer,
      numChannels: 1,
    );
    return Uint8List.fromList(img.encodePng(result));
  }

  /// Thresholds [luminance] (one byte per pixel) and erases long thin lines.
  /// Returns 0 (ink) / 255 (paper) per pixel. A filled dark band, such as a
  /// coloured table header, is kept because it is thick, not a line.
  static Uint8List removeGridLines(Uint8List luminance, int width, int height) {
    final histogram = List<int>.filled(256, 0);
    for (final v in luminance) {
      histogram[v]++;
    }
    final threshold = otsuThreshold(histogram);
    final ink = Uint8List(width * height);
    for (var i = 0; i < ink.length; i++) {
      ink[i] = luminance[i] <= threshold ? 1 : 0;
    }
    final erase = Uint8List(width * height);
    final minHorizontal = width ~/ 20 < 20 ? 20 : width ~/ 20;
    final minVertical = height ~/ 25 < 20 ? 20 : height ~/ 25;
    final offset = (width ~/ 300) < 5 ? 5 : width ~/ 300;

    bool paper(int x, int y) =>
        x < 0 || y < 0 || x >= width || y >= height || ink[y * width + x] == 0;

    // Horizontal lines: a long ink run with paper above and below it.
    for (var y = 0; y < height; y++) {
      var x = 0;
      while (x < width) {
        if (ink[y * width + x] == 0) {
          x++;
          continue;
        }
        final start = x;
        var end = x;
        var gap = 0;
        while (x < width) {
          if (ink[y * width + x] == 1) {
            end = x;
            gap = 0;
          } else if (++gap > 2) {
            break;
          }
          x++;
        }
        if (end - start + 1 >= minHorizontal) {
          var clear = 0;
          for (final f in const [0.25, 0.5, 0.75]) {
            final sx = start + ((end - start) * f).round();
            if (paper(sx, y - offset) && paper(sx, y + offset)) clear++;
          }
          if (clear >= 2) {
            for (var i = start; i <= end; i++) {
              erase[y * width + i] = 1;
            }
          }
        }
      }
    }

    // Vertical lines: a long ink run with paper to the left and right.
    for (var x = 0; x < width; x++) {
      var y = 0;
      while (y < height) {
        if (ink[y * width + x] == 0) {
          y++;
          continue;
        }
        final start = y;
        var end = y;
        var gap = 0;
        while (y < height) {
          if (ink[y * width + x] == 1) {
            end = y;
            gap = 0;
          } else if (++gap > 2) {
            break;
          }
          y++;
        }
        if (end - start + 1 >= minVertical) {
          var clear = 0;
          for (final f in const [0.25, 0.5, 0.75]) {
            final sy = start + ((end - start) * f).round();
            if (paper(x - offset, sy) && paper(x + offset, sy)) clear++;
          }
          if (clear >= 2) {
            for (var i = start; i <= end; i++) {
              erase[i * width + x] = 1;
            }
          }
        }
      }
    }

    final out = Uint8List(width * height);
    for (var i = 0; i < out.length; i++) {
      out[i] = ink[i] == 1 ? 0 : 255;
    }
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        if (erase[y * width + x] == 0) continue;
        for (var dy = -1; dy <= 1; dy++) {
          for (var dx = -1; dx <= 1; dx++) {
            final nx = x + dx;
            final ny = y + dy;
            if (nx >= 0 && ny >= 0 && nx < width && ny < height) {
              out[ny * width + nx] = 255;
            }
          }
        }
      }
    }
    return out;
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

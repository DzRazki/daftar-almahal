/// Shared normalization helpers for Arabic/French invoice and profile OCR.
class OcrTextUtils {
  static String normalizeDigits(String value) {
    const arabic = '٠١٢٣٤٥٦٧٨٩';
    const persian = '۰۱۲۳۴۵۶۷۸۹';
    var result = value;
    for (var i = 0; i < 10; i++) {
      result = result.replaceAll(arabic[i], '$i').replaceAll(persian[i], '$i');
    }
    return result;
  }

  static String normalizeArabic(String value) => normalizeDigits(value)
      .replaceAll('أ', 'ا')
      .replaceAll('إ', 'ا')
      .replaceAll('آ', 'ا')
      .replaceAll('ى', 'ي');

  /// Parses common Algerian/French formats such as 1250,50, 1 250,00,
  /// 1.250,00 and 1,250.00 without treating a thousands separator as decimal.
  static double? parseLocalizedNumber(String value) {
    var text = normalizeDigits(value).toLowerCase()
        .replaceAll('٫', ',')
        .replaceAll('٬', '')
        .replaceAll('\u00A0', '')
        .replaceAll(RegExp(r'[\s\u202F]'), '')
        .replaceAll(RegExp(r'(dzd|da|دج)'), '')
        .replaceAll(RegExp(r'[^0-9, .+\-]'), '');
    text = text.replaceAll(' ', '');
    if (text.isEmpty) return null;

    final comma = text.lastIndexOf(',');
    final dot = text.lastIndexOf('.');
    if (comma >= 0 && dot >= 0) {
      if (comma > dot) {
        text = text.replaceAll('.', '').replaceAll(',', '.');
      } else {
        text = text.replaceAll(',', '');
      }
    } else if (comma >= 0) {
      final decimals = text.length - comma - 1;
      text = decimals == 1 || decimals == 2
          ? text.replaceAll(',', '.')
          : text.replaceAll(',', '');
    } else if (dot >= 0) {
      final decimals = text.length - dot - 1;
      if (decimals == 3 && RegExp(r'^\d{1,3}(?:\.\d{3})+$').hasMatch(text)) {
        text = text.replaceAll('.', '');
      }
    }
    final parsed = double.tryParse(text);
    return parsed != null && parsed.isFinite ? parsed : null;
  }
}

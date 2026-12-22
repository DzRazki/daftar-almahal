import 'ocr_text_utils.dart';

/// Date helpers shared by the Excel and the photo (OCR) invoice import.
/// Algerian invoices are day-first: 20/12/2025 is 20 December.

DateTime? _validDate(int year, int month, int day) {
  if (year < 1990 || year > 2100) return null;
  final date = DateTime(year, month, day);
  return date.year == year && date.month == month && date.day == day ? date : null;
}

/// Reads the first date in [raw]: yyyy-mm-dd, yyyy/mm/dd, dd/mm/yyyy,
/// dd-mm-yyyy or dd.mm.yyyy (Arabic-Indic digits accepted). Null if none.
DateTime? parseInvoiceDateText(String raw) {
  final text = OcrTextUtils.normalizeDigits(raw);
  final iso = RegExp(r'(?<!\d)(\d{4})[-/.](\d{1,2})[-/.](\d{1,2})(?!\d)').firstMatch(text);
  if (iso != null) {
    return _validDate(int.parse(iso.group(1)!), int.parse(iso.group(2)!), int.parse(iso.group(3)!));
  }
  final dmy = RegExp(r'(?<!\d)(\d{1,2})[-/.](\d{1,2})[-/.](\d{4})(?!\d)').firstMatch(text);
  if (dmy != null) {
    return _validDate(int.parse(dmy.group(3)!), int.parse(dmy.group(2)!), int.parse(dmy.group(1)!));
  }
  return null;
}

/// Finds the invoice date in OCR text. A labelled date wins ("Date", "Date
/// facture", "التاريخ", and the truncated "التار" that OCR often produces);
/// otherwise the first date in the text is used. The user can still edit it.
DateTime? findInvoiceDateInText(String raw) {
  final text = OcrTextUtils.normalizeDigits(raw);
  final labelled = RegExp(
    r'(?:date\s*(?:de\s*)?facture|invoice\s*date|تاريخ\s*الفاتورة|التار\S*|تاريخ|date)\s*[:：\-\s]*'
    r'(\d{4}[-/.]\d{1,2}[-/.]\d{1,2}|\d{1,2}[-/.]\d{1,2}[-/.]\d{4})',
    caseSensitive: false,
  ).firstMatch(text);
  if (labelled != null) {
    final date = parseInvoiceDateText(labelled.group(1)!);
    if (date != null) return date;
  }
  return parseInvoiceDateText(text);
}

/// Excel stores dates as day counts since 1899-12-30. Null outside a sane range.
DateTime? excelSerialToDate(double serial) {
  if (!serial.isFinite || serial < 20000 || serial > 80000) return null;
  final utc = DateTime.utc(1899, 12, 30).add(Duration(days: serial.floor()));
  return DateTime(utc.year, utc.month, utc.day);
}

/// yyyy-mm-dd, the format the purchase form expects.
String formatIsoDate(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

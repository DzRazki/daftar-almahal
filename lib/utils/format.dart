import 'package:intl/intl.dart';

final NumberFormat _moneyFormat = NumberFormat('#,##0.00', 'fr_FR');
final DateFormat _dateFormat = DateFormat('yyyy/MM/dd – HH:mm', 'fr');

final NumberFormat _wholeFormat = NumberFormat('#,##0', 'en');

String formatMoney(num value) => '${_moneyFormat.format(value)} دج';

/// Compact dashboard amount, e.g. 125,750 (no decimals).
String formatDashMoney(num value) => _wholeFormat.format(value.round());

String formatDate(DateTime value) => _dateFormat.format(value);

String formatInvoiceDate(DateTime value) =>
    DateFormat('dd-MM-yyyy   HH:mm', 'fr').format(value);

String formatShortDate(DateTime value) =>
    DateFormat('yyyy/MM/dd', 'fr').format(value);

double? parseAmount(String value) {
  final normalized = value
      .trim()
      .replaceAll(' ', '')
      .replaceAll(',', '.')
      .replaceAll('٫', '.');
  final amount = double.tryParse(normalized);
  if (amount == null || !amount.isFinite || amount <= 0) return null;
  return amount;
}

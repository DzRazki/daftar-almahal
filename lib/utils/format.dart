import 'package:intl/intl.dart';

final NumberFormat _moneyFormat = NumberFormat('#,##0.00', 'fr_FR');
final DateFormat _dateFormat = DateFormat('yyyy/MM/dd – HH:mm', 'fr');

String formatMoney(num value) => '${_moneyFormat.format(value)} دج';

String formatDate(DateTime value) => _dateFormat.format(value);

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

import 'package:intl/intl.dart';
import '../services/app_locale.dart';

final DateFormat _dateFormat = DateFormat('yyyy/MM/dd – HH:mm', 'fr');

String _numberLocale() {
  switch (AppLocale.language.value) {
    case 'ar': return 'ar_DZ';
    case 'en': return 'en_US';
    case 'fr': return 'fr_FR';
    default: return 'fr_FR';
  }
}

String _currencyLabel() {
  switch (AppLocale.language.value) {
    case 'fr': return 'DA';
    case 'en': return 'DZD';
    default: return 'دج';
  }
}

String currencyLabel() => _currencyLabel();

String formatMoney(num value) =>
    '${NumberFormat('#,##0.00', _numberLocale()).format(value)} ${_currencyLabel()}';

/// Compact dashboard amount, e.g. 125,750 (no decimals).
String formatDashMoney(num value) =>
    NumberFormat('#,##0', _numberLocale()).format(value.round());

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

/// Money formatted for a printed document in [lang] ('ar' | 'fr' | 'en'),
/// independent from the current app language.
String formatMoneyFor(num value, String lang) {
  final locale = lang == 'fr' ? 'fr_FR' : lang == 'en' ? 'en_US' : 'ar_DZ';
  final label = lang == 'fr' ? 'DA' : lang == 'en' ? 'DZD' : 'دج';
  return '${NumberFormat('#,##0.00', locale).format(value)} $label';
}

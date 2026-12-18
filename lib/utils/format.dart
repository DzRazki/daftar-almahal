import 'dart:ui' as ui;
import 'package:intl/intl.dart';
import '../services/app_locale.dart';

String _effectiveLanguage() {
  final selected = AppLocale.language.value;
  if (selected != 'system') return selected;
  final device = ui.PlatformDispatcher.instance.locale.languageCode;
  return const {'ar', 'fr', 'en'}.contains(device) ? device : 'ar';
}

String _numberLocale() {
  switch (_effectiveLanguage()) {
    case 'ar': return 'ar_DZ';
    case 'en': return 'en_US';
    case 'fr': return 'fr_FR';
    default: return 'ar_DZ';
  }
}

String _currencyLabel() {
  switch (_effectiveLanguage()) {
    case 'fr': return 'DA';
    case 'en': return 'DZD';
    default: return 'دج';
  }
}

String currencyLabel() => _currencyLabel();

/// Locale used consistently by app amounts and generated reports.
String numberLocale() => _numberLocale();

String formatMoney(num value) =>
    '${NumberFormat('#,##0.00', _numberLocale()).format(value)} ${_currencyLabel()}';

/// Compact dashboard amount, e.g. 125,750 (no decimals).
String formatDashMoney(num value) =>
    NumberFormat('#,##0', _numberLocale()).format(value.round());

String formatDate(DateTime value) =>
    DateFormat('yyyy/MM/dd – HH:mm', _numberLocale()).format(value);

String formatInvoiceDate(DateTime value) =>
    DateFormat('dd-MM-yyyy   HH:mm', _numberLocale()).format(value);

String formatShortDate(DateTime value) =>
    DateFormat('yyyy/MM/dd', _numberLocale()).format(value);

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

import 'dart:convert';
import 'dart:io';
import 'package:flutter/services.dart';
import 'package:flutter_native_html_to_pdf/flutter_native_html_to_pdf.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';

import '../db/app_database.dart';
import 'document_i18n.dart';
import 'pdf_arabic_font.dart';

class InvoiceHtmlPdfService {
  static final HtmlToPdfConverter _converter = HtmlToPdfConverter();

  static String _date(Object? value) {
    final parsed = DateTime.tryParse(value?.toString() ?? '');
    return parsed == null ? '—' : DateFormat('dd-MM-yyyy   HH:mm').format(parsed);
  }

  static String _safeJson(Object value) => jsonEncode(value)
      .replaceAll('<', r'\u003C')
      .replaceAll('>', r'\u003E')
      .replaceAll('&', r'\u0026')
      .replaceAll('\u2028', r'\u2028')
      .replaceAll('\u2029', r'\u2029');

  static Future<Map<String, Object?>> _store([Object? snapshot]) async {
    if (snapshot is String && snapshot.isNotEmpty) {
      try {
        final decoded = jsonDecode(snapshot);
        if (decoded is Map && decoded.isNotEmpty) return Map<String, Object?>.from(decoded);
      } catch (_) {}
    }
    return AppDatabase.instance.getStoreProfile();
  }

  static Future<String> _template(String asset, String function, Map<String, Object?> data, String lang) async {
    var html = await rootBundle.loadString(asset);
    html = html.replaceFirst(
      RegExp(r'if \(location\.search\.indexOf\("app=1"\) === -1\) render\w+\(SAMPLE\);'),
      'if (false) render${function == 'renderInvoice' ? 'Invoice' : 'Receipt'}(SAMPLE);',
    );
    final script = '<script>$function(${_safeJson(data)});</script>';
    html = html.replaceFirst('</body>', '$script</body>');
    html = await DocumentI18n.apply(html, lang);
    return PdfArabicFont.embed(html);
  }

  static Future<File> _convert({
    required String html,
    required String name,
    bool thermal = false,
    int widthMm = 80,
    int itemCount = 0,
  }) async {
    final directory = await getTemporaryDirectory();
    final pageSize = thermal
        ? PdfPageSize.custom(
            width: widthMm * 72 / 25.4,
            height: (125 + itemCount * 14) * 72 / 25.4,
            name: 'Thermal $widthMm mm',
          )
        : PdfPageSize.a4;
    return _converter.convertHtmlToPdf(
      html: html,
      targetDirectory: directory.path,
      targetName: name,
      pageSize: pageSize,
    );
  }

  static Future<File> saleA4(int saleId, {String lang = 'ar'}) async {
    final sales = await AppDatabase.instance.getSales();
    final matches = sales.where((row) => row['id'] == saleId);
    if (matches.isEmpty) throw StateError('فاتورة البيع غير موجودة');
    final sale = matches.first;
    final items = await AppDatabase.instance.getSaleItems(saleId);
    final total = (sale['total'] as num).toDouble();
    final ht = total;
    const tvaRate = 0.0;
    const tvaAmount = 0.0;
    final paid = (sale['paid'] as num).toDouble();
    final remaining = (total - paid).clamp(0.0, double.infinity);
    final store = await _store(sale['store_profile_json']);
    final data = <String, Object?>{
      'store': store,
      'invoice': {
        'number': saleId.toString(),
        'date': _date(sale['created_at']),
        'paymentMethod': remaining <= 0.000001 ? 'نقداً - مخلصة' : 'بيع بالدين / دفع جزئي',
        'title': 'فاتورة بيع',
      },
      'client': {
        'label': 'الفاتورة موجهة إلى (الزبون):',
        'name': sale['customer_name']?.toString() ?? 'زبون نقدي',
      },
      'items': [
        for (final item in items)
          {
            'name': item['product_name']?.toString() ?? 'منتج',
            'qty': item['quantity'],
            'price': item['unit_price'],
          }
      ],
      'tvaRate': tvaRate,
      'totals': {'ht': ht, 'tva': tvaAmount, 'ttc': total},
      'paid': paid,
      'remaining': remaining,
      'paymentStatus': remaining <= 0.000001 ? 'مخلصة' : paid > 0 ? 'دفع جزئي' : 'غير مخلصة',
      if (NumberWords.amountInWords(total, lang) != null)
        'amountWords': NumberWords.amountInWords(total, lang),
    };
    final html = await _template('assets/invoices/matjari-invoice-a4.html', 'renderInvoice', data, lang);
    return _convert(html: html, name: 'sale-invoice-$saleId');
  }

  static Future<File> saleThermal(int saleId, {int widthMm = 80, String lang = 'ar'}) async {
    if (widthMm != 58 && widthMm != 80) throw ArgumentError('عرض الوصل يجب أن يكون 58 أو 80 مم');
    final sales = await AppDatabase.instance.getSales();
    final matches = sales.where((row) => row['id'] == saleId);
    if (matches.isEmpty) throw StateError('فاتورة البيع غير موجودة');
    final sale = matches.first;
    final items = await AppDatabase.instance.getSaleItems(saleId);
    final total = (sale['total'] as num).toDouble();
    final ht = total;
    const tvaRate = 0.0;
    const tvaAmount = 0.0;
    final paid = (sale['paid'] as num).toDouble();
    final created = DateTime.tryParse(sale['created_at']?.toString() ?? '') ?? DateTime.now();
    final store = await _store(sale['store_profile_json']);
    final data = <String, Object?>{
      'store': store,
      'invoice': {
        'number': saleId.toString(),
        'date': DateFormat('dd-MM-yyyy').format(created),
        'time': DateFormat('HH:mm').format(created),
        'customer': sale['customer_name']?.toString() ?? 'زبون نقدي',
        'barcode': saleId.toString().padLeft(8, '0'),
      },
      'items': [
        for (final item in items)
          {
            'name': item['product_name']?.toString() ?? 'منتج',
            'qty': item['quantity'],
            'price': item['unit_price'],
          }
      ],
      'tvaRate': tvaRate,
      'totals': {'ht': ht, 'tva': tvaAmount, 'ttc': total},
      'paid': paid,
    };
    var html = await _template('assets/invoices/matjari-receipt-80mm.html', 'renderReceipt', data, lang);
    html = html.replaceFirst('--paper: 80mm;', '--paper: $widthMm mm;');
    return _convert(
      html: html,
      name: 'sale-receipt-$saleId-$widthMm',
      thermal: true,
      widthMm: widthMm,
      itemCount: items.length,
    );
  }

  static Future<File> purchaseA4(int invoiceId, {String lang = 'ar'}) async {
    final invoice = await AppDatabase.instance.getPurchaseInvoiceDetails(invoiceId);
    if (invoice == null) throw StateError('فاتورة الشراء غير موجودة');
    final items = invoice['items'] as List<Map<String, Object?>>;
    final total = (invoice['total'] as num).toDouble();
    final ht = (invoice['subtotal'] as num?)?.toDouble() ?? total;
    final tvaRate = (invoice['tva_rate'] as num?)?.toDouble() ?? 0;
    final tvaAmount = (invoice['tva_amount'] as num?)?.toDouble() ?? 0;
    final paid = (invoice['paid'] as num).toDouble();
    final remaining = (invoice['remaining'] as num).toDouble();
    final number = (invoice['invoice_number']?.toString().trim().isNotEmpty ?? false)
        ? invoice['invoice_number'].toString()
        : invoiceId.toString();
    final status = remaining <= 0.000001 ? 'مخلصة' : paid > 0 ? 'دفع جزئي' : 'غير مخلصة';
    final store = await _store(invoice['store_profile_json']);
    final data = <String, Object?>{
      'store': store,
      'invoice': {
        'number': number,
        'date': _date(invoice['created_at']),
        'title': 'فاتورة',
        'paymentMethod': status,
      },
      'client': {
        'label': 'الفاتورة موجهة إلى (المورد):',
        'kind': 'supplier',
        'name': invoice['supplier_name']?.toString() ?? 'المورد',
        'phone': invoice['supplier_phone']?.toString() ?? '',
        'address': invoice['supplier_address']?.toString() ?? '',
        'email': invoice['supplier_email']?.toString() ?? '',
        'nif': invoice['supplier_nif']?.toString() ?? '',
        'rc': invoice['supplier_rc']?.toString() ?? '',
        'nis': invoice['supplier_nis']?.toString() ?? '',
      },
      'items': [
        for (final item in items)
          {
            'name': item['product_name']?.toString() ?? 'صنف',
            'qty': item['quantity'],
            'price': item['unit_cost'],
          }
      ],
      'tvaRate': tvaRate,
      'totals': {'ht': ht, 'tva': tvaAmount, 'ttc': total},
      'paid': paid,
      'remaining': remaining,
      'paymentStatus': status,
      'returnOffsets': (invoice['settled_by_returns'] as num?)?.toDouble() ?? 0,
      if (NumberWords.amountInWords(total, lang) != null)
        'amountWords': NumberWords.amountInWords(total, lang),
    };
    final html = await _template('assets/invoices/matjari-invoice-a4.html', 'renderInvoice', data, lang);
    return _convert(html: html, name: 'purchase-invoice-$invoiceId');
  }
}

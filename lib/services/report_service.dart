import 'dart:io';

import 'package:flutter_pdf_export/flutter_pdf_export.dart';
import 'package:intl/intl.dart';

import '../db/app_database.dart';
import 'invoice_html_pdf_service.dart';
import 'monthly_report_pdf_service.dart';
import '../models/customer.dart';
import '../models/ledger_entry.dart';
import '../utils/format.dart';
import 'app_strings.dart';

class ReportService {
  static String _l(String lang, String arabic) => AppStrings.inLanguage(arabic, lang);

  static PdfStyle _pdfStyleFor(String lang) => PdfStyle.light.copyWith(
        bodyFontSize: 11.5,
        bodyLineHeight: 1.4,
        h1FontSize: 20,
        h2FontSize: 15,
        h3FontSize: 12,
        horizontalMargin: 38,
        verticalMargin: 36,
        showHeaderBar: true,
        headerBarHeight: 4,
        showHeaderTitle: false,
        footerLeftText: lang == 'ar' ? 'دفتر المحل' : 'Daftar Almahal',
        showPageNumbers: true,
      );

  static Future<File> _generate({
    required String title,
    required List<PdfSection> sections,
    List<String> fontSamples = const [],
    String lang = 'ar',
  }) async {
    // Preload Arabic glyphs before generating, including dynamic names.
    await FontResolver.preload([
      'دفتر المحل',
      'فاتورة بيع جديدة',
      'كشف حساب الزبون',
      'التقرير الشهري',
      ...fontSamples,
    ]);

    return PdfBuilder.generate(
      PdfDocumentData(
        title: title,
        author: lang == 'ar' ? 'دفتر المحل' : 'Daftar Almahal',
        style: _pdfStyleFor(lang),
        sections: sections,
      ),
    );
  }

  static void _metric(
    List<PdfSection> sections,
    String label,
    String value,
  ) {
    sections.add(PdfSection.paragraph('**$label:** $value'));
  }

  static Future<File> createMonthlyPdf(DateTime month, {String lang = 'ar'}) =>
      MonthlyReportPdfService.generate(month, lang: lang);

  static Future<File> createCustomerStatementPdf(
    Customer customer,
    List<LedgerEntry> entries, {
    String lang = 'ar',
  }) async {
    String money(num value) => formatMoneyFor(value, lang);
    final sections = <PdfSection>[
      PdfSection.h1(_l(lang, 'كشف حساب الزبون')),
      PdfSection.h2(customer.name),
      PdfSection.divider(),
    ];

    _metric(
      sections,
      _l(lang, 'رقم الهاتف'),
      customer.phone.isEmpty ? _l(lang, 'غير مسجل') : customer.phone,
    );
    _metric(sections, _l(lang, 'الرصيد الحالي'), money(customer.balance));
    sections
      ..add(PdfSection.divider())
      ..add(PdfSection.h2(_l(lang, 'سجل العمليات')));

    if (entries.isEmpty) {
      sections.add(PdfSection.paragraph(_l(lang, 'لا توجد عمليات مسجلة لهذا الزبون.')));
    } else {
      for (final entry in entries) {
        final date = DateFormat('dd-MM-yyyy   HH:mm').format(entry.createdAt);
        final note = entry.note.trim();
        final details = [
          entry.isDebt ? _l(lang, 'دين') : _l(lang, 'دفعة'),
          money(entry.amount),
          date,
          if (note.isNotEmpty) _l(lang, note),
        ].join('  •  ');
        sections.add(PdfSection.bullet(details));
      }
    }

    sections.add(PdfSection.paragraph(
      _l(lang, 'تم إنشاء كشف الحساب بواسطة تطبيق دفتر المحل.'),
    ));

    return _generate(
      title: '${_l(lang, 'كشف حساب الزبون')} - ${customer.name}',
      sections: sections,
      fontSamples: [customer.name, customer.phone, ...entries.map((e) => e.note)],
      lang: lang,
    );
  }

  static Future<File> createSaleInvoicePdf(int saleId, {String lang = 'ar'}) =>
      InvoiceHtmlPdfService.saleA4(saleId, lang: lang);

  static Future<File> createSaleReceiptPdf(int saleId, {int widthMm = 80, String lang = 'ar'}) =>
      InvoiceHtmlPdfService.saleThermal(saleId, widthMm: widthMm, lang: lang);

  static String _supplierReturnReason(String reason, String lang) => _l(
        lang,
        switch (reason) {
          'damaged' => 'تالف',
          'expired' => 'منتهي الصلاحية',
          'order_error' => 'خطأ في الطلب',
          _ => 'سبب آخر',
        },
      );

  static String _documentDate(Object? value, String lang) {
    final date = DateTime.tryParse(value?.toString() ?? '');
    return date == null ? _l(lang, 'غير محدد') : DateFormat('dd-MM-yyyy   HH:mm').format(date);
  }

  static Future<File> createPurchaseInvoicePdf(int invoiceId, {String lang = 'ar'}) =>
      InvoiceHtmlPdfService.purchaseA4(invoiceId, lang: lang);

  static Future<File> createSupplierReturnPdf(int returnId, {String lang = 'ar'}) async {
    String money(num value) => formatMoneyFor(value, lang);
    final result = await AppDatabase.instance.getSupplierReturnDetails(returnId);
    if (result == null) throw StateError('المرتجع غير موجود');
    final items = result['items'] as List<Map<String, Object?>>;
    final settlements = result['settlements'] as List<Map<String, Object?>>;
    final refund = result['cash_refund'] as Map<String, Object?>?;
    final amount = (result['amount'] as num).toDouble();
    final supplier = result['supplier_name']?.toString() ?? _l(lang, 'المورد');
    final sourceNumber = result['source_invoice_number']?.toString();
    final reason = _supplierReturnReason(result['reason']?.toString() ?? '', lang);
    final sections = <PdfSection>[
      PdfSection.h1(_l(lang, 'إشعار مرتجع إلى المورد')),
      PdfSection.h2('${_l(lang, 'رقم المرتجع')}: $returnId'),
      PdfSection.paragraph('**${_l(lang, 'المورد')}:** $supplier'),
      PdfSection.paragraph('**${_l(lang, 'فاتورة الشراء الأصلية')}:** ${sourceNumber == null || sourceNumber.isEmpty ? result['invoice_id'] : sourceNumber}'),
      PdfSection.paragraph('**${_l(lang, 'تاريخ المرتجع')}:** ${_documentDate(result['created_at'], lang)}'),
      PdfSection.paragraph('**${_l(lang, 'سبب الإرجاع')}:** $reason'),
      if ((result['note']?.toString().isNotEmpty ?? false))
        PdfSection.paragraph('**${_l(lang, 'ملاحظات')}:** ${result['note']}'),
      PdfSection.divider(),
      PdfSection.h2(_l(lang, 'الأصناف المرتجعة')),
    ];
    final samples = <String>[supplier, reason];
    for (final item in items) {
      final name = item['product_name']?.toString() ?? _l(lang, 'صنف');
      final quantity = (item['quantity'] as num).toDouble();
      final cost = (item['unit_cost'] as num).toDouble();
      final expiry = item['expiry_date']?.toString();
      samples.add(name);
      sections.add(PdfSection.bullet(
        '**$name** — ${_l(lang, 'الكمية')}: $quantity × ${money(cost)} = ${money(quantity * cost)}'
        '${expiry == null || expiry.isEmpty ? '' : ' • ${_l(lang, 'صلاحية الدفعة')}: $expiry'}',
      ));
    }
    sections
      ..add(PdfSection.divider())
      ..add(PdfSection.h2(_l(lang, 'تسوية قيمة المرتجع')));
    _metric(sections, _l(lang, 'قيمة المرتجع'), money(amount));
    final refundAmount = refund == null ? 0.0 : (refund['amount'] as num).toDouble();
    _metric(sections, _l(lang, 'المبلغ المسترد نقداً'), money(refundAmount));
    if (settlements.isNotEmpty) {
      for (final settlement in settlements) {
        final target = settlement['target_invoice_number']?.toString();
        sections.add(PdfSection.bullet(
          '${_l(lang, 'خصم')} ${money((settlement['amount'] as num).toDouble())} ${_l(lang, 'من فاتورة')} ${target == null || target.isEmpty ? settlement['invoice_id'] : target}',
        ));
      }
    }
    _metric(sections, _l(lang, 'حالة التسوية'),
        result['settled'] == 1 ? _l(lang, 'مكتملة') : _l(lang, 'جزئية / غير مكتملة'));
    return _generate(
      title: '${_l(lang, 'مرتجع المورد رقم')} $returnId',
      sections: sections,
      fontSamples: samples,
      lang: lang,
    );
  }

}

import 'dart:io';

import 'package:flutter_pdf_export/flutter_pdf_export.dart';
import 'package:intl/intl.dart';

import '../db/app_database.dart';
import '../models/customer.dart';
import '../models/ledger_entry.dart';
import '../utils/format.dart';

class ReportService {
  static PdfStyle get _pdfStyle => PdfStyle.light.copyWith(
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
        footerLeftText: 'دفتر المحل',
        showPageNumbers: true,
      );

  static Future<File> _generate({
    required String title,
    required List<PdfSection> sections,
    List<String> fontSamples = const [],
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
        author: 'دفتر المحل',
        style: _pdfStyle,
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

  static String _monthName(DateTime month) {
    const names = [
      'يناير',
      'فبراير',
      'مارس',
      'أبريل',
      'مايو',
      'يونيو',
      'يوليو',
      'أغسطس',
      'سبتمبر',
      'أكتوبر',
      'نوفمبر',
      'ديسمبر',
    ];
    return '${names[month.month - 1]} ${month.year}';
  }

  static Future<File> createMonthlyPdf(DateTime month) async {
    final totals = await AppDatabase.instance.getMonthlyTotals(month);
    final entries = await AppDatabase.instance.getMonthlyEntries(month);
    final salesTotals = await AppDatabase.instance.getSalesTotals(month);

    final debts = (totals['debts'] as num?)?.toDouble() ?? 0;
    final payments = (totals['payments'] as num?)?.toDouble() ?? 0;
    final operations = (totals['operations'] as num?)?.toInt() ?? 0;
    final sales = (salesTotals['sales'] as num?)?.toDouble() ?? 0;
    final cost = (salesTotals['cost'] as num?)?.toDouble() ?? 0;
    final expenses = (salesTotals['expenses'] as num?)?.toDouble() ?? 0;

    final sections = <PdfSection>[
      PdfSection.h1('التقرير الشهري - دفتر المحل'),
      PdfSection.h2(_monthName(month)),
      PdfSection.divider(),
      PdfSection.h2('ملخص الحسابات'),
    ];

    _metric(sections, 'إجمالي الديون المسجلة', formatMoney(debts));
    _metric(sections, 'إجمالي الدفعات المحصلة', formatMoney(payments));
    _metric(sections, 'صافي الحركة خلال الشهر', formatMoney(debts - payments));
    _metric(sections, 'عدد العمليات', '$operations عملية');
    sections.add(PdfSection.paragraph(
      'ملاحظة: صافي الحركة هو الديون المسجلة خلال هذا الشهر ناقص الدفعات المحصلة خلال الشهر، ولا يمثل إجمالي الرصيد المتبقي على جميع الزبائن.',
    ));

    sections
      ..add(PdfSection.divider())
      ..add(PdfSection.h2('المبيعات والربحية'));
    _metric(sections, 'إجمالي المبيعات', formatMoney(sales));
    _metric(sections, 'تكلفة البضاعة المباعة', formatMoney(cost));
    _metric(sections, 'مصاريف المحل', formatMoney(expenses));
    _metric(
      sections,
      'الربح التقديري بعد المصاريف',
      formatMoney(sales - cost - expenses),
    );
    sections.add(PdfSection.paragraph(
      'الربح التقديري لا يشمل الضرائب أو التكاليف غير المسجلة.',
    ));

    sections
      ..add(PdfSection.divider())
      ..add(PdfSection.h2('تفاصيل العمليات'));

    final fontSamples = <String>[];
    if (entries.isEmpty) {
      sections.add(PdfSection.paragraph('لا توجد عمليات خلال هذا الشهر.'));
    } else {
      for (final row in entries) {
        final isDebt = row['type'] == 'debt';
        final date = DateTime.tryParse(row['created_at'] as String? ?? '');
        final dateText =
            date == null ? '' : DateFormat('yyyy/MM/dd').format(date);
        final name = row['customer_name'] as String? ?? 'زبون';
        final note = (row['note'] as String? ?? '').trim();
        final amount = (row['amount'] as num).toDouble();
        fontSamples
          ..add(name)
          ..add(note);
        final details = [
          isDebt ? 'دين' : 'دفعة',
          formatMoney(amount),
          dateText,
          if (note.isNotEmpty) note,
        ].where((value) => value.isNotEmpty).join('  •  ');
        sections.add(PdfSection.bullet('**$name**  —  $details'));
      }
    }

    sections.add(PdfSection.paragraph(
      'تم إنشاء هذا التقرير بواسطة تطبيق دفتر المحل.',
    ));

    return _generate(
      title: 'التقرير الشهري - دفتر المحل',
      sections: sections,
      fontSamples: fontSamples,
    );
  }

  static Future<File> createCustomerStatementPdf(
    Customer customer,
    List<LedgerEntry> entries,
  ) async {
    final sections = <PdfSection>[
      PdfSection.h1('كشف حساب الزبون'),
      PdfSection.h2(customer.name),
      PdfSection.divider(),
    ];

    _metric(
      sections,
      'رقم الهاتف',
      customer.phone.isEmpty ? 'غير مسجل' : customer.phone,
    );
    _metric(sections, 'الرصيد الحالي', formatMoney(customer.balance));
    sections
      ..add(PdfSection.divider())
      ..add(PdfSection.h2('سجل العمليات'));

    if (entries.isEmpty) {
      sections.add(PdfSection.paragraph('لا توجد عمليات مسجلة لهذا الزبون.'));
    } else {
      for (final entry in entries) {
        final date = DateFormat('dd-MM-yyyy   HH:mm').format(entry.createdAt);
        final note = entry.note.trim();
        final details = [
          entry.isDebt ? 'دين' : 'دفعة',
          formatMoney(entry.amount),
          date,
          if (note.isNotEmpty) note,
        ].join('  •  ');
        sections.add(PdfSection.bullet(details));
      }
    }

    sections.add(PdfSection.paragraph(
      'تم إنشاء كشف الحساب بواسطة تطبيق دفتر المحل.',
    ));

    return _generate(
      title: 'كشف حساب ${customer.name}',
      sections: sections,
      fontSamples: [customer.name, customer.phone, ...entries.map((e) => e.note)],
    );
  }

  static Future<File> createSaleInvoicePdf(int saleId) async {
    final sales = await AppDatabase.instance.getSales();
    final matches = sales.where((row) => row['id'] == saleId);
    if (matches.isEmpty) throw StateError('الفاتورة غير موجودة');

    final sale = matches.first;
    final items = await AppDatabase.instance.getSaleItems(saleId);
    final total = (sale['total'] as num).toDouble();
    final paid = (sale['paid'] as num).toDouble();
    final customerName = sale['customer_name'] as String? ?? 'زبون نقدي';
    final createdAt = sale['created_at']?.toString() ?? '';

    final sections = <PdfSection>[
      PdfSection.h1('فاتورة بيع - دفتر المحل'),
      PdfSection.h2('رقم الفاتورة: $saleId'),
      PdfSection.paragraph('**التاريخ:** ${_documentDate(createdAt)}'),
      PdfSection.paragraph('**الزبون:** $customerName'),
      PdfSection.divider(),
      PdfSection.h2('تفاصيل البيع'),
    ];

    final fontSamples = <String>[customerName];
    for (final item in items) {
      final name = item['product_name'] as String? ?? 'منتج';
      final quantity = (item['quantity'] as num).toDouble();
      final price = (item['unit_price'] as num).toDouble();
      final lineTotal = (item['line_total'] as num).toDouble();
      fontSamples.add(name);
      sections.add(PdfSection.bullet(
        '**$name**  —  الكمية: $quantity × ${formatMoney(price)} = ${formatMoney(lineTotal)}',
      ));
    }

    sections
      ..add(PdfSection.divider())
      ..add(PdfSection.h2('ملخص الفاتورة'));
    _metric(sections, 'الإجمالي', formatMoney(total));
    _metric(sections, 'المدفوع', formatMoney(paid));
    _metric(sections, 'المتبقي', formatMoney(total - paid));
    sections.add(PdfSection.paragraph('شكراً لثقتكم.'));

    return _generate(
      title: 'فاتورة البيع رقم $saleId',
      sections: sections,
      fontSamples: fontSamples,
    );
  }

  static String _supplierReturnReason(String reason) => switch (reason) {
        'damaged' => 'تالف',
        'expired' => 'منتهي الصلاحية',
        'order_error' => 'خطأ في الطلب',
        _ => 'سبب آخر',
      };

  static String _documentDate(Object? value) {
    final date = DateTime.tryParse(value?.toString() ?? '');
    return date == null ? 'غير محدد' : DateFormat('dd-MM-yyyy   HH:mm').format(date);
  }

  static Future<File> createPurchaseInvoicePdf(int invoiceId) async {
    final invoice = await AppDatabase.instance.getPurchaseInvoiceDetails(invoiceId);
    if (invoice == null) throw StateError('فاتورة الشراء غير موجودة');
    final items = invoice['items'] as List<Map<String, Object?>>;
    final payments = invoice['payments'] as List<Map<String, Object?>>;
    final settlements = invoice['settlements'] as List<Map<String, Object?>>;
    final total = (invoice['total'] as num).toDouble();
    final paid = (invoice['paid'] as num).toDouble();
    final remaining = (invoice['remaining'] as num).toDouble();
    final number = (invoice['invoice_number']?.toString().trim().isNotEmpty ?? false)
        ? invoice['invoice_number'].toString()
        : invoiceId.toString();
    final supplier = invoice['supplier_name']?.toString() ?? 'المورد';
    final sections = <PdfSection>[
      PdfSection.h1('فاتورة شراء - دفتر المحل'),
      PdfSection.h2('رقم الفاتورة: $number'),
      PdfSection.paragraph('**المورد:** $supplier'),
      PdfSection.paragraph('**التاريخ:** ${_documentDate(invoice['created_at'])}'),
      PdfSection.paragraph('**حالة الدفع:** ${invoice['status'] == 'paid' ? 'مخلصة' : invoice['status'] == 'partial' ? 'دفع جزئي' : 'غير مخلصة'}'),
      PdfSection.divider(),
      PdfSection.h2('الأصناف المطلوبة'),
    ];
    final samples = <String>[supplier];
    if (items.isEmpty) {
      sections.add(PdfSection.paragraph('لا توجد أصناف مسجلة في هذه الفاتورة.'));
    }
    for (final item in items) {
      final name = item['product_name']?.toString() ?? 'صنف';
      final quantity = (item['quantity'] as num).toDouble();
      final cost = (item['unit_cost'] as num).toDouble();
      final expiry = item['expiry_date']?.toString();
      samples.add(name);
      sections.add(PdfSection.bullet(
        '**$name** — الكمية: $quantity × ${formatMoney(cost)} = ${formatMoney(quantity * cost)}'
        '${expiry == null || expiry.isEmpty ? '' : ' • الصلاحية: $expiry'}',
      ));
    }
    sections
      ..add(PdfSection.divider())
      ..add(PdfSection.h2('ملخص الفاتورة'));
    _metric(sections, 'إجمالي الفاتورة', formatMoney(total));
    _metric(sections, 'المدفوع نقداً', formatMoney(paid));
    _metric(sections, 'الخصومات الناتجة عن المرتجعات', formatMoney((invoice['settled_by_returns'] as num).toDouble()));
    _metric(sections, 'المتبقي', formatMoney(remaining));
    sections.add(PdfSection.h2('سجل التسديد'));
    if (payments.isEmpty) {
      sections.add(PdfSection.paragraph('لم يتم تسجيل أي دفعات لهذه الفاتورة.'));
    } else {
      for (final payment in payments) {
        sections.add(PdfSection.bullet(
          '${formatMoney((payment['amount'] as num).toDouble())} • ${_documentDate(payment['paid_at'])}'
          '${(payment['note']?.toString().isNotEmpty ?? false) ? ' • ${payment['note']}' : ''}',
        ));
      }
    }
    if (settlements.isNotEmpty) {
      sections.add(PdfSection.h2('تسويات المرتجعات المرتبطة'));
      for (final settlement in settlements) {
        final target = settlement['target_invoice_number']?.toString();
        sections.add(PdfSection.bullet(
          '${formatMoney((settlement['amount'] as num).toDouble())} • فاتورة ${target == null || target.isEmpty ? settlement['invoice_id'] : target}',
        ));
      }
    }
    return _generate(
      title: 'فاتورة شراء رقم $number',
      sections: sections,
      fontSamples: samples,
    );
  }

  static Future<File> createSupplierReturnPdf(int returnId) async {
    final result = await AppDatabase.instance.getSupplierReturnDetails(returnId);
    if (result == null) throw StateError('المرتجع غير موجود');
    final items = result['items'] as List<Map<String, Object?>>;
    final settlements = result['settlements'] as List<Map<String, Object?>>;
    final refund = result['cash_refund'] as Map<String, Object?>?;
    final amount = (result['amount'] as num).toDouble();
    final supplier = result['supplier_name']?.toString() ?? 'المورد';
    final sourceNumber = result['source_invoice_number']?.toString();
    final reason = _supplierReturnReason(result['reason']?.toString() ?? '');
    final sections = <PdfSection>[
      PdfSection.h1('إشعار مرتجع إلى المورد'),
      PdfSection.h2('رقم المرتجع: $returnId'),
      PdfSection.paragraph('**المورد:** $supplier'),
      PdfSection.paragraph('**فاتورة الشراء الأصلية:** ${sourceNumber == null || sourceNumber.isEmpty ? result['invoice_id'] : sourceNumber}'),
      PdfSection.paragraph('**تاريخ المرتجع:** ${_documentDate(result['created_at'])}'),
      PdfSection.paragraph('**سبب الإرجاع:** $reason'),
      if ((result['note']?.toString().isNotEmpty ?? false))
        PdfSection.paragraph('**ملاحظات:** ${result['note']}'),
      PdfSection.divider(),
      PdfSection.h2('الأصناف المرتجعة'),
    ];
    final samples = <String>[supplier, reason];
    for (final item in items) {
      final name = item['product_name']?.toString() ?? 'صنف';
      final quantity = (item['quantity'] as num).toDouble();
      final cost = (item['unit_cost'] as num).toDouble();
      final expiry = item['expiry_date']?.toString();
      samples.add(name);
      sections.add(PdfSection.bullet(
        '**$name** — الكمية: $quantity × ${formatMoney(cost)} = ${formatMoney(quantity * cost)}'
        '${expiry == null || expiry.isEmpty ? '' : ' • صلاحية الدفعة: $expiry'}',
      ));
    }
    sections
      ..add(PdfSection.divider())
      ..add(PdfSection.h2('تسوية قيمة المرتجع'));
    _metric(sections, 'قيمة المرتجع', formatMoney(amount));
    final refundAmount = refund == null ? 0.0 : (refund['amount'] as num).toDouble();
    _metric(sections, 'المبلغ المسترد نقداً', formatMoney(refundAmount));
    if (settlements.isNotEmpty) {
      for (final settlement in settlements) {
        final target = settlement['target_invoice_number']?.toString();
        sections.add(PdfSection.bullet(
          'خصم ${formatMoney((settlement['amount'] as num).toDouble())} من فاتورة ${target == null || target.isEmpty ? settlement['invoice_id'] : target}',
        ));
      }
    }
    _metric(sections, 'حالة التسوية', result['settled'] == 1 ? 'مكتملة' : 'جزئية / غير مكتملة');
    return _generate(
      title: 'مرتجع المورد رقم $returnId',
      sections: sections,
      fontSamples: samples,
    );
  }

}

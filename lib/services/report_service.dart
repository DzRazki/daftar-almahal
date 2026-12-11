import 'dart:io';

import 'package:flutter_pdf_export/flutter_pdf_export.dart';
import 'package:intl/intl.dart';

import '../db/app_database.dart';
import '../models/customer.dart';
import '../models/ledger_entry.dart';
import '../utils/format.dart';

class ReportService {
  static PdfStyle get _pdfStyle => PdfStyle.light.copyWith(
        accentColor: const PdfColor.fromInt(0xFF176B57),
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
        final date = DateFormat('yyyy/MM/dd - HH:mm').format(entry.createdAt);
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
      PdfSection.paragraph('**التاريخ:** $createdAt'),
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
}

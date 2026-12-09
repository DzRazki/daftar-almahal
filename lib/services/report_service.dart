import 'dart:io';

import 'package:flutter_pdf_export/flutter_pdf_export.dart';
import 'package:intl/intl.dart';

import '../db/app_database.dart';
import '../models/customer.dart';
import '../models/ledger_entry.dart';
import '../utils/format.dart';

class ReportService {
  static Future<void> _prepareArabicFonts() async {
    await FontResolver.preload(['دفتر المحل', 'فاتورة بيع جديدة', 'كشف حساب الزبون', 'التقرير الشهري']);
  }

  static String _monthName(DateTime month) {
    const names = ['يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو', 'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر'];
    return '${names[month.month - 1]} ${month.year}';
  }

  static Future<File> createMonthlyPdf(DateTime month) async {
    await _prepareArabicFonts();
    final totals = await AppDatabase.instance.getMonthlyTotals(month);
    final entries = await AppDatabase.instance.getMonthlyEntries(month);
    final salesTotals = await AppDatabase.instance.getSalesTotals(month);
    final debts = (totals['debts'] as num?)?.toDouble() ?? 0;
    final payments = (totals['payments'] as num?)?.toDouble() ?? 0;
    final operations = (totals['operations'] as num?)?.toInt() ?? 0;
    final sales = (salesTotals['sales'] as num?)?.toDouble() ?? 0;
    final cost = (salesTotals['cost'] as num?)?.toDouble() ?? 0;
    final expenses = (salesTotals['expenses'] as num?)?.toDouble() ?? 0;
    final lines = StringBuffer()
      ..writeln('# التقرير الشهري - دفتر المحل')
      ..writeln()
      ..writeln('## ${_monthName(month)}')
      ..writeln()
      ..writeln('**إجمالي الديون المسجلة:** ${formatMoney(debts)}')
      ..writeln()
      ..writeln('**إجمالي الدفعات المحصلة:** ${formatMoney(payments)}')
      ..writeln()
      ..writeln('**صافي الحركة خلال الشهر:** ${formatMoney(debts - payments)}')
      ..writeln()
      ..writeln('ملاحظة: صافي الحركة هو الديون المسجلة خلال هذا الشهر ناقص الدفعات المحصلة خلال الشهر، ولا يمثل إجمالي الرصيد المتبقي على جميع الزبائن.')
      ..writeln()
      ..writeln('**عدد العمليات:** $operations')
      ..writeln()
      ..writeln('## المبيعات والربحية')
      ..writeln()
      ..writeln('**إجمالي المبيعات:** ${formatMoney(sales)}')
      ..writeln()
      ..writeln('**تكلفة البضاعة المباعة:** ${formatMoney(cost)}')
      ..writeln()
      ..writeln('**مصاريف المحل:** ${formatMoney(expenses)}')
      ..writeln()
      ..writeln('**الربح التقديري بعد المصاريف:** ${formatMoney(sales - cost - expenses)}')
      ..writeln()
      ..writeln('الربح التقديري لا يشمل الضرائب أو التكاليف غير المسجلة.')
      ..writeln()
      ..writeln('---')
      ..writeln()
      ..writeln('## تفاصيل العمليات')
      ..writeln();
    if (entries.isEmpty) {
      lines.writeln('لا توجد عمليات خلال هذا الشهر.');
    } else {
      for (final row in entries) {
        final isDebt = row['type'] == 'debt';
        final date = DateTime.tryParse(row['created_at'] as String? ?? '');
        final dateText = date == null ? '' : DateFormat('yyyy/MM/dd').format(date);
        final name = row['customer_name'] as String? ?? 'زبون';
        final note = (row['note'] as String? ?? '').trim();
        final amount = (row['amount'] as num).toDouble();
        lines
          ..writeln('- **$name** — ${isDebt ? 'دين' : 'دفعة'} — ${formatMoney(amount)} — $dateText${note.isEmpty ? '' : ' — $note'}')
          ..writeln();
      }
    }
    lines
      ..writeln()
      ..writeln('تم إنشاء هذا التقرير بواسطة تطبيق دفتر المحل.');
    return PdfBuilder.generate(PdfDocumentData.fromMarkdown(
      title: 'التقرير الشهري - دفتر المحل',
      author: 'دفتر المحل',
      markdown: lines.toString(),
      style: PdfStyle.light.copyWith(
        footerLeftText: 'دفتر المحل',
        showPageNumbers: true,
      ),
    ));
  }

  static Future<File> createCustomerStatementPdf(
      Customer customer, List<LedgerEntry> entries) async {
    await _prepareArabicFonts();
    final lines = StringBuffer()
      ..writeln('# كشف حساب الزبون')
      ..writeln()
      ..writeln('## ${customer.name}')
      ..writeln()
      ..writeln('**رقم الهاتف:** ${customer.phone.isEmpty ? 'غير مسجل' : customer.phone}')
      ..writeln()
      ..writeln('**الرصيد الحالي:** ${formatMoney(customer.balance)}')
      ..writeln()
      ..writeln('---')
      ..writeln()
      ..writeln('## سجل العمليات')
      ..writeln();
    if (entries.isEmpty) {
      lines.writeln('لا توجد عمليات مسجلة لهذا الزبون.');
    } else {
      for (final entry in entries) {
        final date = DateFormat('yyyy/MM/dd - HH:mm').format(entry.createdAt);
        lines
          ..writeln('- **${entry.isDebt ? 'دين' : 'دفعة'}** — ${formatMoney(entry.amount)} — $date${entry.note.isEmpty ? '' : ' — ${entry.note}'}')
          ..writeln();
      }
    }
    lines
      ..writeln()
      ..writeln('تم إنشاء كشف الحساب بواسطة تطبيق دفتر المحل.');
    return PdfBuilder.generate(PdfDocumentData.fromMarkdown(
      title: 'كشف حساب ${customer.name}',
      author: 'دفتر المحل',
      markdown: lines.toString(),
      style: PdfStyle.light.copyWith(
        footerLeftText: 'دفتر المحل',
        showPageNumbers: true,
      ),
    ));
  }

  static Future<File> createSaleInvoicePdf(int saleId) async {
    await _prepareArabicFonts();
    final sales = await AppDatabase.instance.getSales();
    final matches = sales.where((row) => row['id'] == saleId);
    if (matches.isEmpty) throw StateError('الفاتورة غير موجودة');
    final sale = matches.first;
    final items = await AppDatabase.instance.getSaleItems(saleId);
    final total = (sale['total'] as num).toDouble();
    final paid = (sale['paid'] as num).toDouble();
    final lines = StringBuffer()
      ..writeln('# فاتورة بيع - دفتر المحل')
      ..writeln()
      ..writeln('## رقم الفاتورة: $saleId')
      ..writeln()
      ..writeln('**التاريخ:** ${sale['created_at']}')
      ..writeln()
      ..writeln('**الزبون:** ${sale['customer_name'] ?? 'زبون نقدي'}')
      ..writeln()
      ..writeln('---')
      ..writeln()
      ..writeln('## تفاصيل البيع')
      ..writeln();
    for (final item in items) {
      final name = item['product_name'] as String? ?? 'منتج';
      final quantity = (item['quantity'] as num).toDouble();
      final price = (item['unit_price'] as num).toDouble();
      final lineTotal = (item['line_total'] as num).toDouble();
      lines
        ..writeln('- **$name** — الكمية: $quantity × ${formatMoney(price)} = ${formatMoney(lineTotal)}')
        ..writeln();
    }
    lines
      ..writeln('**الإجمالي:** ${formatMoney(total)}')
      ..writeln()
      ..writeln('**المدفوع:** ${formatMoney(paid)}')
      ..writeln()
      ..writeln('**المتبقي:** ${formatMoney(total - paid)}')
      ..writeln()
      ..writeln('شكراً لثقتكم.');
    return PdfBuilder.generate(PdfDocumentData.fromMarkdown(
      title: 'فاتورة البيع رقم $saleId',
      author: 'دفتر المحل',
      markdown: lines.toString(),
      style: PdfStyle.light.copyWith(footerLeftText: 'دفتر المحل', showPageNumbers: true),
    ));
  }

}

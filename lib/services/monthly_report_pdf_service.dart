import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_native_html_to_pdf/flutter_native_html_to_pdf.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';

import '../db/app_database.dart';
import 'pdf_arabic_font.dart';
import '../utils/format.dart' show currencyLabel, numberLocale;

class MonthlyReportPdfService {
  static final HtmlToPdfConverter _converter = HtmlToPdfConverter();

  static String _monthName(DateTime month) {
    const names = ['يناير','فبراير','مارس','أبريل','مايو','يونيو','يوليو','أغسطس','سبتمبر','أكتوبر','نوفمبر','ديسمبر'];
    return '${names[month.month - 1]} ${month.year}';
  }

  static String _safeJson(Object value) => jsonEncode(value)
      .replaceAll('<', r'\u003C')
      .replaceAll('>', r'\u003E')
      .replaceAll('&', r'\u0026');

  static double _number(Object? value) => (value as num?)?.toDouble() ?? 0;
  static int _integer(Object? value) => (value as num?)?.toInt() ?? 0;

  static Future<File> generate(DateTime month) async {
    final db = await AppDatabase.instance.database;
    final start = DateTime(month.year, month.month, 1).toIso8601String();
    final endDate = DateTime(month.year, month.month + 1, 1);
    final end = endDate.toIso8601String();
    final days = endDate.difference(DateTime(month.year, month.month, 1)).inDays;
    final store = await AppDatabase.instance.getStoreProfile();

    final salesRows = await db.rawQuery('''
      SELECT COALESCE(SUM(CASE WHEN subtotal>0 THEN subtotal ELSE total END),0) sales,
        COUNT(*) invoice_count, COALESCE(AVG(total),0) average_invoice
      FROM sales WHERE created_at>=? AND created_at<?
    ''', [start, end]);
    final costRows = await db.rawQuery('''
      SELECT COALESCE(SUM(si.quantity*si.unit_cost),0) cost
      FROM sale_items si JOIN sales s ON s.id=si.sale_id
      WHERE s.created_at>=? AND s.created_at<?
    ''', [start, end]);
    final expenseRows = await db.rawQuery('''
      SELECT COALESCE(SUM(amount),0) expenses FROM expenses
      WHERE created_at>=? AND created_at<? AND category!='supplier_payment'
    ''', [start, end]);
    final dailyRows = await db.rawQuery('''
      SELECT CAST(strftime('%d',created_at) AS INTEGER) day,
        COALESCE(SUM(total),0) amount FROM sales
      WHERE created_at>=? AND created_at<? GROUP BY day
    ''', [start, end]);
    final productRows = await db.rawQuery('''
      SELECT si.product_name name, COALESCE(SUM(si.quantity),0) quantity
      FROM sale_items si JOIN sales s ON s.id=si.sale_id
      WHERE s.created_at>=? AND s.created_at<?
      GROUP BY si.product_id, si.product_name
      ORDER BY quantity DESC LIMIT 5
    ''', [start, end]);
    final expenseTypeRows = await db.rawQuery('''
      SELECT CASE
        WHEN category='inventory_loss' THEN 'خسائر المخزون'
        WHEN category='' THEN 'أخرى'
        ELSE title END name, COALESCE(SUM(amount),0) amount
      FROM expenses WHERE created_at>=? AND created_at<? AND category!='supplier_payment'
      GROUP BY name ORDER BY amount DESC
    ''', [start, end]);
    final stockRows = await db.rawQuery('''
      SELECT COALESCE(SUM(p.quantity*p.buy_price),0) stock_value
      FROM products p WHERE COALESCE(p.is_archived,0)=0
    ''');
    final lowStock = await AppDatabase.instance.getLowStockProducts();
    final alerts = await AppDatabase.instance.getExpiryAlerts();
    final expired = alerts.where((r) => _integer(r['days_left']) < 0).length;
    final nearExpiry = alerts.length - expired;
    final customerRows = await db.rawQuery('''
      SELECT COALESCE(SUM(CASE WHEN e.type='debt' THEN e.amount ELSE -e.amount END),0) balance
      FROM entries e
    ''');
    final newCustomerRows = await db.rawQuery(
      'SELECT COUNT(*) count FROM customers WHERE created_at>=? AND created_at<?',
      [start, end],
    );
    // Use the same balance calculation as the supplier list so legacy
    // supplier ledger entries and modern purchase invoices are both included.
    final supplierRows = await AppDatabase.instance.getSuppliers();
    final supplierDebt = supplierRows.fold<double>(
      0, (sum, row) => sum + _number(row['balance']),
    );
    final topCustomerRows = await db.rawQuery('''
      SELECT COALESCE(c.name,'زبون نقدي') name, COUNT(s.id) count,
        COALESCE(SUM(s.total),0) total
      FROM sales s LEFT JOIN customers c ON c.id=s.customer_id
      WHERE s.created_at>=? AND s.created_at<?
      GROUP BY s.customer_id, c.name
      ORDER BY total DESC LIMIT 5
    ''', [start, end]);

    final daily = List<double>.filled(days, 0);
    for (final row in dailyRows) {
      final day = _integer(row['day']);
      if (day >= 1 && day <= days) daily[day - 1] = _number(row['amount']);
    }
    final sales = _number(salesRows.first['sales']);
    final cost = _number(costRows.first['cost']);
    final expenses = _number(expenseRows.first['expenses']);
    final profit = sales - cost - expenses;
    final data = <String, Object?>{
      'store': store,
      'month': _monthName(month),
      'currencyLabel': currencyLabel(),
      'numberLocale': numberLocale(),
      'days': days,
      'daily': daily,
      'sales': sales,
      'profit': profit,
      'expenses': expenses,
      'invoiceCount': _integer(salesRows.first['invoice_count']),
      'averageInvoice': _number(salesRows.first['average_invoice']),
      'products': productRows.map((r) => {
        'name': r['name']?.toString() ?? 'منتج',
        'quantity': _number(r['quantity']),
      }).toList(),
      'expenseTypes': expenseTypeRows.map((r) => {
        'name': r['name']?.toString() ?? 'أخرى',
        'amount': _number(r['amount']),
      }).toList(),
      'stockValue': _number(stockRows.first['stock_value']),
      'lowStock': lowStock.length,
      'nearExpiry': nearExpiry,
      'expired': expired,
      'newCustomers': _integer(newCustomerRows.first['count']),
      'customerDebt': _number(customerRows.first['balance']),
      'supplierDebt': supplierDebt,
      'topCustomers': topCustomerRows.map((r) => {
        'name': r['name']?.toString() ?? 'زبون',
        'count': _integer(r['count']),
        'total': _number(r['total']),
      }).toList(),
      'generated': DateFormat('dd-MM-yyyy   HH:mm').format(DateTime.now()),
    };

    final template = await rootBundle.loadString('assets/invoices/monthly-report.html');
    final html = await PdfArabicFont.embed(template.replaceFirst(
      '</body>',
      '<script>renderMonthlyReport(${_safeJson(data)});</script></body>',
    ));
    final directory = await getTemporaryDirectory();
    return _converter.convertHtmlToPdf(
      html: html,
      targetDirectory: directory.path,
      targetName: 'monthly-report-${month.year}-${month.month.toString().padLeft(2, '0')}',
      pageSize: PdfPageSize.a4,
    );
  }
}

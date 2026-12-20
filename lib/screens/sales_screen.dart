// ignore_for_file: use_build_context_synchronously, deprecated_member_use, curly_braces_in_flow_control_structures

import 'package:flutter/material.dart' hide Text;
import '../widgets/auto_text.dart';
import 'package:share_plus/share_plus.dart';
import '../db/app_database.dart';
import '../services/report_service.dart';
import '../utils/format.dart';
import 'sales_entry_screen.dart';
import '../services/app_strings.dart';
import '../widgets/document_language_sheet.dart';

class SalesScreen extends StatefulWidget {
  const SalesScreen({super.key});
  @override
  State<SalesScreen> createState() => _SalesScreenState();
}

class _SalesScreenState extends State<SalesScreen> {
  late Future<List<Map<String, Object?>>> _sales;
  double _monthSales = 0;
  double _monthCost = 0;
  double _monthExpenses = 0;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _sales = AppDatabase.instance.getSales(
      from: DateTime(now.year, now.month),
      to: DateTime(now.year, now.month + 1),
    );
    _reload();
  }

  Future<void> _reload() async {
    final now = DateTime.now();
    final totals = await AppDatabase.instance.getSalesTotals(DateTime(now.year, now.month));
    final sales = AppDatabase.instance.getSales(
      from: DateTime(now.year, now.month),
      to: DateTime(now.year, now.month + 1),
    );
    if (!mounted) return;
    setState(() {
      _sales = sales;
      _monthSales = (totals['sales'] as num).toDouble();
      _monthCost = (totals['cost'] as num).toDouble();
      _monthExpenses = (totals['expenses'] as num).toDouble();
    });
  }

  Future<void> _newSale() async {
    final id = await Navigator.push<int>(context, MaterialPageRoute(builder: (_) => SalesEntryScreen()));
    if (id == null || !mounted) return;
    await _reload();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تم تسجيل الفاتورة رقم $id وتحديث المخزون')));
    await _shareInvoice(id);
  }

  Future<void> _shareInvoice(int id) async {
    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('اختر شكل الفاتورة'),
        content: const Text('يمكنك مشاركة فاتورة A4 أو وصل حراري.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, '58'), child: const Text('وصل 58mm')),
          TextButton(onPressed: () => Navigator.pop(ctx, '80'), child: const Text('وصل 80mm')),
          FilledButton(onPressed: () => Navigator.pop(ctx, 'a4'), child: const Text('فاتورة A4')),
        ],
      ),
    );
    if (choice == null || !mounted) return;
    final lang = await pickDocumentLanguage(context);
    if (lang == null) return;
    try {
      final file = choice == 'a4'
          ? await ReportService.createSaleInvoicePdf(id, lang: lang)
          : await ReportService.createSaleReceiptPdf(id, widthMm: int.parse(choice), lang: lang);
      await Share.shareXFiles(
        [XFile(file.path)],
        text: choice == 'a4' ? 'فاتورة بيع رقم $id - متجري' : 'وصل بيع رقم $id - متجري',
      );
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تم البيع لكن تعذر إنشاء الفاتورة: $error')),
      );
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('المبيعات والفواتير')),
    floatingActionButton: FloatingActionButton.extended(
      onPressed: _newSale, icon: const Icon(Icons.add_shopping_cart), label: const Text('بيع جديد'),
    ),
    body: RefreshIndicator(
      onRefresh: _reload,
      child: ListView(padding: const EdgeInsets.all(16), children: [
        Card(child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('ملخص هذا الشهر', style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 10),
            _SummaryLine(label: AppStrings.current('إجمالي المبيعات'), value: formatMoney(_monthSales)),
            _SummaryLine(label: AppStrings.current('تكلفة البضاعة المباعة'), value: formatMoney(_monthCost)),
            _SummaryLine(label: AppStrings.current('مصاريف المحل'), value: formatMoney(_monthExpenses)),
            const Divider(),
            _SummaryLine(
              label: AppStrings.current('الربح التقديري بعد المصاريف'),
              value: formatMoney(_monthSales - _monthCost - _monthExpenses),
              emphasized: true,
            ),
          ]),
        )),
        const SizedBox(height: 18),
        const Text('عمليات البيع هذا الشهر', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        const SizedBox(height: 10),
        FutureBuilder<List<Map<String, Object?>>>(
          future: _sales,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()));
            }
            if (snapshot.hasError) return const Text('تعذر تحميل المبيعات');
            final rows = snapshot.data ?? [];
            if (rows.isEmpty) return const Card(child: Padding(
              padding: EdgeInsets.all(20), child: Center(child: Text('لا توجد مبيعات هذا الشهر')),
            ));
            return Column(children: rows.map((sale) {
              final id = sale['id'] as int;
              final total = (sale['total'] as num).toDouble();
              final remaining = total - (sale['paid'] as num).toDouble();
              final date = DateTime.tryParse(sale['created_at'] as String? ?? '');
              return Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  leading: const CircleAvatar(child: Icon(Icons.receipt_long_outlined)),
                  title: Text('فاتورة رقم $id'),
                  subtitle: Text('${sale['customer_name'] ?? 'زبون نقدي'} • ${date == null ? '' : formatDate(date)} • ${remaining > 0 ? 'متبقي ${formatMoney(remaining)}' : 'مدفوعة'}'),
                  trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                    Text(formatMoney(total), style: const TextStyle(fontWeight: FontWeight.bold)),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: AppStrings.current('مشاركة الفاتورة PDF'),
                      onPressed: () => _shareInvoice(id),
                      icon: const Icon(Icons.picture_as_pdf_outlined, size: 20),
                    ),
                  ]),
                ),
              );
            }).toList());
          },
        ),
      ]),
    ),
  );
}

class _SummaryLine extends StatelessWidget {
  const _SummaryLine({required this.label, required this.value, this.emphasized = false});
  final String label;
  final String value;
  final bool emphasized;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(children: [
      Expanded(child: Text(label, style: TextStyle(fontWeight: emphasized ? FontWeight.bold : FontWeight.normal))),
      Text(value, style: TextStyle(fontWeight: FontWeight.bold, color: emphasized ? Theme.of(context).colorScheme.primary : null)),
    ]),
  );
}

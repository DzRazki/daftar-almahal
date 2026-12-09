// ignore_for_file: use_build_context_synchronously, deprecated_member_use, curly_braces_in_flow_control_structures

import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import '../db/app_database.dart';
import '../models/customer.dart';
import '../services/report_service.dart';
import '../utils/format.dart';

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
    final products = await AppDatabase.instance.getProducts();
    final customers = await AppDatabase.instance.getCustomers();
    if (!mounted) return;
    if (products.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('أضف منتجات إلى المخزون أولاً')),
      );
      return;
    }
    final quantity = TextEditingController(text: '1');
    final price = TextEditingController(text: (products.first['sell_price'] as num).toString());
    final paid = TextEditingController();
    int? productId = products.first['id'] as int;
    int? customerId;
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('تسجيل عملية بيع'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              DropdownButtonFormField<int>(
                value: productId,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'المنتج'),
                items: products.map((p) => DropdownMenuItem<int>(
                  value: p['id'] as int,
                  child: Text('${p['name']} (المتوفر: ${p['quantity']})', overflow: TextOverflow.ellipsis),
                )).toList(),
                onChanged: (value) {
                  setDialogState(() {
                    productId = value;
                    final p = products.firstWhere((x) => x['id'] == value);
                    price.text = (p['sell_price'] as num).toString();
                  });
                },
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<int?>(
                value: customerId,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'الزبون (اختياري)'),
                items: [
                  const DropdownMenuItem<int?>(value: null, child: Text('بيع نقدي / بدون زبون')),
                  ...customers.map((Customer c) => DropdownMenuItem<int?>(
                    value: c.id, child: Text(c.name, overflow: TextOverflow.ellipsis),
                  )),
                ],
                onChanged: (value) => setDialogState(() => customerId = value),
              ),
              const SizedBox(height: 10),
              TextField(controller: quantity, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'الكمية')),
              const SizedBox(height: 10),
              TextField(controller: price, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'سعر الوحدة (دج)')),
              const SizedBox(height: 10),
              TextField(controller: paid, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'المبلغ المدفوع (اتركه فارغاً إذا لم يُدفع)')),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('إلغاء')),
            FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('تأكيد البيع')),
          ],
        ),
      ),
    );
    double? number(String value) => double.tryParse(value.trim().replaceAll(',', '.'));
    if (ok == true) {
      final q = number(quantity.text);
      final p = number(price.text);
      final cash = paid.text.trim().isEmpty ? 0.0 : number(paid.text);
      if (productId == null || q == null || q <= 0 || p == null || p < 0 || cash == null || cash < 0) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تحقق من الكمية والسعر والمبلغ المدفوع')),
        );
      } else {
        try {
          final id = await AppDatabase.instance.createSale(
            productId: productId!, quantity: q, unitPrice: p,
            customerId: customerId, paid: cash,
          );
          await _reload();
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('تم تسجيل البيع رقم $id وتحديث المخزون')),
            );
            await _shareInvoice(id);
          }
        } catch (error) {
          if (mounted) ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('تعذر تسجيل البيع: $error')),
          );
        }
      }
    }
    quantity.dispose();
    price.dispose();
    paid.dispose();
  }

  Future<void> _shareInvoice(int id) async {
    try {
      final file = await ReportService.createSaleInvoicePdf(id);
      await Share.shareXFiles([XFile(file.path)], text: 'فاتورة بيع رقم $id - دفتر المحل');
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
            _SummaryLine(label: 'إجمالي المبيعات', value: formatMoney(_monthSales)),
            _SummaryLine(label: 'تكلفة البضاعة المباعة', value: formatMoney(_monthCost)),
            _SummaryLine(label: 'مصاريف المحل', value: formatMoney(_monthExpenses)),
            const Divider(),
            _SummaryLine(
              label: 'الربح التقديري بعد المصاريف',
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
                      tooltip: 'مشاركة الفاتورة PDF',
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

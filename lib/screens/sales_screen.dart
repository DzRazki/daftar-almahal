// ignore_for_file: use_build_context_synchronously, deprecated_member_use, curly_braces_in_flow_control_structures

import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import '../db/app_database.dart';
import '../models/customer.dart';
import '../services/report_service.dart';
import '../utils/format.dart';
import 'sales_entry_screen.dart';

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
    final id = await Navigator.push<int>(context, MaterialPageRoute(builder: (_) => const SalesEntryScreen()));
    if (id == null || !mounted) return;
    await _reload();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تم تسجيل الفاتورة رقم $id وتحديث المخزون')));
    await _shareInvoice(id);
  }

  Future<void> _newSaleDialog() async {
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
    final cart = <Map<String, Object?>>[];
    final quantityFocus = FocusNode();
    String? quantityError;
    int? productId = products.first['id'] as int;
    int? customerId;
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) {
          final total = cart.fold<double>(0, (sum, item) =>
            sum + (item['quantity'] as num).toDouble() * (item['unit_price'] as num).toDouble());
          return AlertDialog(
            title: const Text('فاتورة بيع جديدة'),
            content: SizedBox(
              width: 420,
              child: SingleChildScrollView(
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
                        final selected = products.firstWhere((x) => x['id'] == value);
                        price.text = (selected['sell_price'] as num).toString();
                      });
                    },
                  ),
                  const SizedBox(height: 8),
                  Row(children: [
                    Expanded(child: TextField(
                      controller: quantity,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      focusNode: quantityFocus,
                      decoration: InputDecoration(labelText: 'الكمية', hintText: 'أدخل الكمية', errorText: quantityError),
                    )),
                    const SizedBox(width: 8),
                    Expanded(child: TextField(
                      controller: price,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(labelText: 'سعر الوحدة'),
                    )),
                  ]),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: () {
                        final q = double.tryParse(quantity.text.trim().replaceAll(',', '.'));
                        final p = double.tryParse(price.text.trim().replaceAll(',', '.'));
                        if (productId == null || q == null || q <= 0 || p == null || p < 0) {
                          setDialogState(() => quantityError = 'أدخل كمية وسعر وحدة صحيحين');
                          return;
                        }
                        final selected = products.firstWhere((x) => x['id'] == productId);
                        final alreadyAdded = cart
                            .where((item) => item['product_id'] == productId)
                            .fold<double>(0, (sum, item) => sum + (item['quantity'] as num).toDouble());
                        final available = (selected['quantity'] as num).toDouble();
                        if (alreadyAdded + q > available) {
                          setDialogState(() => quantityError = 'المتاح ${available - alreadyAdded} فقط');
                          return;
                        }
                        setDialogState(() {
                          final existingIndex = cart.indexWhere((item) => item['product_id'] == productId);
                          if (existingIndex >= 0) {
                            final existing = cart[existingIndex];
                            cart[existingIndex] = {
                              ...existing,
                              'quantity': (existing['quantity'] as num).toDouble() + q,
                              'unit_price': p,
                            };
                          } else {
                            cart.add({
                              'product_id': productId!,
                              'product_name': selected['name'],
                              'quantity': q,
                              'unit_price': p,
                            });
                          }
                          quantity.clear();
                          quantityError = null;
                        });
                        quantityFocus.requestFocus();
                      },
                      icon: const Icon(Icons.add_shopping_cart),
                      label: const Text('إضافة إلى الفاتورة'),
                    ),
                  ),
                  if (cart.isNotEmpty) ...[
                    const Divider(),
                    ...cart.asMap().entries.map((entry) {
                      final item = entry.value;
                      final line = (item['quantity'] as num).toDouble() * (item['unit_price'] as num).toDouble();
                      return ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text(item['product_name'].toString()),
                        subtitle: Text('${item['quantity']} × ${formatMoney((item['unit_price'] as num).toDouble())}'),
                        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                          Text(formatMoney(line), style: const TextStyle(fontWeight: FontWeight.bold)),
                          IconButton(
                            tooltip: 'حذف من الفاتورة',
                            onPressed: () => setDialogState(() => cart.removeAt(entry.key)),
                            icon: const Icon(Icons.close, size: 18),
                          ),
                        ]),
                      );
                    }),
                    const Divider(),
                    _SummaryLine(label: 'إجمالي الفاتورة', value: formatMoney(total), emphasized: true),
                  ],
                  const SizedBox(height: 8),
                  DropdownButtonFormField<int?>(
                    value: customerId,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'الزبون (اختياري)'),
                    items: [
                      const DropdownMenuItem<int?>(value: null, child: Text('بيع نقدي / بدون زبون')),
                      ...customers.map((Customer customer) => DropdownMenuItem<int?>(
                        value: customer.id, child: Text(customer.name, overflow: TextOverflow.ellipsis),
                      )),
                    ],
                    onChanged: (value) => setDialogState(() => customerId = value),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: paid,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: 'المبلغ المدفوع (اتركه فارغاً إذا لم يُدفع)'),
                  ),
                ]),
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('إلغاء')),
              FilledButton(
                onPressed: cart.isEmpty ? null : () => Navigator.pop(dialogContext, true),
                child: const Text('تأكيد البيع'),
              ),
            ],
          );
        },
      ),
    );
    if (ok == true) {
      final cash = paid.text.trim().isEmpty ? 0.0 : double.tryParse(paid.text.trim().replaceAll(',', '.'));
      if (cash == null || cash < 0) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('أدخل مبلغاً مدفوعاً صحيحاً')),
        );
      } else {
        try {
          final id = await AppDatabase.instance.createSaleCart(
            items: cart, customerId: customerId, paid: cash,
          );
          await _reload();
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('تم تسجيل الفاتورة رقم $id وتحديث المخزون')),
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
    quantityFocus.dispose();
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

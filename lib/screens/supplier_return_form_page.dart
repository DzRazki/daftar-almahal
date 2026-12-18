// ignore_for_file: deprecated_member_use

import '../services/app_locale.dart';
import 'package:flutter/material.dart';
import '../services/app_strings.dart';
import '../db/app_database.dart';

class SupplierReturnFormPage extends StatefulWidget {
  final int supplierId;
  final String supplierName;
  final int? initialInvoiceId;
  SupplierReturnFormPage({super.key, required this.supplierId, required this.supplierName, this.initialInvoiceId});

  @override
  State<SupplierReturnFormPage> createState() => _SupplierReturnFormPageState();
}

class _SupplierReturnLine {
  final int purchaseItemId;
  final String productName;
  final List<Map<String, Object?>> batches;
  final TextEditingController quantity = TextEditingController(text: '1');
  int? batchId;
  _SupplierReturnLine({required this.purchaseItemId, required this.productName, required this.batches}) {
    if (batches.isNotEmpty) batchId = batches.first['id'] as int;
  }
  void dispose() => quantity.dispose();
}

class _SupplierReturnFormPageState extends State<SupplierReturnFormPage> {
  late Future<List<Map<String, Object?>>> _invoices;
  Future<List<Map<String, Object?>>>? _targetInvoices;
  int? _invoiceId;
  Map<String, Object?>? _selectedInvoice;
  List<_SupplierReturnLine> _lines = [];
  String _reason = 'damaged';
  String _settlementMethod = 'cash_refund';
  int? _targetInvoiceId;
  bool _loadingItems = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _invoices = AppDatabase.instance.getPurchaseInvoices(supplierId: widget.supplierId);
    _loadInitialInvoice();
  }

  Future<void> _loadInitialInvoice() async {
    final rows = await _invoices;
    if (rows.isNotEmpty && mounted) {
      final preferred = rows.where((row) => row['id'] == widget.initialInvoiceId).toList();
      await _selectInvoice((preferred.isNotEmpty ? preferred.first : rows.first)['id'] as int, rows: rows);
    }
  }

  Future<void> _selectInvoice(int id, {List<Map<String, Object?>>? rows}) async {
    setState(() {
      _invoiceId = id;
      _selectedInvoice = rows?.firstWhere((row) => row['id'] == id) ?? _selectedInvoice;
      _loadingItems = true;
      _targetInvoiceId = null;
      _targetInvoices = AppDatabase.instance.getSupplierInvoiceBalance(widget.supplierId)
          .then((list) => list.where((row) => (row['id'] as int) > id).toList());
    });
    try {
      final invoiceRows = rows ?? await _invoices;
      final invoice = invoiceRows.firstWhere((row) => row['id'] == id);
      final items = await AppDatabase.instance.getPurchaseInvoiceItems(id);
      final lines = await Future.wait(items.map((item) async {
        final batches = await AppDatabase.instance.getStockBatches(productId: item['product_id'] as int);
        final matching = batches.where((batch) =>
          batch['purchase_item_id'] == item['id'] &&
          (batch['remaining_quantity'] as num).toDouble() > 0).toList();
        return _SupplierReturnLine(
          purchaseItemId: item['id'] as int,
          productName: item['product_name'].toString(),
          batches: matching,
        );
      }));
      if (!mounted) return;
      for (final line in _lines) { line.dispose(); }
      setState(() {
        _selectedInvoice = invoice;
        _lines = lines;
        _loadingItems = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loadingItems = false);
    }
  }

  double _quantity(_SupplierReturnLine line) =>
      double.tryParse(line.quantity.text.trim().replaceAll(',', '.')) ?? 0;

  Future<void> _save() async {
    final selected = _selectedInvoice;
    if (selected == null) return;
    final items = _lines.where((line) => line.batchId != null && _quantity(line) > 0).map((line) => {
      'purchase_item_id': line.purchaseItemId,
      'batch_id': line.batchId,
      'quantity': _quantity(line),
    }).toList();
    if (items.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(AppStrings.current('أدخل كمية مرتجعة واحدة على الأقل'))));
      return;
    }
    setState(() => _saving = true);
    try {
      await AppDatabase.instance.createSupplierReturn(
        invoiceId: _invoiceId!,
        items: items,
        reason: _reason,
        settlementMethod: _settlementMethod,
        settlementInvoiceId: _targetInvoiceId,
        note: 'مرتجع من شاشة المورد',
      );
      if (mounted) { Navigator.pop(context, true); }
    } catch (e) {
      if (mounted) { ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
      ); }
    } finally {
      if (mounted) { setState(() => _saving = false); }
    }
  }

  @override
  void dispose() {
    for (final line in _lines) { line.dispose(); }
    super.dispose();
  }

  
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<String>(
    valueListenable: AppLocale.language,
    builder: (context, language, _) => _buildLocalized(context),
  );
Widget _buildLocalized(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(AppStrings.current('مرتجع إلى المورد'))),
    body: FutureBuilder<List<Map<String, Object?>>>(
      future: _invoices,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) return Center(child: CircularProgressIndicator());
        final invoices = snapshot.data ?? [];
        if (invoices.isEmpty) return Center(child: Text(AppStrings.current('لا توجد فواتير شراء لهذا المورد')));
        return Column(children: [
          Expanded(child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(widget.supplierName, style: Theme.of(context).textTheme.titleMedium),
              SizedBox(height: 10),
              DropdownButtonFormField<int>(
                key: ValueKey(_invoiceId),
                initialValue: _invoiceId,
                isExpanded: true,
                decoration: InputDecoration(labelText: AppStrings.current('فاتورة الشراء الأصلية'), border: OutlineInputBorder()),
                items: invoices.map((row) {
                  final number = row['invoice_number'].toString().isEmpty ? row['id'].toString() : row['invoice_number'].toString();
                  return DropdownMenuItem<int>(value: row['id'] as int, child: Text('فاتورة $number • ${row['status']}'));
                }).toList(),
                onChanged: _loadingItems ? null : (value) { if (value != null) _selectInvoice(value, rows: invoices); },
              ),
              SizedBox(height: 12),
              DropdownButtonFormField<String>(
                key: ValueKey(_reason),
                initialValue: _reason,
                decoration: InputDecoration(labelText: AppStrings.current('سبب المرتجع'), border: OutlineInputBorder()),
                items: [
                  DropdownMenuItem(value: 'damaged', child: Text(AppStrings.current('تالف'))),
                  DropdownMenuItem(value: 'expired', child: Text(AppStrings.current('منتهي الصلاحية'))),
                  DropdownMenuItem(value: 'order_error', child: Text(AppStrings.current('خطأ في الطلب'))),
                  DropdownMenuItem(value: 'other', child: Text(AppStrings.current('سبب آخر'))),
                ],
                onChanged: (value) => setState(() => _reason = value ?? 'other'),
              ),
              SizedBox(height: 14),
              Text('الأصناف والكميات المرتجعة', style: TextStyle(fontWeight: FontWeight.bold)),
              SizedBox(height: 8),
              if (_loadingItems) Center(child: CircularProgressIndicator()),
              if (!_loadingItems && _lines.isEmpty) Text(AppStrings.current('لا توجد أصناف في الفاتورة المحددة')),
              ..._lines.map((line) => Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: Padding(padding: const EdgeInsets.all(12), child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(line.productName, style: TextStyle(fontWeight: FontWeight.bold)),
                    SizedBox(height: 8),
                    if (line.batches.isEmpty)
                      Text(AppStrings.current('لا توجد كمية متبقية من هذا الصنف في الدفعات المرتبطة بالفاتورة'))
                    else
                      DropdownButtonFormField<int>(
                        key: ValueKey(line.batchId),
                        initialValue: line.batchId,
                        isExpanded: true,
                        decoration: InputDecoration(labelText: AppStrings.current('دفعة المخزون'), border: OutlineInputBorder()),
                        items: line.batches.map((batch) => DropdownMenuItem<int>(
                          value: batch['id'] as int,
                          child: Text('المتبقي ${batch['remaining_quantity']} • الصلاحية ${batch['expiry_date'] ?? 'غير محددة'}', overflow: TextOverflow.ellipsis),
                        )).toList(),
                        onChanged: (value) => setState(() => line.batchId = value),
                      ),
                    SizedBox(height: 8),
                    TextField(
                      controller: line.quantity,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(labelText: AppStrings.current('الكمية المرتجعة'), border: OutlineInputBorder()),
                    ),
                  ],
                )),
              )),
              SizedBox(height: 10),
              Text('تسوية قيمة المرتجع', style: TextStyle(fontWeight: FontWeight.bold)),
              SizedBox(height: 6),
              Text(AppStrings.current('يُخصم المرتجع أولاً من مستحقات الفاتورة الأصلية إن وُجدت. وتُسوّى أي زيادة بالطريقة المحددة أدناه.')),
              SizedBox(height: 8),
              DropdownButtonFormField<String>(
                key: ValueKey(_settlementMethod),
                initialValue: _settlementMethod,
                decoration: InputDecoration(labelText: AppStrings.current('طريقة تسوية المبلغ'), border: OutlineInputBorder()),
                items: [
                  DropdownMenuItem(value: 'cash_refund', child: Text(AppStrings.current('استرداد نقدي من المورد'))),
                  DropdownMenuItem(value: 'next_invoice', child: Text(AppStrings.current('خصم من فاتورة شراء لاحقة'))),
                ],
                onChanged: (value) => setState(() => _settlementMethod = value ?? 'cash_refund'),
              ),
              if (_settlementMethod == 'next_invoice') ...[
                SizedBox(height: 8),
                FutureBuilder<List<Map<String, Object?>>>(
                  future: _targetInvoices,
                  builder: (context, targetSnapshot) {
                    final targets = targetSnapshot.data ?? [];
                    return DropdownButtonFormField<int>(
                      key: ValueKey(_targetInvoiceId),
                      initialValue: _targetInvoiceId,
                      isExpanded: true,
                      decoration: InputDecoration(labelText: AppStrings.current('الفاتورة اللاحقة لتطبيق الخصم'), border: OutlineInputBorder()),
                      items: targets.map((row) {
                        final number = row['invoice_number'].toString().isEmpty ? row['id'].toString() : row['invoice_number'].toString();
                        return DropdownMenuItem<int>(value: row['id'] as int, child: Text('فاتورة $number • متبقي ${row['remaining']}', overflow: TextOverflow.ellipsis));
                      }).toList(),
                      onChanged: targets.isEmpty ? null : (value) => setState(() => _targetInvoiceId = value),
                    );
                  },
                ),
              ],
            ],
          )),
          SafeArea(child: Padding(
            padding: const EdgeInsets.all(16),
            child: SizedBox(width: double.infinity, child: FilledButton.icon(
              onPressed: _saving || _loadingItems ? null : _save,
              icon: _saving ? SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : Icon(Icons.assignment_return),
              label: Text(AppStrings.current('تأكيد المرتجع')),
            )),
          )),
        ]);
      },
    ),
  );
}

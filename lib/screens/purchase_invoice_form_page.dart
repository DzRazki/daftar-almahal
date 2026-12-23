// ignore_for_file: deprecated_member_use

import 'dart:async';

import 'package:flutter/material.dart' hide Text;
import '../widgets/auto_text.dart';
import '../services/app_strings.dart';
import '../services/pos_runtime.dart';
import '../utils/format.dart';
import '../db/app_database.dart';
import 'barcode_scanner_page.dart';

class PurchaseInvoiceFormPage extends StatefulWidget {
  final int supplierId;
  final String supplierName;
  final String? initialInvoiceNumber;
  final DateTime? initialInvoiceDate;
  final List<Map<String, Object?>> initialItems;
  PurchaseInvoiceFormPage({
    super.key,
    required this.supplierId,
    required this.supplierName,
    this.initialInvoiceNumber,
    this.initialInvoiceDate,
    this.initialItems = const [],
  });

  @override
  State<PurchaseInvoiceFormPage> createState() => _PurchaseInvoiceFormPageState();
}

class _PurchaseInvoiceLine {
  int? productId;
  final name = TextEditingController();
  final barcode = TextEditingController();
  final quantity = TextEditingController(text: '1');
  final unitCost = TextEditingController();
  final sellPrice = TextEditingController();
  DateTime? expiryDate;
  void dispose() {
    name.dispose(); barcode.dispose(); quantity.dispose(); unitCost.dispose(); sellPrice.dispose();
  }
}

class _PurchaseInvoiceFormPageState extends State<PurchaseInvoiceFormPage> {
  final _invoiceNumber = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  final List<_PurchaseInvoiceLine> _lines = [];
  late Future<List<Map<String, Object?>>> _products;
  bool _saving = false;
  double _tvaRate = 0;

  @override
  void initState() {
    super.initState();
    _products = AppDatabase.instance.getProducts();
    _loadTvaRate();
    _invoiceNumber.text = widget.initialInvoiceNumber ?? '';
    if (widget.initialItems.isEmpty) {
      _lines.add(_PurchaseInvoiceLine());
    } else {
      for (final item in widget.initialItems) {
        final line = _PurchaseInvoiceLine();
        line.name.text = (item['product_name'] ?? '').toString();
        line.quantity.text = (item['quantity'] ?? 1).toString();
        line.unitCost.text = (item['unit_cost'] ?? '').toString();
        // Optional extras an Excel sheet may carry: selling price, barcode, expiry.
        final sale = item['sale_price'];
        if (sale is num) {
          line.sellPrice.text = sale == sale.roundToDouble() ? sale.toInt().toString() : sale.toString();
        }
        line.barcode.text = (item['barcode'] ?? '').toString();
        line.expiryDate = DateTime.tryParse((item['expiry_date'] ?? '').toString());
        _lines.add(line);
      }
    }
    for (final line in _lines) { _attachLineListeners(line); }
  }

  Future<void> _loadTvaRate() async {
    try {
      final profile = await AppDatabase.instance.getStoreProfile();
      final raw = (profile['tvaRate'] ?? '0').toString().trim().replaceAll('%', '').replaceAll(',', '.');
      final rate = (double.tryParse(raw) ?? 0).clamp(0.0, 100.0).toDouble();
      if (mounted) setState(() => _tvaRate = rate);
    } catch (_) {
      if (mounted) setState(() => _tvaRate = 0);
    }
  }

  void _attachLineListeners(_PurchaseInvoiceLine line) {
    line.quantity.addListener(_refreshTotals);
    line.unitCost.addListener(_refreshTotals);
  }

  void _detachLineListeners(_PurchaseInvoiceLine line) {
    line.quantity.removeListener(_refreshTotals);
    line.unitCost.removeListener(_refreshTotals);
  }

  void _refreshTotals() {
    if (mounted) setState(() {});
  }

  double _subtotal() => _lines.fold<double>(0, (sum, line) =>
      sum + (_number(line.quantity) * _number(line.unitCost)));

  double _tvaAmount() => ((_subtotal() * _tvaRate / 100) * 100).roundToDouble() / 100;

  @override
  void dispose() {
    _invoiceNumber.dispose();
    for (final line in _lines) { _detachLineListeners(line); line.dispose(); }
    super.dispose();
  }

  double _number(TextEditingController c) => double.tryParse(c.text.trim().replaceAll(',', '.')) ?? 0;

  Future<void> _scanBarcode(_PurchaseInvoiceLine line) async {
    final value = await Navigator.push<String>(context, MaterialPageRoute(builder: (_) => BarcodeScannerPage()));
    if (value == null || !mounted) return;
    final products = await _products;
    final matches = products.where(
      (product) => (product['barcode'] ?? '').toString().trim() == value,
    ).toList();
    Map<String, Object?>? matchedProduct;
    if (matches.length == 1) {
      matchedProduct = matches.single;
    } else if (matches.length > 1) {
      if (!mounted) return;
      matchedProduct = await showDialog<Map<String, Object?>>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(AppStrings.current('اختر الصنف حسب سعر البيع')),
          content: SizedBox(
            width: double.maxFinite,
            child: ListView(
              shrinkWrap: true,
              children: matches.map((product) => ListTile(
                title: Text(product['name'].toString()),
                subtitle: Text('سعر البيع: ${product['sell_price']}'),
                onTap: () => Navigator.pop(dialogContext, product),
              )).toList(),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, <String, Object?>{'__new_product': true}),
              child: Text(AppStrings.current('إضافة صنف جديد بسعر مختلف')),
            ),
          ],
        ),
      );
      if (matchedProduct == null) return;
    }
    setState(() {
      line.barcode.text = value;
      if (matchedProduct != null && matchedProduct['__new_product'] != true) {
        line.productId = matchedProduct['id'] as int;
        line.name.text = matchedProduct['name'].toString();
        line.unitCost.text = (matchedProduct['buy_price'] as num).toString();
        line.sellPrice.text = (matchedProduct['sell_price'] as num).toString();
      } else {
        line.productId = null;
        line.name.text = matches.isNotEmpty ? matches.first['name'].toString() : '';
        line.sellPrice.clear();
      }
    });
  }

  Future<void> _chooseExpiry(_PurchaseInvoiceLine line) async {
    final now = DateTime.now();
    final selected = await showDatePicker(
      context: context,
      initialDate: line.expiryDate ?? DateTime(now.year + 1, now.month, now.day),
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 20),
      helpText: AppStrings.current('تاريخ انتهاء الصلاحية'),
    );
    if (selected != null) setState(() => line.expiryDate = selected);
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    for (final line in _lines) {
      if (line.productId == null && line.name.text.trim().isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(AppStrings.current('أدخل اسم الصنف الجديد'))));
        return;
      }
    }
    setState(() => _saving = true);
    try {
      final items = _lines.map((line) {
        final item = <String, Object?>{
          'quantity': _number(line.quantity),
          'unit_cost': _number(line.unitCost),
          'expiry_date': line.expiryDate?.toIso8601String().substring(0, 10),
          'barcode': line.barcode.text.trim(),
        };
        if (line.productId != null) {
          item['product_id'] = line.productId;
        } else {
          item['product_name'] = line.name.text.trim();
          item['sell_price'] = _number(line.sellPrice);
        }
        return item;
      }).toList();
      final invoiceId = await AppDatabase.instance.createPurchaseInvoice(
        supplierId: widget.supplierId,
        invoiceNumber: _invoiceNumber.text.trim(),
        receivedAt: widget.initialInvoiceDate,
        items: items,
      );
      unawaited(PosRuntime.afterPurchase(invoiceId));
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _field(TextEditingController controller, String label, {bool decimal = false, bool required = false}) {
    return TextFormField(
      controller: controller,
      keyboardType: decimal ? const TextInputType.numberWithOptions(decimal: true) : TextInputType.text,
      decoration: InputDecoration(labelText: AppStrings.current(label), border: OutlineInputBorder(), isDense: true),
      validator: required ? (value) {
        final parsed = double.tryParse((value ?? '').trim().replaceAll(',', '.'));
        return parsed == null || parsed <= 0 ? AppStrings.current('أدخل قيمة صحيحة') : null;
      } : null,
    );
  }

  Widget _totalRow(String label, double amount, {bool bold = false}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(children: [
      Expanded(child: Text(label, style: TextStyle(fontWeight: bold ? FontWeight.bold : FontWeight.normal))),
      Text('${amount.toStringAsFixed(2)} ${currencyLabel()}', style: TextStyle(fontWeight: bold ? FontWeight.bold : FontWeight.normal)),
    ]),
  );

  Widget _lineCard(int index, _PurchaseInvoiceLine line, List<Map<String, Object?>> products) {
    final isNew = line.productId == null;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(child: Text('الصنف ${index + 1}', style: TextStyle(fontWeight: FontWeight.bold))),
            if (_lines.length > 1) IconButton(onPressed: () => setState(() { final removed = _lines.removeAt(index); _detachLineListeners(removed); removed.dispose(); }), icon: Icon(Icons.delete_outline, color: Colors.red)),
          ]),
          DropdownButtonFormField<int>(
            initialValue: line.productId ?? -1,
            decoration: InputDecoration(labelText: AppStrings.current('اختيار صنف أو إضافة صنف جديد'), border: OutlineInputBorder(), isDense: true),
            items: [
              DropdownMenuItem(value: -1, child: Text(AppStrings.current('+ صنف جديد'))),
              ...products.map((p) => DropdownMenuItem<int>(
                value: p['id'] as int,
                child: Text('${p['name']} — سعر البيع: ${p['sell_price']} ${currencyLabel()}', overflow: TextOverflow.ellipsis),
              )),
            ],
            onChanged: (value) => setState(() => line.productId = value == null || value == -1 ? null : value),
          ),
          if (isNew) ...[
            SizedBox(height: 10),
            _field(line.name, 'اسم الصنف الجديد *', required: false),
            SizedBox(height: 10),
            _field(line.sellPrice, 'سعر البيع (اختياري)', decimal: true),
          ],
          SizedBox(height: 10),
          Row(children: [
            Expanded(child: _field(line.quantity, 'الكمية *', decimal: true, required: true)),
            SizedBox(width: 8),
            Expanded(child: _field(line.unitCost, 'سعر الشراء للوحدة *', decimal: true, required: true)),
          ]),
          SizedBox(height: 10),
          Row(children: [
            Expanded(child: _field(line.barcode, 'الباركود (اختياري)')),
            IconButton(tooltip: AppStrings.current('مسح الباركود بالكاميرا'), onPressed: () => _scanBarcode(line), icon: Icon(Icons.qr_code_scanner)),
          ]),
          SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: () => _chooseExpiry(line),
            icon: Icon(Icons.event),
            label: Text(line.expiryDate == null ? 'تحديد تاريخ الصلاحية (اختياري)' : 'الصلاحية: ${line.expiryDate!.year}-${line.expiryDate!.month.toString().padLeft(2, '0')}-${line.expiryDate!.day.toString().padLeft(2, '0')}'),
          ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(AppStrings.current('فاتورة شراء جديدة'))),
    body: FutureBuilder<List<Map<String, Object?>>>(
      future: _products,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) return Center(child: CircularProgressIndicator());
        if (snapshot.hasError) return Center(child: Text(AppStrings.current('تعذر تحميل الأصناف')));
        final products = snapshot.data ?? [];
        return Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(widget.supplierName, style: Theme.of(context).textTheme.titleMedium),
                  SizedBox(height: 10),
                  TextFormField(controller: _invoiceNumber, decoration: InputDecoration(labelText: AppStrings.current('رقم الفاتورة (اختياري)'), border: OutlineInputBorder())),
                  SizedBox(height: 8),
                  Text('تُسجّل الفاتورة غير مخلصة، ويتم تسديدها لاحقاً من قسم المصاريف.', style: TextStyle(color: Colors.deepOrange)),
                ]),
              )),
              if (widget.initialItems.isNotEmpty)
                Card(
                  color: Color(0xFFEAF4EF),
                  child: Padding(
                    padding: EdgeInsets.all(12),
                    child: Text(AppStrings.current('تم إدراج البيانات المقروءة من الصورة كاقتراحات. راجع أسماء الأصناف والكميات وأسعار الشراء قبل الحفظ.')),
                  ),
                ),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Text(AppStrings.current('ملخص فاتورة الشراء'), style: TextStyle(fontWeight: FontWeight.bold)),
                    SizedBox(height: 8),
                    _totalRow(AppStrings.current('المجموع قبل الضريبة'), _subtotal()),
                    _totalRow('${AppStrings.current('TVA')} (${_tvaRate.toStringAsFixed(_tvaRate == _tvaRate.truncateToDouble() ? 0 : 2)}%)', _tvaAmount()),
                    Divider(),
                    _totalRow(AppStrings.current('الإجمالي بعد الضريبة'), _subtotal() + _tvaAmount(), bold: true),
                    if (_tvaRate <= 0)
                      Text(AppStrings.current('نسبة TVA غير مضبوطة في معلومات المتجر؛ لن تُضاف ضريبة حتى تحفظ النسبة.'), style: TextStyle(color: Colors.deepOrange, fontSize: 12)),
                  ]),
                ),
              ),
              SizedBox(height: 12),
              ...List.generate(_lines.length, (i) => _lineCard(i, _lines[i], products)),
              OutlinedButton.icon(
                onPressed: () => setState(() { final line = _PurchaseInvoiceLine(); _attachLineListeners(line); _lines.add(line); }),
                icon: Icon(Icons.add),
                label: Text(AppStrings.current('إضافة صنف آخر')),
              ),
              SizedBox(height: 18),
              FilledButton.icon(
                onPressed: _saving ? null : _save,
                icon: _saving ? SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : Icon(Icons.save),
                label: Text(AppStrings.current('حفظ فاتورة الشراء')),
              ),
            ],
          ),
        );
      },
    ),
  );
}

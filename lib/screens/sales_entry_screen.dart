// ignore_for_file: deprecated_member_use, prefer_interpolation_to_compose_strings

import '../services/app_locale.dart';
import 'package:flutter/material.dart';
import '../services/app_strings.dart';
import '../db/app_database.dart';
import '../models/customer.dart';
import '../utils/format.dart';
import '../widgets/entry_form_page.dart';
import 'barcode_scanner_page.dart';

class SalesEntryScreen extends StatefulWidget {
  SalesEntryScreen({super.key});
  @override
  State<SalesEntryScreen> createState() => _SalesEntryScreenState();
}
class _SalesEntryScreenState extends State<SalesEntryScreen> {
  List<Map<String, Object?>> products = [];
  List<Customer> customers = [];
  final quantity = TextEditingController(text: '1');
  final price = TextEditingController();
  final paid = TextEditingController();
  final focus = FocusNode();
  final cart = <Map<String, Object?>>[];
  final Map<int, TextEditingController> _cartQuantityControllers = {};
  int? productId, customerId;
  String? error;
  bool loading = true, saving = false;

  @override
  void initState() { super.initState(); _load(); }
  Future<void> _load() async {
    try {
      final data = await Future.wait([AppDatabase.instance.getProducts(), AppDatabase.instance.getCustomers()]);
      if (!mounted) return;
      setState(() {
        products = data[0] as List<Map<String, Object?>>;
        customers = data[1] as List<Customer>;
        if (products.isNotEmpty) {
          productId = products.first['id'] as int;
          price.text = (products.first['sell_price'] as num).toString();
        }
        loading = false;
      });
    } catch (e) {
      if (mounted) setState(() { loading = false; error = 'تعذر تحميل البيانات: $e'; });
    }
  }
  double get total => cart.fold(0, (s, x) => s + (x['quantity'] as num).toDouble() * (x['unit_price'] as num).toDouble());

  Future<void> _scanProductBarcode() async {
    final scanned = await Navigator.push<List<String>>(
      context,
      MaterialPageRoute(builder: (_) => BarcodeScannerPage(continuous: true)),
    );
    if (scanned == null || !mounted) return;
    for (final code in scanned) {
      if (!mounted) return;
      final matches = products.where((product) => (product['barcode'] ?? '').toString().trim() == code);
      if (matches.isEmpty) {
        setState(() => error = 'الباركود ' + code + ' غير مسجل.');
        final add = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: Text(AppStrings.current('باركود غير مسجل')),
            content: Text('الباركود ' + code + ' غير مسجل. هل تريد إضافة منتج جديد وربط هذا الباركود به الآن؟'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(AppStrings.current('تجاهل'))),
              FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: Text(AppStrings.current('إضافة منتج'))),
            ],
          ),
        );
        if (add == true && mounted) {
          await _addProductForBarcode(code);
          if (mounted && productId != null) _add();
        }
        continue;
      }
      final product = matches.first;
      setState(() {
        productId = product['id'] as int;
        price.text = (product['sell_price'] as num).toString();
        quantity.text = '1';
        error = null;
      });
      _add();
    }
  }

  void _changeCartQuantity(int id, String value) {
    final parsed = double.tryParse(value.trim().replaceAll(',', '.'));
    if (parsed == null || parsed <= 0) return;
    final product = products.firstWhere((p) => p['id'] == id);
    final available = (product['quantity'] as num).toDouble();
    if (parsed > available) {
      setState(() => error = 'الكمية المتاحة من ' + product['name'].toString() + ' هي ' + available.toString() + ' فقط');
      return;
    }
    setState(() {
      final index = cart.indexWhere((item) => item['product_id'] == id);
      if (index >= 0) {
        cart[index] = {...cart[index], 'quantity': parsed};
        error = null;
      }
    });
  }

  void _finishCartQuantityEdit(int id) {
    final controller = _cartQuantityControllers[id];
    if (controller == null) return;
    final parsed = double.tryParse(controller.text.trim().replaceAll(',', '.'));
    final index = cart.indexWhere((item) => item['product_id'] == id);
    if (index < 0) return;
    final current = (cart[index]['quantity'] as num).toDouble();
    final product = products.firstWhere((p) => p['id'] == id);
    final available = (product['quantity'] as num).toDouble();
    if (parsed == null || parsed <= 0 || parsed > available) {
      controller.text = current.toStringAsFixed(current.truncateToDouble() == current ? 0 : 2);
      setState(() => error = 'أدخل كمية صحيحة لا تتجاوز المتوفر (' + available.toString() + ')');
    }
  }

  Future<void> _addProductForBarcode(String code) async {
    final name = TextEditingController();
    final buy = TextEditingController(text: '0');
    final sell = TextEditingController();
    final quantity = TextEditingController(text: '0');
    int? createdId;
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => EntryFormPage(
          title: 'إضافة منتج بالباركود',
          subtitle: 'أدخل بيانات المنتج وسيتم ربطه بالباركود الممسوح',
          icon: Icons.qr_code_scanner,
          fields: [
            TextField(controller: name, decoration: InputDecoration(labelText: AppStrings.current('اسم المنتج *'), border: OutlineInputBorder())),
            TextField(controller: buy, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: AppStrings.current('سعر الشراء'), border: OutlineInputBorder())),
            TextField(controller: sell, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: AppStrings.current('سعر البيع *'), border: OutlineInputBorder())),
            TextField(controller: quantity, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: AppStrings.current('الكمية الافتتاحية'), border: OutlineInputBorder())),
            TextFormField(initialValue: code, readOnly: true, decoration: InputDecoration(labelText: AppStrings.current('الباركود المرتبط'), border: OutlineInputBorder())),
          ],
          onSave: () async {
            double parse(TextEditingController c) => double.tryParse(c.text.trim().replaceAll(',', '.')) ?? -1;
            final buyPrice = parse(buy);
            final sellPrice = parse(sell);
            final openingQuantity = parse(quantity);
            if (name.text.trim().isEmpty || buyPrice < 0 || sellPrice <= 0 || openingQuantity < 0) return false;
            createdId = await AppDatabase.instance.saveProduct({
              'name': name.text.trim(),
              'category': '',
              'barcode': code,
              'buy_price': buyPrice,
              'sell_price': sellPrice,
              'quantity': openingQuantity,
              'min_quantity': 0.0,
            });
            return true;
          },
        ),
      ),
    );
    name.dispose();
    buy.dispose();
    sell.dispose();
    quantity.dispose();
    if (saved != true || createdId == null || !mounted) return;
    final refreshed = await AppDatabase.instance.getProducts();
    if (!mounted) return;
    final created = refreshed.firstWhere((product) => product['id'] == createdId);
    setState(() {
      products = refreshed;
      productId = createdId;
      price.text = (created['sell_price'] as num).toString();
      error = null;
    });
  }

  void _add() {
    final q = double.tryParse(quantity.text.trim().replaceAll(',', '.'));
    final p = double.tryParse(price.text.trim().replaceAll(',', '.'));
    if (productId == null || q == null || q <= 0 || p == null || p < 0) {
      setState(() => error = 'أدخل كمية وسعر وحدة صحيحين'); return;
    }
    final product = products.firstWhere((x) => x['id'] == productId);
    final used = cart.where((x) => x['product_id'] == productId).fold<double>(0, (s, x) => s + (x['quantity'] as num).toDouble());
    final available = (product['quantity'] as num).toDouble();
    if (used + q > available) { setState(() => error = 'الكمية المتاحة ${available-used} فقط'); return; }
    setState(() {
      final i = cart.indexWhere((x) => x['product_id'] == productId);
      if (i >= 0) {
        final old = cart[i];
        final nextQuantity = (old['quantity'] as num).toDouble() + q;
        cart[i] = {...old, 'quantity': nextQuantity, 'unit_price': p};
        _cartQuantityControllers[productId!]!.text = nextQuantity.toStringAsFixed(nextQuantity.truncateToDouble() == nextQuantity ? 0 : 2);
      } else {
        cart.add({'product_id': productId!, 'product_name': product['name'], 'quantity': q, 'unit_price': p});
        _cartQuantityControllers[productId!] = TextEditingController(text: q.toStringAsFixed(q.truncateToDouble() == q ? 0 : 2));
      }
      quantity.text = '1'; error = null;
    });
    focus.requestFocus();
  }
  Future<void> _save() async {
    if (cart.isEmpty || saving) return;
    final cash = paid.text.trim().isEmpty ? 0.0 : double.tryParse(paid.text.trim().replaceAll(',', '.'));
    if (cash == null || cash < 0) { setState(() => error = 'أدخل مبلغاً مدفوعاً صحيحاً'); return; }
    setState(() { saving = true; error = null; });
    try {
      final id = await AppDatabase.instance.createSaleCart(items: cart, customerId: customerId, paid: cash);
      if (mounted) Navigator.pop(context, id);
    } catch (e) {
      if (mounted) setState(() { saving = false; error = 'تعذر تسجيل البيع: $e'; });
    }
  }
  @override
  void dispose() { quantity.dispose(); price.dispose(); paid.dispose(); focus.dispose(); for (final c in _cartQuantityControllers.values) { c.dispose(); } super.dispose(); }

  
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<String>(
    valueListenable: AppLocale.language,
    builder: (context, language, _) => _buildLocalized(context),
  );
Widget _buildLocalized(BuildContext context) {
    if (loading) return Scaffold(body: Center(child: CircularProgressIndicator()));
    return Scaffold(
      backgroundColor: Color(0xFFF3F5F2),
      appBar: AppBar(title: Text(AppStrings.current('فاتورة بيع جديدة')), backgroundColor: Color(0xFF064B3B), foregroundColor: Colors.white, actions: [IconButton(tooltip: AppStrings.current('مسح باركود المنتج'), onPressed: _scanProductBarcode, icon: Icon(Icons.qr_code_scanner))]),
      body: products.isEmpty ? Center(child: Text(AppStrings.current('أضف منتجات إلى المخزون أولاً'))) :
      ListView(padding: const EdgeInsets.all(16), children: [
        _card('إضافة المنتجات', Icons.add_shopping_cart, [
          DropdownButtonFormField<int>(value: productId, isExpanded: true, decoration: InputDecoration(labelText: AppStrings.current('المنتج')),
            items: products.map((p) => DropdownMenuItem<int>(value: p['id'] as int, child: Text('${p['name']} (المتوفر: ${p['quantity']})', overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) {
              if (v == null) return;
              setState(() {
                productId = v;
                final p = products.firstWhere((x) => x['id'] == v);
                price.text = (p['sell_price'] as num).toString();
                error = null;
              });
              _add();
            }),
          SizedBox(height: 12),
          Row(children: [
            Expanded(child: TextField(controller: quantity, focusNode: focus, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: AppStrings.current('الكمية')))),
            SizedBox(width: 10),
            Expanded(child: TextField(controller: price, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: AppStrings.current('سعر الوحدة')))),
          ]),
          SizedBox(height: 8),
          Text('اختر المنتج لإضافته مباشرة إلى الفاتورة، أو امسح QR / الباركود من أعلى الشاشة.', style: TextStyle(color: Colors.black54, fontSize: 12)),
        ]),
        SizedBox(height: 14),
        _card('محتويات الفاتورة', Icons.receipt_long, [
          if (cart.isEmpty) Text('لم تتم إضافة منتجات بعد', textAlign: TextAlign.center)
          else ...cart.asMap().entries.map((e) {
            final x = e.value;
            final line = (x['quantity'] as num).toDouble() * (x['unit_price'] as num).toDouble();
            final id = x['product_id'] as int;
            final quantityController = _cartQuantityControllers.putIfAbsent(
              id,
              () => TextEditingController(text: (x['quantity'] as num).toString()),
            );
            return ListTile(contentPadding: EdgeInsets.zero, title: Text(x['product_name'].toString()),
              subtitle: Row(children: [
                Text(AppStrings.current('الكمية: ')),
                SizedBox(
                  width: 76,
                  child: TextField(
                    key: ValueKey('cart-quantity-' + id.toString()),
                    controller: quantityController,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    textAlign: TextAlign.center,
                    decoration: InputDecoration(isDense: true, contentPadding: EdgeInsets.symmetric(horizontal: 6, vertical: 7), border: OutlineInputBorder()),
                    onChanged: (value) => _changeCartQuantity(id, value),
                    onSubmitted: (_) => _finishCartQuantityEdit(id),
                    onEditingComplete: () => _finishCartQuantityEdit(id),
                  ),
                ),
                SizedBox(width: 8),
                Text('× ' + formatMoney((x['unit_price'] as num).toDouble())),
              ]),
              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                Text(formatMoney(line), style: TextStyle(fontWeight: FontWeight.bold)),
                IconButton(tooltip: AppStrings.current('حذف المنتج'), onPressed: () => setState(() {
                  cart.removeAt(e.key);
                  _cartQuantityControllers.remove(id)?.dispose();
                }), icon: Icon(Icons.close, color: Colors.red)),
              ]));
          }),
          Divider(),
          Divider(),
          Row(children: [Expanded(child: Text('الإجمالي', style: TextStyle(fontWeight: FontWeight.w900))), Text(formatMoney(total), style: TextStyle(fontWeight: FontWeight.w900, color: Color(0xFF08764F)))]),
        ]),
        SizedBox(height: 14),
        _card('بيانات الدفع', Icons.payments_outlined, [
          DropdownButtonFormField<int?>(value: customerId, isExpanded: true, decoration: InputDecoration(labelText: AppStrings.current('الزبون (اختياري)')),
            items: [DropdownMenuItem<int?>(value: null, child: Text(AppStrings.current('بيع نقدي / بدون زبون'))), ...customers.map((c) => DropdownMenuItem<int?>(value: c.id, child: Text(c.name)))],
            onChanged: (v) => setState(() => customerId = v)),
          SizedBox(height: 12),
          TextField(controller: paid, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: AppStrings.current('المبلغ المدفوع'), helperText: 'من إجمالي الفاتورة ${formatMoney(total)} - اتركه فارغاً إذا لم يُدفع شيء')),
        ]),
        if (error != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(error!, style: TextStyle(color: Colors.red))),
        SizedBox(height: 18),
        SizedBox(height: 54, child: FilledButton.icon(onPressed: saving || cart.isEmpty ? null : _save,
          icon: saving ? SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : Icon(Icons.check_circle),
          label: Text(saving ? 'جارٍ تسجيل البيع...' : 'تأكيد البيع وحفظ الفاتورة'))),
      ]),
    );
  }
  Widget _card(String title, IconData icon, List<Widget> children) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20),
      boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .05), blurRadius: 12, offset: Offset(0, 4))]),
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [Icon(icon, color: Color(0xFF08764F)), SizedBox(width: 8), Text(title, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900))]),
      SizedBox(height: 14), ...children,
    ]),
  );
}

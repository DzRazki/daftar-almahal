// ignore_for_file: use_build_context_synchronously, deprecated_member_use
import 'dart:async';

import 'package:flutter/material.dart';

import '../services/app_strings.dart';
import '../services/pos_backend.dart';
import '../services/pos_cart.dart';
import '../services/pos_runtime.dart';
import '../services/pos_session.dart';
import '../services/pos_store.dart';
import '../services/pos_sync.dart';
import 'barcode_scanner_page.dart';

String _t(String arabic) => AppStrings.current(arabic);
String _money(num v) => v.toStringAsFixed(2);

/// شاشة البيع عبر المركز: الأسعار من الخادم، والمخزون يُخصم مركزياً، وتعمل دون إنترنت بشروط.
class PosSellScreen extends StatefulWidget {
  const PosSellScreen({super.key});
  @override
  State<PosSellScreen> createState() => _PosSellScreenState();
}

class _PosSellScreenState extends State<PosSellScreen> {
  final _search = TextEditingController();
  final _paid = TextEditingController();
  final _cart = PosCart();
  PosStore? _store;
  PosSync? _sync;
  List<Map<String, Object?>> _results = [];
  List<Map<String, dynamic>> _posList = [];
  String? _posId;
  String? _customerId;
  String? _customerName;
  bool _busy = false;
  String? _error;

  PosSession? get _session => PosSessionStore.instance.session.value;

  @override
  void initState() {
    super.initState();
    unawaited(_init());
  }

  @override
  void dispose() {
    _search.dispose();
    _paid.dispose();
    super.dispose();
  }

  Future<void> _init() async {
    final sync = await PosRuntime.start();
    _sync = sync;
    _store = sync.store;
    if (await sync.store.catalogCount() == 0) {
      await sync.syncAll().catchError((_) {});
    }
    if (_session?.isAdmin == true) {
      try {
        _posList = (await PosBackend.instance.listPos()).where((p) => p['active'] == true).toList();
        if (_posList.isNotEmpty) _posId = _posList.first['id'] as String;
      } catch (_) {}
    }
    await _runSearch();
  }

  Future<void> _runSearch() async {
    final store = _store;
    if (store == null) return;
    final rows = await store.searchProducts(_search.text);
    if (mounted) setState(() => _results = rows);
  }

  Future<void> _scan() async {
    final scanned = await Navigator.push<List<String>>(
      context,
      MaterialPageRoute(builder: (_) => const BarcodeScannerPage(continuous: true)),
    );
    final store = _store;
    if (scanned == null || store == null) return;
    for (final code in scanned) {
      final p = await store.productByBarcode(code);
      if (p == null) {
        if (mounted) setState(() => _error = '${_t('الباركود غير مسجل')}: $code');
      } else {
        _addProduct(p);
      }
    }
  }

  void _addProduct(Map<String, Object?> p) {
    setState(() {
      _error = null;
      _cart.add(p['id'] as String, p['name'] as String, (p['sale_price'] as num).toDouble());
      _paid.text = '';
    });
  }

  Future<void> _pickCustomer() async {
    final store = _store;
    if (store == null) return;
    final picked = await showDialog<Map<String, Object?>>(
      context: context,
      builder: (_) => _CustomerPicker(store: store),
    );
    if (picked != null && mounted) {
      setState(() {
        _customerId = picked['id'] as String;
        _customerName = picked['name'] as String;
      });
    }
  }

  Future<void> _checkout() async {
    final session = _session;
    final sync = _sync;
    if (session == null || sync == null || _cart.isEmpty) return;
    final total = _cart.total;
    final paid = _paid.text.trim().isEmpty
        ? total
        : double.tryParse(_paid.text.trim().replaceAll(',', '.'));
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (paid == null) throw ArgumentError(_t('المبلغ المدفوع غير صالح'));
      final out = await sync.checkout(
        session: session,
        cart: _cart,
        posId: _posId,
        customerId: _customerId,
        paid: paid,
      );
      if (!mounted) return;
      final message = out.queued
          ? _t('حُفظ البيع وسيُرسل عند توفر الإنترنت')
          : '${_t('تم البيع')} ${out.saleNo ?? ''}';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
      setState(() {
        _cart.clear();
        _customerId = null;
        _customerName = null;
        _paid.text = '';
      });
      await _runSearch();
    } on PosOfflineBlockedException catch (e) {
      if (mounted) setState(() => _error = e.reason);
    } on PosRejectedException catch (e) {
      final message = e.message.startsWith('insufficient_stock')
          ? '${_t('المخزون غير كاف')}: ${e.message.split(':').skip(1).join(':').trim()}'
          : e.message;
      if (mounted) setState(() => _error = message);
      unawaited(_sync?.pull().catchError((_) => false) ?? Future.value(false));
    } on ArgumentError catch (e) {
      if (mounted) setState(() => _error = e.message.toString());
    } catch (e) {
      if (mounted) setState(() => _error = _t('تعذر إتمام البيع'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final sync = _sync;
    return Scaffold(
      appBar: AppBar(
        title: Text(_t('نقطة البيع')),
        actions: [
          if (sync != null)
            ValueListenableBuilder<int>(
              valueListenable: sync.pending,
              builder: (_, n, __) => n == 0
                  ? const SizedBox.shrink()
                  : Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: Chip(label: Text('${_t('بانتظار الإرسال')}: $n')),
                    ),
            ),
          IconButton(
            icon: const Icon(Icons.sync),
            onPressed: sync == null
                ? null
                : () async {
                    await sync.syncAll().catchError((_) {});
                    await _runSearch();
                  },
          ),
        ],
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: Row(children: [
            Expanded(
              child: TextField(
                controller: _search,
                onChanged: (_) => _runSearch(),
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search),
                  hintText: _t('ابحث بالاسم أو الباركود'),
                ),
              ),
            ),
            IconButton(icon: const Icon(Icons.qr_code_scanner), onPressed: _scan),
          ]),
        ),
        if (_session?.isAdmin == true && _posList.isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: DropdownButtonFormField<String>(
              value: _posId,
              decoration: InputDecoration(labelText: _t('نقطة البيع')),
              items: [
                for (final p in _posList)
                  DropdownMenuItem(value: p['id'] as String, child: Text('${p['code']} - ${p['name']}')),
              ],
              onChanged: (v) => setState(() => _posId = v),
            ),
          ),
        Expanded(
          flex: 3,
          child: ListView.builder(
            itemCount: _results.length,
            itemBuilder: (_, i) {
              final p = _results[i];
              return ListTile(
                dense: true,
                title: Text(p['name'] as String),
                subtitle: Text('${_t('المخزون')}: ${p['stock_qty']}'),
                trailing: Text(_money(p['sale_price'] as num)),
                onTap: () => _addProduct(p),
              );
            },
          ),
        ),
        const Divider(height: 1),
        Expanded(
          flex: 3,
          child: ListView(children: [
            for (final line in _cart.lines)
              ListTile(
                dense: true,
                title: Text(line.name),
                subtitle: Text('${_money(line.unitPrice)} × ${line.qty}'),
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  IconButton(
                      icon: const Icon(Icons.remove_circle_outline),
                      onPressed: () => setState(() => _cart.setQty(line.productId, line.qty - 1))),
                  Text(_money(line.lineTotal)),
                  IconButton(
                      icon: const Icon(Icons.add_circle_outline),
                      onPressed: () => setState(() => _cart.setQty(line.productId, line.qty + 1))),
                ]),
              ),
          ]),
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Text(_error!, style: const TextStyle(color: Colors.red)),
          ),
        Padding(
          padding: const EdgeInsets.all(12),
          child: Column(children: [
            Row(children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _pickCustomer,
                  icon: const Icon(Icons.person_outline),
                  label: Text(_customerName ?? _t('زبون (اختياري)')),
                ),
              ),
              if (_customerId != null)
                IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => setState(() {
                          _customerId = null;
                          _customerName = null;
                        })),
            ]),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(
                child: TextField(
                  controller: _paid,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(labelText: _t('المدفوع (اتركه فارغاً للدفع الكامل)')),
                ),
              ),
              const SizedBox(width: 12),
              FilledButton(
                onPressed: _busy || _cart.isEmpty ? null : _checkout,
                child: Text('${_t('بيع')} ${_money(_cart.total)}'),
              ),
            ]),
          ]),
        ),
      ]),
    );
  }
}

class _CustomerPicker extends StatefulWidget {
  const _CustomerPicker({required this.store});
  final PosStore store;
  @override
  State<_CustomerPicker> createState() => _CustomerPickerState();
}

class _CustomerPickerState extends State<_CustomerPicker> {
  final _q = TextEditingController();
  List<Map<String, Object?>> _rows = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final rows = await widget.store.searchCustomers(_q.text);
    if (mounted) setState(() => _rows = rows);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(_t('اختر زبوناً')),
      content: SizedBox(
        width: double.maxFinite,
        height: 360,
        child: Column(children: [
          TextField(controller: _q, onChanged: (_) => _load(), decoration: InputDecoration(hintText: _t('بحث'))),
          Expanded(
            child: ListView(children: [
              for (final c in _rows)
                ListTile(
                  title: Text(c['name'] as String),
                  subtitle: Text('${_t('الدين')}: ${_money(c['balance'] as num)}'),
                  onTap: () => Navigator.pop(context, c),
                ),
            ]),
          ),
        ]),
      ),
    );
  }
}

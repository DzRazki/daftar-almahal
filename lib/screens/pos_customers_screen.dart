// ignore_for_file: use_build_context_synchronously, deprecated_member_use
import 'dart:async';

import 'package:flutter/material.dart';

import '../services/app_strings.dart';
import '../services/pos_backend.dart' show PosBackendUser;
import '../services/pos_runtime.dart';
import '../services/pos_session.dart';
import '../services/pos_store.dart';
import '../services/pos_sync.dart';
import 'pos_mode_screen.dart' show posErrorText;

String _t(String arabic) => AppStrings.current(arabic);

/// الزبائن وديونهم في وضع نقاط البيع: بحث، إضافة زبون، وتسجيل تسديد (يعمل دون إنترنت).
class PosCustomersScreen extends StatefulWidget {
  const PosCustomersScreen({super.key});
  @override
  State<PosCustomersScreen> createState() => _PosCustomersScreenState();
}

class _PosCustomersScreenState extends State<PosCustomersScreen> {
  final _q = TextEditingController();
  PosStore? _store;
  PosSync? _sync;
  List<Map<String, Object?>> _rows = [];

  PosSession? get _session => PosSessionStore.instance.session.value;

  @override
  void initState() {
    super.initState();
    unawaited(_init());
  }

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  Future<void> _init() async {
    final sync = await PosRuntime.start();
    _sync = sync;
    _store = sync.store;
    if (mounted) setState(() {});
    await _load();
  }

  Future<void> _load() async {
    final store = _store;
    if (store == null) return;
    final rows = await store.searchCustomers(_q.text);
    if (mounted) setState(() => _rows = rows);
  }

  void _snack(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> _addCustomer() async {
    final name = TextEditingController();
    final phone = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(_t('زبون جديد')),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: name, decoration: InputDecoration(labelText: _t('الاسم'))),
          TextField(
              controller: phone,
              keyboardType: TextInputType.phone,
              decoration: InputDecoration(labelText: _t('الهاتف'))),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(_t('إلغاء'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(_t('حفظ'))),
        ],
      ),
    );
    final session = _session;
    final sync = _sync;
    if (ok == true && session != null && sync != null && name.text.trim().isNotEmpty) {
      try {
        final userId = _currentUserId();
        await sync.createCustomer(
            session: session, userId: userId, name: name.text, phone: phone.text);
        await _load();
      } catch (e) {
        _snack(posErrorText(e));
      }
    }
    name.dispose();
    phone.dispose();
  }

  String _currentUserId() {
    final id = _session?.userId ?? PosBackendUser.currentId;
    if (id == null) throw StateError('no user');
    return id;
  }

  Future<void> _pay(Map<String, Object?> customer) async {
    final amount = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${_t('تسديد')} - ${customer['name']}'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('${_t('الدين الحالي')}: ${(customer['balance'] as num).toStringAsFixed(2)}'),
          TextField(
              controller: amount,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(labelText: _t('المبلغ'))),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(_t('إلغاء'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(_t('تسجيل'))),
        ],
      ),
    );
    final value = double.tryParse(amount.text.trim().replaceAll(',', '.'));
    amount.dispose();
    final session = _session;
    final sync = _sync;
    if (ok != true || session == null || sync == null) return;
    if (value == null || value <= 0) {
      _snack(_t('مبلغ غير صالح'));
      return;
    }
    try {
      final sent = await sync.recordPayment(
          session: session, customerId: customer['id'] as String, amount: value);
      _snack(sent ? _t('تم تسجيل التسديد') : _t('حُفظ التسديد وسيُرسل عند توفر الإنترنت'));
      await _load();
    } on ArgumentError catch (e) {
      _snack(e.message.toString());
    } catch (e) {
      _snack(posErrorText(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(_t('الزبائن'))),
      floatingActionButton: FloatingActionButton(
        onPressed: _addCustomer,
        child: const Icon(Icons.person_add_alt),
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: TextField(
            controller: _q,
            onChanged: (_) => _load(),
            decoration: InputDecoration(prefixIcon: const Icon(Icons.search), hintText: _t('بحث')),
          ),
        ),
        Expanded(
          child: ListView(children: [
            for (final c in _rows)
              ListTile(
                title: Text(c['name'] as String),
                subtitle: Text(
                    '${c['phone'] ?? ''}${c['pending'] == 1 ? '  •  ${_t('بانتظار الإرسال')}' : ''}'),
                trailing: Text((c['balance'] as num).toStringAsFixed(2),
                    style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: (c['balance'] as num) > 0 ? Colors.red : Colors.green)),
                onTap: (c['balance'] as num) > 0 ? () => _pay(c) : null,
              ),
          ]),
        ),
      ]),
    );
  }
}

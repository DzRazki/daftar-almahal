// ignore_for_file: deprecated_member_use
import 'dart:async';

import 'package:flutter/material.dart';

import '../services/app_strings.dart';
import '../services/pos_runtime.dart';
import '../services/pos_store.dart';

String _t(String arabic) => AppStrings.current(arabic);

/// مبيعات هذه النقطة: المتزامنة، وبانتظار الإرسال، والمرفوضة مع السبب.
class PosSalesScreen extends StatefulWidget {
  const PosSalesScreen({super.key});
  @override
  State<PosSalesScreen> createState() => _PosSalesScreenState();
}

class _PosSalesScreenState extends State<PosSalesScreen> {
  PosStore? _store;
  List<Map<String, Object?>> _rows = [];

  @override
  void initState() {
    super.initState();
    unawaited(_init());
  }

  Future<void> _init() async {
    final sync = await PosRuntime.start();
    _store = sync.store;
    await sync.syncAll().catchError((_) {});
    await _load();
  }

  Future<void> _load() async {
    final store = _store;
    if (store == null) return;
    final rows = await store.listSales();
    if (mounted) setState(() => _rows = rows);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(_t('فواتير النقطة'))),
      body: RefreshIndicator(
        onRefresh: () async {
          await PosRuntime.start().then((s) => s.syncAll()).catchError((_) {});
          await _load();
        },
        child: ListView(children: [
          if (_rows.isEmpty) Padding(padding: const EdgeInsets.all(24), child: Text(_t('لا توجد فواتير'))),
          for (final s in _rows) _tile(s),
        ]),
      ),
    );
  }

  Widget _tile(Map<String, Object?> s) {
    final failed = s['failed'] == 1;
    final synced = s['synced'] == 1;
    final status = failed
        ? _t('مرفوضة')
        : synced
            ? _t('مرسلة')
            : _t('بانتظار الإرسال');
    final color = failed ? Colors.red : (synced ? Colors.green : Colors.orange);
    final no = (s['sale_no'] as String?) ?? _t('رقم مؤقت');
    final note = s['note'] as String?;
    return ListTile(
      title: Text('$no  -  ${(s['total'] as num).toStringAsFixed(2)}'),
      subtitle: Text('${s['created_at']}${note == null ? '' : '\n$note'}'),
      isThreeLine: note != null,
      trailing: Text(status, style: TextStyle(color: color, fontWeight: FontWeight.bold)),
    );
  }
}

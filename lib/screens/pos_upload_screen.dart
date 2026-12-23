// ignore_for_file: use_build_context_synchronously, deprecated_member_use
import 'package:flutter/material.dart';

import '../db/app_database.dart';
import '../services/app_strings.dart';
import '../services/pos_runtime.dart';
import '../services/pos_session.dart';
import '../services/pos_snapshot.dart';
import 'pos_mode_screen.dart' show posErrorText;

String _t(String arabic) => AppStrings.current(arabic);

/// رفع بيانات المتجر الحالية إلى المركز مرة واحدة: معاينة ثم رفع ثم مقارنة الأرقام.
class PosUploadScreen extends StatefulWidget {
  const PosUploadScreen({super.key});
  @override
  State<PosUploadScreen> createState() => _PosUploadScreenState();
}

class _PosUploadScreenState extends State<PosUploadScreen> {
  LocalSnapshot? _snapshot;
  UploadReport? _report;
  String? _error;
  bool _busy = false;
  double _progress = 0;

  @override
  void initState() {
    super.initState();
    _preview();
  }

  Future<void> _preview() async {
    try {
      final db = await AppDatabase.instance.database;
      final snap = await buildLocalSnapshot(db);
      if (mounted) setState(() => _snapshot = snap);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  Future<void> _upload() async {
    final session = PosSessionStore.instance.session.value;
    final snap = _snapshot;
    if (session == null || !session.isAdmin || snap == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(_t('تأكيد الرفع')),
        content: Text(_t(
            'سيُرفع المخزون والزبائن إلى المركز. الأصناف الموجودة في المركز لا يتغير مخزونها. هل تريد المتابعة؟')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(_t('إلغاء'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(_t('رفع'))),
        ],
      ),
    );
    if (ok != true) return;
    setState(() {
      _busy = true;
      _error = null;
      _progress = 0;
    });
    try {
      final sync = await PosRuntime.start();
      final report = await uploadSnapshot(
        SupabasePosRemote(),
        session.shopId,
        snap,
        onProgress: (done, total) {
          if (mounted) setState(() => _progress = total == 0 ? 1 : done / total);
        },
      );
      await sync.syncAll().catchError((_) {});
      if (mounted) setState(() => _report = report);
    } catch (e) {
      if (mounted) setState(() => _error = posErrorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _row(String label, Object? local, Object? center) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(children: [
          Expanded(child: Text(label)),
          SizedBox(width: 90, child: Text('$local')),
          SizedBox(width: 90, child: Text('$center')),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final snap = _snapshot;
    final report = _report;
    String f(num v) => v.toStringAsFixed(2);
    return Scaffold(
      appBar: AppBar(title: Text(_t('رفع المحل إلى المركز'))),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text(_t('هذا الرفع لا يغيّر بياناتك المحلية أبداً. يمكن تكراره بأمان.')),
        const SizedBox(height: 12),
        if (snap == null && _error == null) const Center(child: CircularProgressIndicator()),
        if (snap != null) ...[
          Row(children: [
            const Expanded(child: SizedBox()),
            SizedBox(width: 90, child: Text(_t('الجهاز'), style: const TextStyle(fontWeight: FontWeight.bold))),
            SizedBox(width: 90, child: Text(_t('المركز'), style: const TextStyle(fontWeight: FontWeight.bold))),
          ]),
          _row(_t('الأصناف'), snap.products.length, report?.centerTotals['products'] ?? '-'),
          _row(_t('مجموع الكميات'), f(snap.stockQty), report == null ? '-' : f((report.centerTotals['stock_qty'] as num)),),
          _row(_t('الزبائن'), snap.customers.length, report?.centerTotals['customers'] ?? '-'),
          _row(_t('مجموع الديون'), f(snap.balances), report == null ? '-' : f((report.centerTotals['balances'] as num))),
        ],
        const SizedBox(height: 16),
        if (_busy) LinearProgressIndicator(value: _progress),
        if (_error != null) Text(_error!, style: const TextStyle(color: Colors.red)),
        if (report != null) ...[
          Text('${_t('أصناف جديدة')}: ${report.productsNew}  •  ${_t('محدّثة')}: ${report.productsUpdated}'),
          Text('${_t('زبائن جدد')}: ${report.customersNew}  •  ${_t('محدّثون')}: ${report.customersUpdated}'),
          const SizedBox(height: 8),
          Text(_t('إذا تطابقت الأرقام فالرفع صحيح. تختلف أرقام المركز لاحقاً بسبب مبيعات النقاط، وهذا طبيعي.')),
        ],
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: _busy || snap == null ? null : _upload,
          icon: const Icon(Icons.cloud_upload_outlined),
          label: Text(_t('رفع إلى المركز')),
        ),
      ]),
    );
  }
}

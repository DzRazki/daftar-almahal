// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

import '../services/app_strings.dart';
import '../services/pos_backend.dart';
import '../services/pos_session.dart';
import 'pos_mode_screen.dart' show posErrorText;

String _t(String arabic) => AppStrings.current(arabic);

/// مركز الأدمن: المخزون المركزي، العجز، السجل المركزي لكل العمليات، والمبيعات لكل نقطة، والزبائن.
class PosCenterScreen extends StatelessWidget {
  const PosCenterScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final session = PosSessionStore.instance.session.value;
    if (session == null || !PosAccess.canManagePosAndSellers(session)) {
      return Scaffold(
        appBar: AppBar(title: Text(_t('المركز'))),
        body: Center(child: Text(_t('لا تملك صلاحية هذه الشاشة'))),
      );
    }
    return DefaultTabController(
      length: 5,
      child: Scaffold(
        appBar: AppBar(
          title: Text(_t('المركز')),
          bottom: TabBar(isScrollable: true, tabs: [
            Tab(text: _t('المخزون')),
            Tab(text: _t('العجز')),
            Tab(text: _t('السجل')),
            Tab(text: _t('المبيعات')),
            Tab(text: _t('الزبائن')),
          ]),
        ),
        body: TabBarView(children: [
          _StockTab(shopId: session.shopId),
          _OversellTab(shopId: session.shopId),
          _AuditTab(shopId: session.shopId),
          _SalesTab(shopId: session.shopId),
          const _CustomersTab(),
        ]),
      ),
    );
  }
}

class _AsyncList extends StatefulWidget {
  const _AsyncList({required this.load, required this.builder});
  final Future<List<Map<String, dynamic>>> Function() load;
  final Widget Function(BuildContext, Map<String, dynamic>) builder;
  @override
  State<_AsyncList> createState() => _AsyncListState();
}

class _AsyncListState extends State<_AsyncList> {
  late Future<List<Map<String, dynamic>>> _future = widget.load();

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: () async {
        setState(() => _future = widget.load());
        await _future;
      },
      child: FutureBuilder<List<Map<String, dynamic>>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return ListView(children: [
              Padding(padding: const EdgeInsets.all(24), child: Text(posErrorText(snap.error!)))
            ]);
          }
          final rows = snap.data ?? const [];
          if (rows.isEmpty) {
            return ListView(children: [Padding(padding: const EdgeInsets.all(24), child: Text(_t('لا توجد بيانات')))]);
          }
          return ListView.builder(
            itemCount: rows.length,
            itemBuilder: (c, i) => widget.builder(c, rows[i]),
          );
        },
      ),
    );
  }
}

List<Map<String, dynamic>> _rows(dynamic res) => List<Map<String, dynamic>>.from(res as List);

class _StockTab extends StatelessWidget {
  const _StockTab({required this.shopId});
  final String shopId;

  Future<void> _editMin(BuildContext context, Map<String, dynamic> p) async {
    final c = TextEditingController(text: '${p['min_offline_stock']}');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${_t('حد البيع دون إنترنت')} - ${p['name']}'),
        content: TextField(
            controller: c,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(helperText: _t('لا يُباع الصنف دون إنترنت إذا نزل مخزونه تحت هذا الحد'))),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(_t('إلغاء'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(_t('حفظ'))),
        ],
      ),
    );
    final v = double.tryParse(c.text.trim().replaceAll(',', '.'));
    c.dispose();
    if (ok == true && v != null && v >= 0) {
      try {
        await PosBackend.instance.client
            .from('products')
            .update({'min_offline_stock': v, 'updated_at': DateTime.now().toUtc().toIso8601String()})
            .eq('id', p['id'] as String);
      } catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(posErrorText(e))));
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) => _AsyncList(
        load: () async => _rows(await PosBackend.instance.client
            .from('products_admin')
            .select('id,name,stock_qty,sale_price,buy_price,min_offline_stock')
            .order('name')
            .limit(1000)),
        builder: (context, p) => ListTile(
          dense: true,
          title: Text('${p['name']}'),
          subtitle: Text(
              '${_t('بيع')}: ${p['sale_price']}  •  ${_t('شراء')}: ${p['buy_price']}  •  ${_t('حد دون إنترنت')}: ${p['min_offline_stock']}'),
          trailing: Text('${p['stock_qty']}',
              style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: ((p['stock_qty'] as num?) ?? 0) <= 0 ? Colors.red : null)),
          onLongPress: () => _editMin(context, p),
        ),
      );
}

class _OversellTab extends StatelessWidget {
  const _OversellTab({required this.shopId});
  final String shopId;

  @override
  Widget build(BuildContext context) => _AsyncList(
        load: () async {
          final client = PosBackend.instance.client;
          final log = _rows(await client
              .from('oversell_log')
              .select('id,pos_id,product_id,shortfall,created_at,resolved')
              .order('created_at', ascending: false)
              .limit(200));
          final products = _rows(await client.from('products_admin').select('id,name').limit(1000));
          final pos = _rows(await client.from('pos_points').select('id,code'));
          final names = {for (final p in products) p['id']: p['name']};
          final codes = {for (final p in pos) p['id']: p['code']};
          return [
            for (final r in log)
              {...r, 'product_name': names[r['product_id']] ?? '?', 'pos_code': codes[r['pos_id']] ?? '?'}
          ];
        },
        builder: (context, r) => ListTile(
          dense: true,
          leading: const Icon(Icons.warning_amber_rounded, color: Colors.orange),
          title: Text('${r['product_name']}'),
          subtitle: Text('${r['pos_code']}  •  ${r['created_at']}'),
          trailing: Text('-${r['shortfall']}', style: const TextStyle(color: Colors.red, fontWeight: FontWeight.bold)),
        ),
      );
}

class _AuditTab extends StatelessWidget {
  const _AuditTab({required this.shopId});
  final String shopId;

  @override
  Widget build(BuildContext context) => _AsyncList(
        load: () async {
          final client = PosBackend.instance.client;
          final log = _rows(await client
              .from('audit_log')
              .select('id,user_id,pos_id,action,details,created_at')
              .order('created_at', ascending: false)
              .limit(300));
          final pos = _rows(await client.from('pos_points').select('id,code'));
          final members = _rows(await PosBackend.instance.listMembers(shopId));
          final codes = {for (final p in pos) p['id']: p['code']};
          final users = {for (final m in members) m['user_id']: m['display_name'] ?? m['username']};
          return [
            for (final r in log)
              {...r, 'pos_code': codes[r['pos_id']] ?? '-', 'user_name': users[r['user_id']] ?? '-'}
          ];
        },
        builder: (context, r) => ListTile(
          dense: true,
          title: Text('${r['action']}  •  ${r['user_name']}  •  ${r['pos_code']}'),
          subtitle: Text('${r['created_at']}\n${r['details']}'),
          isThreeLine: true,
        ),
      );
}

class _SalesTab extends StatelessWidget {
  const _SalesTab({required this.shopId});
  final String shopId;

  @override
  Widget build(BuildContext context) => _AsyncList(
        load: () async {
          final now = DateTime.now().toUtc();
          final res = await PosBackend.instance.client.rpc('pos_sales_summary', params: {
            'p_shop': shopId,
            'p_from': now.subtract(const Duration(days: 30)).toIso8601String(),
            'p_to': now.add(const Duration(days: 1)).toIso8601String(),
          });
          return _rows(res);
        },
        builder: (context, r) => ListTile(
          title: Text('${r['pos_code']} - ${r['pos_name']}'),
          subtitle: Text('${_t('آخر 30 يوماً')}: ${r['sales_count']} ${_t('فاتورة')}'),
          trailing: Text('${r['total']}', style: const TextStyle(fontWeight: FontWeight.bold)),
        ),
      );
}

class _CustomersTab extends StatelessWidget {
  const _CustomersTab();

  @override
  Widget build(BuildContext context) => _AsyncList(
        load: () async => _rows(await PosBackend.instance.client
            .from('customers')
            .select('id,name,phone,balance')
            .order('balance', ascending: false)
            .limit(500)),
        builder: (context, c) => ListTile(
          dense: true,
          title: Text('${c['name']}'),
          subtitle: Text('${c['phone'] ?? ''}'),
          trailing: Text('${c['balance']}', style: const TextStyle(fontWeight: FontWeight.bold)),
        ),
      );
}

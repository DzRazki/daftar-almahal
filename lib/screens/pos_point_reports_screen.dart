import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../services/app_strings.dart';
import '../services/pos_backend.dart';
import 'pos_mode_screen.dart' show posErrorText;

String _t(String arabic) => AppStrings.current(arabic);

/// تقارير نقطة بيع واحدة وفواتيرها التفصيلية، للأدمن فقط.
class PosPointReportsScreen extends StatefulWidget {
  const PosPointReportsScreen({
    super.key,
    required this.shopId,
    required this.posId,
    required this.posCode,
    required this.posName,
  });

  final String shopId;
  final String posId;
  final String posCode;
  final String posName;

  @override
  State<PosPointReportsScreen> createState() => _PosPointReportsScreenState();
}

class _PosPointReportsScreenState extends State<PosPointReportsScreen> {
  DateTimeRange? _range;
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _sales = [];
  Map<String, String> _sellerNames = {};

  DateTimeRange get _effectiveRange {
    final now = DateTime.now();
    return _range ??
        DateTimeRange(
          start: DateTime(now.year, now.month, now.day).subtract(const Duration(days: 29)),
          end: DateTime(now.year, now.month, now.day),
        );
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _chooseRange() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime(now.year + 2),
      initialDateRange: _effectiveRange,
    );
    if (picked == null) return;
    setState(() => _range = picked);
    await _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final range = _effectiveRange;
      final from = DateTime(range.start.year, range.start.month, range.start.day).toUtc();
      final to = DateTime(range.end.year, range.end.month, range.end.day)
          .add(const Duration(days: 1))
          .toUtc();
      final client = PosBackend.instance.client;
      final results = await client
          .from('sales')
          .select('id,sale_no,total,paid,payment_method,created_at,seller_id,customer_id,customers(name),sale_items(id,product_name,qty,unit_price,line_total)')
          .eq('shop_id', widget.shopId)
          .eq('pos_id', widget.posId)
          .gte('created_at', from.toIso8601String())
          .lt('created_at', to.toIso8601String())
          .order('created_at', ascending: false)
          .limit(1000);
      final members = await PosBackend.instance.listMembers(widget.shopId);
      final names = <String, String>{
        for (final member in members)
          if (member['user_id'] != null)
            '${member['user_id']}': '${member['display_name'] ?? member['username'] ?? '—'}',
      };
      if (!mounted) return;
      setState(() {
        _sales = List<Map<String, dynamic>>.from(results);
        _sellerNames = names;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = posErrorText(e);
        _loading = false;
      });
    }
  }

  double _number(Object? value) => (value as num?)?.toDouble() ?? 0;
  String _money(Object? value) => NumberFormat('#,##0.00', 'en').format(_number(value));
  String _date(Object? value) {
    final date = DateTime.tryParse(value?.toString() ?? '')?.toLocal();
    return date == null ? '—' : DateFormat('dd/MM/yyyy HH:mm').format(date);
  }

  @override
  Widget build(BuildContext context) {
    final range = _effectiveRange;
    final total = _sales.fold<double>(0, (sum, sale) => sum + _number(sale['total']));
    final paid = _sales.fold<double>(0, (sum, sale) => sum + _number(sale['paid']));
    final remaining = total - paid;
    return Scaffold(
      appBar: AppBar(
        title: Text('${widget.posCode} - ${widget.posName}'),
        actions: [
          IconButton(
            tooltip: _t('اختيار الفترة'),
            onPressed: _chooseRange,
            icon: const Icon(Icons.date_range),
          ),
          IconButton(onPressed: _load, icon: const Icon(Icons.refresh)),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Text(_error!, textAlign: TextAlign.center),
                      const SizedBox(height: 12),
                      FilledButton(onPressed: _load, child: Text(_t('إعادة المحاولة'))),
                    ]),
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      Card(
                        child: ListTile(
                          leading: const Icon(Icons.date_range),
                          title: Text(_t('فترة التقرير')),
                          subtitle: Text(
                            '${DateFormat('dd/MM/yyyy').format(range.start)} - ${DateFormat('dd/MM/yyyy').format(range.end)}',
                          ),
                          trailing: const Icon(Icons.edit_calendar),
                          onTap: _chooseRange,
                        ),
                      ),
                      const SizedBox(height: 8),
                      _summaryCard(_t('إجمالي المبيعات'), _money(total), Icons.point_of_sale),
                      _summaryCard(_t('المبالغ المدفوعة'), _money(paid), Icons.payments_outlined),
                      _summaryCard(_t('المبالغ المتبقية'), _money(remaining), Icons.account_balance_wallet_outlined),
                      _summaryCard(_t('عدد الفواتير'), '${_sales.length}', Icons.receipt_long),
                      const SizedBox(height: 16),
                      Text(
                        _t('فواتير نقطة البيع'),
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 8),
                      if (_sales.length >= 1000)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Text(
                            _t('تنبيه: عُرضت أحدث 1000 فاتورة فقط، فالمجاميع ناقصة. اختر فترة أقصر.'),
                            style: TextStyle(color: Theme.of(context).colorScheme.error),
                          ),
                        ),
                      if (_sales.isEmpty)
                        Padding(
                          padding: const EdgeInsets.all(24),
                          child: Center(child: Text(_t('لا توجد فواتير في هذه الفترة'))),
                        ),
                      for (final sale in _sales) _invoiceCard(sale),
                    ],
                  ),
                ),
    );
  }

  Widget _summaryCard(String label, String value, IconData icon) => Card(
        child: ListTile(
          leading: Icon(icon),
          title: Text(label),
          trailing: Text(value, style: const TextStyle(fontWeight: FontWeight.bold)),
        ),
      );

  Widget _invoiceCard(Map<String, dynamic> sale) {
    final items = List<Map<String, dynamic>>.from(sale['sale_items'] as List? ?? const []);
    final customer = sale['customers'];
    final customerName = customer is Map ? customer['name']?.toString() : null;
    final seller = _sellerNames[sale['seller_id']] ?? '—';
    final total = _number(sale['total']);
    final paid = _number(sale['paid']);
    final due = total - paid;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: ExpansionTile(
        leading: const Icon(Icons.receipt_long),
        title: Text('${sale['sale_no'] ?? '—'}  •  ${_money(total)}'),
        subtitle: Text('${_date(sale['created_at'])}  •  $seller'),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        children: [
          if (customerName != null && customerName.isNotEmpty)
            _detailRow(_t('الزبون'), customerName),
          _detailRow(_t('البائع'), seller),
          _detailRow(_t('طريقة الدفع'), '${sale['payment_method'] ?? '—'}'),
          const Divider(),
          for (final item in items)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${item['product_name'] ?? '—'}', style: const TextStyle(fontWeight: FontWeight.w600)),
                Text(
                  '${_number(item['qty'])} × ${_money(item['unit_price'])} = ${_money(item['line_total'])}',
                ),
              ]),
            ),
          const Divider(),
          _detailRow(_t('المجموع'), _money(total)),
          _detailRow(_t('المدفوع'), _money(paid)),
          _detailRow(_t('المتبقي'), _money(due)),
        ],
      ),
    );
  }

  Widget _detailRow(String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          children: [
            Expanded(child: Text(label)),
            Text(value, style: const TextStyle(fontWeight: FontWeight.w600)),
          ],
        ),
      );
}

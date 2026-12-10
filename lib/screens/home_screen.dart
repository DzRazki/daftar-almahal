// ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart';
import '../app_brand.dart';
import '../db/app_database.dart';
import '../models/customer.dart';
import '../utils/format.dart';
import 'customer_detail_screen.dart';
import 'settings_screen.dart';
import 'inventory_screen.dart';
import 'expenses_screen.dart';
import 'sales_screen.dart';
import 'reports_screen.dart';
import 'suppliers_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _search = TextEditingController();
  late Future<List<Customer>> _customers;
  
  int _lowStockCount = 0, _invoiceCount = 0;
  double _sales = 0, _profit = 0;
  List<Map<String, Object?>> _recentSales = [];

  @override
  void initState() {
    super.initState();
    _customers = AppDatabase.instance.getCustomers();
    _refreshStats();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _refreshStats() async {
    final values = await Future.wait([
      AppDatabase.instance.getLowStockProducts(),
      AppDatabase.instance.getSalesTotals(DateTime.now()),
      AppDatabase.instance.getRecentOperations(),
    ]);
    if (!mounted) return;
    final totals = values[1] as Map<String, Object?>;
    final sales = values[2] as List<Map<String, Object?>>;
    _sales = (totals['sales'] as num?)?.toDouble() ?? 0;
    _profit = _sales - ((totals['cost'] as num?)?.toDouble() ?? 0) - ((totals['expenses'] as num?)?.toDouble() ?? 0);
    _invoiceCount = (totals['count'] as num?)?.toInt() ?? 0;
    _recentSales = sales.take(4).toList();
    setState(() { _lowStockCount = (values[0] as List).length; });
  }

  Future<void> _reload() async {
    setState(() => _customers = AppDatabase.instance.getCustomers(query: _search.text));
    await _refreshStats();
  }

  Future<void> _addCustomer() async {
    final name = TextEditingController();
    final phone = TextEditingController();
    final note = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('إضافة زبون جديد'),
        content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: name, autofocus: true, decoration: const InputDecoration(labelText: 'اسم الزبون *')),
          const SizedBox(height: 10),
          TextField(controller: phone, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'رقم الهاتف')),
          const SizedBox(height: 10),
          TextField(controller: note, decoration: const InputDecoration(labelText: 'ملاحظة')),
        ])),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('حفظ')),
        ],
      ),
    );
    if (ok == true && name.text.trim().isNotEmpty) {
      await AppDatabase.instance.addCustomer(Customer(
        id: null, name: name.text.trim(), phone: phone.text.trim(),
        note: note.text.trim(), createdAt: DateTime.now(),
      ));
      await _reload();
    }
    name.dispose(); phone.dispose(); note.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFE8D6B8),
      appBar: AppBar(
        backgroundColor: const Color(0xFF064B3B),
        foregroundColor: Colors.white,
        elevation: 0,
        centerTitle: true,
        title: const Column(mainAxisSize: MainAxisSize.min, children: [
          Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.shopping_cart_rounded, color: Color(0xFFFFC65C), size: 36),
            SizedBox(width: 9), Text(AppBrand.nameArabic, style: TextStyle(fontWeight: FontWeight.w900, fontSize: 32)),
          ]),
          Text(AppBrand.tagline, style: TextStyle(fontSize: 14, color: Color(0xFFFFE7B5))),
        ]),
        actions: [
          IconButton(tooltip: 'تحديث', onPressed: _reload, icon: const Icon(Icons.refresh)),
          IconButton(tooltip: 'الإعدادات', onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SettingsScreen())), icon: const Icon(Icons.settings_outlined)),
        ],
      ),
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(gradient: LinearGradient(colors: [Color(0xFF004D38), Color(0xFF003D2D)]), borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
        child: SafeArea(top: false, child: SizedBox(height: 64, child: Row(children: [
          _BottomItem(icon: Icons.home_rounded, label: 'الرئيسية', selected: true, onTap: () {}),
          _BottomItem(icon: Icons.bar_chart_rounded, label: 'التقارير', onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ReportsScreen()))),
          _BottomItem(icon: Icons.receipt_long_rounded, label: 'الفواتير', onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SalesScreen()))),
          _BottomItem(icon: Icons.more_horiz_rounded, label: 'المزيد', onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SettingsScreen()))),
        ]))),
      ),
      body: Stack(children: [
        const Positioned.fill(child: CustomPaint(painter: _SupermarketPainter())),
        RefreshIndicator(
        onRefresh: _reload,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 100), children: [
          const SizedBox(height: 14),
          Row(children: [
            Expanded(child: _StatCard(title: 'عدد الفواتير', value: '$_invoiceCount', icon: Icons.receipt_long_rounded, color: const Color(0xFF62A83D))),
            const SizedBox(width: 7),
            Expanded(child: _StatCard(title: 'إجمالي المبيعات', value: formatMoney(_sales), icon: Icons.shopping_cart_rounded, color: const Color(0xFF1597D2))),
            const SizedBox(width: 7),
            Expanded(child: _StatCard(title: 'الأرباح الصافية', value: formatMoney(_profit), icon: Icons.trending_up_rounded, color: const Color(0xFFE43D55))),
          ]),
          if (_lowStockCount > 0) ...[
            const SizedBox(height: 10),
            Card(
              color: const Color(0xFFFFF1DB),
              child: ListTile(
                leading: const Icon(Icons.warning_amber_rounded, color: Color(0xFFB45309)),
                title: Text('تنبيه: $_lowStockCount منتج وصل إلى حد المخزون المنخفض'),
                trailing: const Icon(Icons.chevron_left),
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const InventoryScreen())),
              ),
            ),
          ],
          const SizedBox(height: 22),
          const Text('الخدمات الرئيسية', style: TextStyle(
            fontSize: 19, fontWeight: FontWeight.w900, color: Color(0xFF123F33))),
          const SizedBox(height: 10),
          LayoutBuilder(builder: (context, constraints) {
            final columns = constraints.maxWidth < 330 ? 2 : 3;
            return GridView.count(
              crossAxisCount: columns,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisSpacing: 10,
              mainAxisSpacing: 10,
              childAspectRatio: columns == 2 ? 1.08 : 0.92,
              children: [
                _QuickActionCard(
                  title: 'الزبائن', subtitle: 'إدارة الزبائن والديون', icon: Icons.groups_rounded,
                  onTap: () => Scrollable.ensureVisible(context, duration: const Duration(milliseconds: 300)),
                ),
                _QuickActionCard(
                  title: 'نقطة البيع',
                  subtitle: 'إنشاء فاتورة جديدة',
                  icon: Icons.point_of_sale_rounded,
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SalesScreen())),
                ),
                _QuickActionCard(
                  title: 'المخزون',
                  subtitle: 'المنتجات والكميات',
                  icon: Icons.inventory_2_rounded,
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const InventoryScreen())),
                ),
                _QuickActionCard(
                  title: 'الموردون', subtitle: 'إدارة الموردين', icon: Icons.handshake_rounded,
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SuppliersScreen())),
                ),
                _QuickActionCard(
                  title: 'المصاريف',
                  subtitle: 'تسجيل ومتابعة المصاريف',
                  icon: Icons.receipt_long_rounded,
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ExpensesScreen())),
                ),
                _QuickActionCard(
                  title: 'التقارير', subtitle: 'تقارير مفصلة', icon: Icons.query_stats_rounded,
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ReportsScreen())),
                ),
              ],
            );
          }),
          const SizedBox(height: 12),
          _RecentSalesCard(sales: _recentSales, onViewAll: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SalesScreen()))),
          const SizedBox(height: 22),
          TextField(
            controller: _search,
            onChanged: (_) => _reload(),
            decoration: const InputDecoration(
              hintText: 'ابحث باسم الزبون أو رقم الهاتف',
              prefixIcon: Icon(Icons.search),
            ),
          ),
          const SizedBox(height: 18),
          Row(children: [
            const Expanded(child: Text('الزبائن', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold))),
            TextButton.icon(onPressed: _addCustomer, icon: const Icon(Icons.person_add_alt_1), label: const Text('زبون جديد')),
            FutureBuilder<List<Customer>>(future: _customers, builder: (_, s) =>
              Text('${s.data?.length ?? 0} زبون', style: const TextStyle(color: Colors.black54))),
          ]),
          const SizedBox(height: 10),
          FutureBuilder<List<Customer>>(
            future: _customers,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Padding(padding: EdgeInsets.all(35), child: Center(child: CircularProgressIndicator()));
              }
              if (snapshot.hasError) return const Center(child: Text('تعذر تحميل قائمة الزبائن'));
              final customers = snapshot.data ?? [];
              if (customers.isEmpty) {
                return Container(
                  padding: const EdgeInsets.all(28),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
                  child: const Column(children: [
                    Icon(Icons.people_outline, size: 48, color: Colors.black38),
                    SizedBox(height: 8),
                    Text('لا يوجد زبائن بعد', style: TextStyle(fontWeight: FontWeight.bold)),
                    Text('أضف أول زبون للبدء في تسجيل الحسابات', style: TextStyle(color: Colors.black54)),
                  ]),
                );
              }
              return Column(children: customers.map((customer) => Padding(
                padding: const EdgeInsets.only(bottom: 9),
                child: Card(child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                  leading: CircleAvatar(
                    backgroundColor: const Color(0xFFE5F1EC),
                    child: Text(customer.name.isEmpty ? '?' : customer.name.characters.first,
                      style: const TextStyle(color: Color(0xFF176B57), fontWeight: FontWeight.bold)),
                  ),
                  title: Text(customer.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text(customer.phone.isEmpty ? 'لا يوجد رقم هاتف' : customer.phone),
                  trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                    Text(formatMoney(customer.balance), style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: customer.balance > 0 ? const Color(0xFFB45309) : const Color(0xFF16835F))),
                    const Text('الرصيد', style: TextStyle(fontSize: 11, color: Colors.black45)),
                  ]),
                  onTap: () async {
                    await Navigator.push(context, MaterialPageRoute(builder: (_) => CustomerDetailScreen(customerId: customer.id!)));
                    await _reload();
                  },
                )),
              )).toList());
            },
          ),
        ]),
        ),
      ]),
    );
  }
}

class _QuickActionCard extends StatelessWidget {
  const _QuickActionCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = switch (title) {
      'الزبائن' => const [Color(0xFF6340B7), Color(0xFF392078)],
      'نقطة البيع' => const [Color(0xFF08A95A), Color(0xFF087642)],
      'المخزون' => const [Color(0xFFF28A08), Color(0xFFB94B08)],
      'التقارير' => const [Color(0xFF079FC1), Color(0xFF08728F)],
      'المصاريف' => const [Color(0xFF9B36A9), Color(0xFF642078)],
      _ => const [Color(0xFF59A72D), Color(0xFF26752C)],
    };
    return Material(
      borderRadius: BorderRadius.circular(17),
      elevation: 3,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(17),
        child: Ink(
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: colors, begin: Alignment.topLeft, end: Alignment.bottomRight),
            borderRadius: BorderRadius.circular(17),
            border: Border.all(color: Colors.white.withOpacity(.8), width: 1.2),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 10),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(icon, color: Colors.white, size: 34),
              const SizedBox(height: 8),
              Text(title, maxLines: 1, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 14)),
              const SizedBox(height: 3),
              Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white70, fontSize: 10)),
            ]),
          ),
        ),
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({required this.title, required this.value, required this.icon, required this.color});
  final String title, value;
  final IconData icon;
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(15),
    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Icon(icon, color: color),
      const SizedBox(height: 12),
      Text(title, style: const TextStyle(color: Colors.black54, fontSize: 12)),
      const SizedBox(height: 4),
      FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerRight,
        child: Text(value, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17))),
    ]),
  );
}


class _RecentSalesCard extends StatelessWidget {
  const _RecentSalesCard({required this.sales, required this.onViewAll});
  final List<Map<String, Object?>> sales;
  final VoidCallback onViewAll;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
    child: Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(14, 9, 14, 4),
        child: Row(children: [
          const Icon(Icons.history_rounded, color: Color(0xFF07563F)),
          const SizedBox(width: 7),
          const Expanded(child: Text('آخر العمليات', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17))),
          TextButton(onPressed: onViewAll, child: const Text('عرض الكل')),
        ]),
      ),
      if (sales.isEmpty)
        const Padding(padding: EdgeInsets.all(16), child: Text('لا توجد عمليات بعد'))
      else
        ...sales.map((sale) {
          final id = sale['id'];
          final amount = (sale['amount'] as num).toDouble();
          final date = DateTime.tryParse(sale['created_at'] as String? ?? '');
          final isPayment = sale['type'] == 'payment';
          final label = sale['label'] as String? ?? '';
          return ListTile(
            dense: true,
            leading: CircleAvatar(
              backgroundColor: const Color(0xFFE5F3E3),
              child: Icon(isPayment ? Icons.payments_rounded : Icons.receipt_long,
                color: const Color(0xFF2D8545)),
            ),
            title: Text(isPayment ? 'دفعة من: $label' : 'فاتورة رقم #${id.toString().padLeft(5, '0')}',
              style: const TextStyle(fontWeight: FontWeight.bold)),
            subtitle: Text(date == null ? (isPayment ? 'دفعة زبون' : 'فاتورة بيع') : formatDate(date)),
            trailing: Text(formatMoney(amount), style: const TextStyle(color: Color(0xFF167344), fontWeight: FontWeight.w900)),
          );
        }),
    ]),
  );
}


class _SupermarketPainter extends CustomPainter {
  const _SupermarketPainter();
  @override
  void paint(Canvas canvas, Size size) {
    final bg = Paint()..shader = const LinearGradient(
      colors: [Color(0xFF07513D), Color(0xFFB9A17C), Color(0xFFEAD9BE)],
      begin: Alignment.topCenter, end: Alignment.bottomCenter,
    ).createShader(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, bg);
    final shelfPaint = Paint()..color = const Color(0xFF3E2D1D).withOpacity(.48);
    final shelfEdge = Paint()..color = const Color(0xFFFFE4B2).withOpacity(.55);
    const goods = [Color(0xFFD44C37), Color(0xFFE0B23D), Color(0xFF4C9858), Color(0xFF4A7FA6), Color(0xFFC77A3C)];
    for (var side = 0; side < 2; side++) {
      final x = side == 0 ? 0.0 : size.width * .84;
      final w = size.width * .16;
      canvas.drawRect(Rect.fromLTWH(x, size.height * .12, w, size.height * .66), shelfPaint);
      for (var row = 0; row < 6; row++) {
        final y = size.height * (.2 + row * .095);
        canvas.drawRect(Rect.fromLTWH(x, y, w, 3), shelfEdge);
        for (var col = 0; col < 4; col++) {
          final gx = x + 4 + col * (w / 4);
          canvas.drawRRect(
            RRect.fromRectAndRadius(Rect.fromLTWH(gx, y - 17, w / 5, 14), const Radius.circular(2)),
            Paint()..color = goods[(row + col + side) % goods.length].withOpacity(.7),
          );
        }
      }
    }
    canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0xFFFFE8C8).withOpacity(.12));
  }
  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}


class _BottomItem extends StatelessWidget {
  const _BottomItem({required this.icon, required this.label, required this.onTap, this.selected = false});
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool selected;
  @override
  Widget build(BuildContext context) => Expanded(child: InkWell(
    onTap: onTap,
    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
      Icon(icon, color: selected ? const Color(0xFFFFC65C) : Colors.white70, size: 23),
      const SizedBox(height: 2),
      Text(label, style: TextStyle(color: selected ? const Color(0xFFFFC65C) : Colors.white70, fontSize: 11, fontWeight: selected ? FontWeight.w900 : FontWeight.normal)),
    ]),
  ));
}

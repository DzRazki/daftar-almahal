// ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart';
import '../app_brand.dart';
import '../db/app_database.dart';
import '../utils/format.dart';
import 'settings_screen.dart';
import 'inventory_screen.dart';
import 'expenses_screen.dart';
import 'sales_screen.dart';
import 'reports_screen.dart';
import 'suppliers_screen.dart';
import 'customers_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _lowStockCount = 0, _invoiceCount = 0;
  double _sales = 0, _profit = 0;
  List<Map<String, Object?>> _recentSales = [];

  @override
  void initState() {
    super.initState();
    _refreshStats();
  }

  Future<void> _refreshStats() async {
    final values = await Future.wait([
      AppDatabase.instance.getLowStockProducts(),
      AppDatabase.instance.getSalesTotals(DateTime.now()),
      AppDatabase.instance.getRecentOperations(),
    ]);
    if (!mounted) return;
    final totals = values[1] as Map<String, Object?>;
    _sales = (totals['sales'] as num?)?.toDouble() ?? 0;
    _profit = _sales - ((totals['cost'] as num?)?.toDouble() ?? 0) - ((totals['expenses'] as num?)?.toDouble() ?? 0);
    _invoiceCount = (totals['count'] as num?)?.toInt() ?? 0;
    _recentSales = (values[2] as List<Map<String, Object?>>).take(3).toList();
    setState(() => _lowStockCount = (values[0] as List).length);
  }

  void _open(Widget page) => Navigator.push(context, MaterialPageRoute(builder: (_) => page)).then((_) => _refreshStats());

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
            const Text(AppBrand.nameArabic, style: TextStyle(fontWeight: FontWeight.w900, fontSize: 32)),
            const SizedBox(width: 10),
            const Icon(Icons.shopping_cart_rounded, color: Color(0xFFFFC65C), size: 39),
          ]),
          const Text(AppBrand.tagline, style: TextStyle(fontSize: 14, color: Color(0xFFFFE7B5))),
        ]),
        actions: [
          IconButton(tooltip: 'تحديث', onPressed: _refreshStats, icon: const Icon(Icons.refresh)),
          IconButton(tooltip: 'الإعدادات', onPressed: () => _open(const SettingsScreen()), icon: const Icon(Icons.settings_outlined)),
        ],
      ),
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(colors: [Color(0xFF004D38), Color(0xFF003D2D)]),
          borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
        ),
        child: SafeArea(top: false, child: SizedBox(height: 68, child: Row(children: [
          _BottomItem(icon: Icons.home_rounded, label: 'الرئيسية', selected: true, onTap: () {}),
          _BottomItem(icon: Icons.bar_chart_rounded, label: 'التقارير', onTap: () => _open(const ReportsScreen())),
          _BottomItem(icon: Icons.receipt_long_rounded, label: 'الفواتير', onTap: () => _open(const SalesScreen())),
          _BottomItem(icon: Icons.more_horiz_rounded, label: 'المزيد', onTap: () => _open(const SettingsScreen())),
        ]))),
      ),
      body: Stack(children: [
        Positioned.fill(child: Image.network(
          'https://images.unsplash.com/photo-1578916171728-46686eac8d58?auto=format&fit=crop&fm=jpg&q=70&w=1200',
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => const ColoredBox(color: Color(0xFFD8C29F)),
        )),
        Positioned.fill(child: ColoredBox(color: const Color(0xFFFFE9C9).withOpacity(.48))),
        RefreshIndicator(
          onRefresh: _refreshStats,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 18, 16, 28),
            children: [
              Row(children: [
                Expanded(child: _StatCard(title: 'الأرباح الصافية', value: formatMoney(_profit), icon: Icons.trending_up_rounded, color: const Color(0xFFE43D55))),
                const SizedBox(width: 8),
                Expanded(child: _StatCard(title: 'إجمالي المبيعات', value: formatMoney(_sales), icon: Icons.shopping_cart_rounded, color: const Color(0xFF1597D2))),
                const SizedBox(width: 8),
                Expanded(child: _StatCard(title: 'عدد الفواتير', value: '$_invoiceCount', icon: Icons.receipt_long_rounded, color: const Color(0xFF62A83D))),
              ]),
              if (_lowStockCount > 0) ...[
                const SizedBox(height: 12),
                Material(
                  color: const Color(0xFFFFD982),
                  borderRadius: BorderRadius.circular(14),
                  child: ListTile(
                    leading: const Icon(Icons.warning_amber_rounded, color: Color(0xFF9B4200), size: 30),
                    title: Text('تنبيه: $_lowStockCount منتجات منخفضة المخزون', style: const TextStyle(fontWeight: FontWeight.w800, color: Color(0xFF68400B))),
                    trailing: const Icon(Icons.chevron_left, color: Color(0xFF68400B)),
                    onTap: () => _open(const InventoryScreen()),
                  ),
                ),
              ],
              const SizedBox(height: 22),
              const Text('الخدمات الرئيسية', textAlign: TextAlign.right,
                style: TextStyle(fontSize: 21, fontWeight: FontWeight.w900, color: Color(0xFF064B3B))),
              const SizedBox(height: 12),
              GridView.count(
                crossAxisCount: 3,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisSpacing: 9,
                mainAxisSpacing: 10,
                childAspectRatio: .88,
                children: [
                  _QuickActionCard(title: 'الزبائن', subtitle: 'إدارة الزبائن والديون', icon: Icons.groups_rounded, colors: const [Color(0xFF6340B7), Color(0xFF392078)], onTap: () => _open(const CustomersScreen())),
                  _QuickActionCard(title: 'نقطة البيع', subtitle: 'بيع سريع وسهل', icon: Icons.point_of_sale_rounded, colors: const [Color(0xFF08A95A), Color(0xFF087642)], onTap: () => _open(const SalesScreen())),
                  _QuickActionCard(title: 'المخزون', subtitle: 'إدارة المنتجات', icon: Icons.inventory_2_rounded, colors: const [Color(0xFFF28A08), Color(0xFFB94B08)], onTap: () => _open(const InventoryScreen())),
                  _QuickActionCard(title: 'التقارير', subtitle: 'تقارير مفصلة', icon: Icons.query_stats_rounded, colors: const [Color(0xFF079FC1), Color(0xFF08728F)], onTap: () => _open(const ReportsScreen())),
                  _QuickActionCard(title: 'المصاريف', subtitle: 'إدارة المصاريف', icon: Icons.account_balance_wallet_rounded, colors: const [Color(0xFF9B36A9), Color(0xFF642078)], onTap: () => _open(const ExpensesScreen())),
                  _QuickActionCard(title: 'الموردون', subtitle: 'إدارة الموردين', icon: Icons.handshake_rounded, colors: const [Color(0xFF59A72D), Color(0xFF26752C)], onTap: () => _open(const SuppliersScreen())),
                ],
              ),
              const SizedBox(height: 14),
              _RecentSalesCard(sales: _recentSales, onViewAll: () => _open(const SalesScreen())),
            ],
          ),
        ),
      ]),
    );
  }
}

class _QuickActionCard extends StatelessWidget {
  const _QuickActionCard({required this.title, required this.subtitle, required this.icon, required this.colors, required this.onTap});
  final String title, subtitle;
  final IconData icon;
  final List<Color> colors;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Material(
    borderRadius: BorderRadius.circular(18),
    elevation: 4,
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Ink(
        decoration: BoxDecoration(
          gradient: LinearGradient(colors: colors, begin: Alignment.topLeft, end: Alignment.bottomRight),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: Colors.white, width: 1.5),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 12),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(icon, color: Colors.white, size: 36),
            const SizedBox(height: 12),
            Text(title, maxLines: 1, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 15)),
            const SizedBox(height: 4),
            Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white70, fontSize: 10)),
          ]),
        ),
      ),
    ),
  );
}

class _StatCard extends StatelessWidget {
  const _StatCard({required this.title, required this.value, required this.icon, required this.color});
  final String title, value;
  final IconData icon;
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 15),
    decoration: BoxDecoration(color: Colors.white.withOpacity(.96), borderRadius: BorderRadius.circular(20)),
    child: Column(children: [
      Icon(icon, color: color, size: 30),
      const SizedBox(height: 13),
      Text(title, textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.black54, fontSize: 12)),
      const SizedBox(height: 5),
      FittedBox(fit: BoxFit.scaleDown, child: Text(value, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18))),
    ]),
  );
}

class _RecentSalesCard extends StatelessWidget {
  const _RecentSalesCard({required this.sales, required this.onViewAll});
  final List<Map<String, Object?>> sales;
  final VoidCallback onViewAll;
  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(color: Colors.white.withOpacity(.97), borderRadius: BorderRadius.circular(20)),
    child: Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 3),
        child: Row(children: [
          const Icon(Icons.history_rounded, color: Color(0xFF07563F)),
          const SizedBox(width: 7),
          const Expanded(child: Text('آخر العمليات', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 18))),
          TextButton(onPressed: onViewAll, child: const Text('عرض الكل')),
        ]),
      ),
      if (sales.isEmpty)
        const Padding(padding: EdgeInsets.all(18), child: Text('لا توجد عمليات بعد'))
      else
        ...sales.map((sale) {
          final id = sale['id'];
          final amount = (sale['amount'] as num?)?.toDouble() ?? 0;
          final date = DateTime.tryParse(sale['created_at'] as String? ?? '');
          final isPayment = sale['type'] == 'payment';
          final label = sale['label'] as String? ?? '';
          return ListTile(
            dense: true,
            leading: CircleAvatar(backgroundColor: const Color(0xFFE5F3E3),
              child: Icon(isPayment ? Icons.payments_rounded : Icons.receipt_long, color: const Color(0xFF2D8545))),
            title: Text(isPayment ? 'دفعة من: $label' : 'فاتورة رقم #${id.toString().padLeft(5, '0')}', style: const TextStyle(fontWeight: FontWeight.bold)),
            subtitle: Text(date == null ? (isPayment ? 'دفعة زبون' : 'فاتورة بيع') : formatDate(date)),
            trailing: Text(formatMoney(amount), style: const TextStyle(color: Color(0xFF167344), fontWeight: FontWeight.w900)),
          );
        }),
    ]),
  );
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
      Icon(icon, color: selected ? const Color(0xFFFFC65C) : Colors.white70, size: 24),
      const SizedBox(height: 3),
      Text(label, style: TextStyle(color: selected ? const Color(0xFFFFC65C) : Colors.white70, fontSize: 11, fontWeight: selected ? FontWeight.w900 : FontWeight.normal)),
    ]),
  ));
}

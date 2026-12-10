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
      backgroundColor: const Color(0xFF063D2E),
      appBar: AppBar(
        backgroundColor: const Color(0xFF003D2B),
        foregroundColor: Colors.white,
        elevation: 0,
        centerTitle: true,
        title: Column(mainAxisSize: MainAxisSize.min, children: [
          Row(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 48, height: 48,
              decoration: BoxDecoration(
                color: const Color(0xFFFFC65C).withValues(alpha: .14),
                shape: BoxShape.circle,
                border: Border.all(color: const Color(0xFFFFC65C), width: 1.4),
              ),
              child: const Icon(Icons.shopping_cart_rounded, color: Color(0xFFFFC65C), size: 36),
            ),
            const SizedBox(width: 10),
            const Text(AppBrand.nameArabic, style: TextStyle(
              fontWeight: FontWeight.w900, fontSize: 34, letterSpacing: .2,
              color: Color(0xFFFFD77D), shadows: [Shadow(color: Colors.black26, blurRadius: 5, offset: Offset(0, 2))],
            )),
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
        const Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xFF07533B), Color(0xFF003D2B), Color(0xFF002F23)],
              ),
            ),
          ),
        ),
        Positioned(
          top: 0, left: 0, right: 0, height: 205,
          child: Image.asset(
            'assets/images/matjari_supermarket_bg.webp',
            fit: BoxFit.cover,
            alignment: Alignment.center,
            errorBuilder: (context, error, stackTrace) =>
                const ColoredBox(color: Color(0xFF07533B)),
          ),
        ),
        const Positioned(
          top: 0, left: 0, right: 0, height: 205,
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter, end: Alignment.bottomCenter,
                colors: [Color(0x33002D20), Color(0xCC003D2B)],
              ),
            ),
          ),
        ),
        RefreshIndicator(
          onRefresh: _refreshStats,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(15, 14, 15, 28),
            children: [
              SizedBox(
                height: 150,
                child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Expanded(child: _StatCard(title: 'الأرباح الصافية', value: formatMoney(_profit), icon: Icons.trending_up_rounded, color: const Color(0xFFFFD36F))),
                  const SizedBox(width: 8),
                  Expanded(child: _StatCard(title: 'إجمالي المبيعات', value: formatMoney(_sales), icon: Icons.shopping_cart_rounded, color: const Color(0xFFFFD36F))),
                  const SizedBox(width: 8),
                  Expanded(child: _StatCard(title: 'عدد الفواتير', value: '$_invoiceCount', icon: Icons.receipt_long_rounded, color: const Color(0xFFFFD36F))),
                ]),
              ),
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
              Container(
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(vertical: 9),
                decoration: BoxDecoration(color: const Color(0xFF003D2B), borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: const Color(0xFFFFD77D), width: 1.5)),
                child: const Text('الخدمات الرئيسية', textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 21, fontWeight: FontWeight.w900, color: Color(0xFFFFD77D))),
              ),
              const SizedBox(height: 12),
              GridView.count(
                crossAxisCount: 3,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisSpacing: 9,
                mainAxisSpacing: 10,
                childAspectRatio: .88,
                children: [
                  _QuickActionCard(title: 'الزبائن', subtitle: 'إدارة الزبائن والديون', icon: Icons.groups_rounded, colors: const [Color(0xFF087044), Color(0xFF003D29)], onTap: () => _open(const CustomersScreen())),
                  _QuickActionCard(title: 'نقطة البيع', subtitle: 'بيع سريع وسهل', icon: Icons.point_of_sale_rounded, colors: const [Color(0xFF087044), Color(0xFF003D29)], onTap: () => _open(const SalesScreen())),
                  _QuickActionCard(title: 'المخزون', subtitle: 'إدارة المنتجات', icon: Icons.inventory_2_rounded, colors: const [Color(0xFF087044), Color(0xFF003D29)], onTap: () => _open(const InventoryScreen())),
                  _QuickActionCard(title: 'الموردون', subtitle: 'إدارة الموردين', icon: Icons.handshake_rounded, colors: const [Color(0xFF087044), Color(0xFF003D29)], onTap: () => _open(const SuppliersScreen())),
                  _QuickActionCard(title: 'المصاريف', subtitle: 'إدارة المصاريف', icon: Icons.account_balance_wallet_rounded, colors: const [Color(0xFF087044), Color(0xFF003D29)], onTap: () => _open(const ExpensesScreen())),
                  _QuickActionCard(title: 'التقارير', subtitle: 'تقارير مفصلة', icon: Icons.query_stats_rounded, colors: const [Color(0xFF087044), Color(0xFF003D29)], onTap: () => _open(const ReportsScreen())),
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
    color: Colors.transparent,
    borderRadius: BorderRadius.circular(20),
    elevation: 5,
    shadowColor: const Color(0xFF002D20).withOpacity(.28),
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Ink(
        decoration: BoxDecoration(
          gradient: const LinearGradient(colors: [Color(0xFF087044), Color(0xFF003D29)], begin: Alignment.topRight, end: Alignment.bottomLeft),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: const Color(0xFFFFD77D), width: 2),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 11),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Container(
              width: 60, height: 60,
              decoration: BoxDecoration(
                color: const Color(0xFFFFD77D).withOpacity(.18),
                shape: BoxShape.circle,
                border: Border.all(color: const Color(0xFFFFD77D).withOpacity(.8), width: 1.2),
              ),
              child: Icon(icon, color: const Color(0xFFFFD77D), size: 29),
            ),
            const SizedBox(height: 9),
            Text(title, maxLines: 1, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 17)),
            const SizedBox(height: 4),
            Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Color(0xFFE7D9B9), fontSize: 0)),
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
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 14),
    decoration: BoxDecoration(
      gradient: const LinearGradient(colors: [Color(0xFF087044), Color(0xFF003D29)], begin: Alignment.topLeft, end: Alignment.bottomRight),
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: const Color(0xFFFFD77D), width: 1.8),
      boxShadow: [BoxShadow(color: const Color(0xFF002D20).withOpacity(.18), blurRadius: 10, offset: const Offset(0, 4))],
    ),
    child: Column(children: [
      Container(
        width: 42, height: 42,
        decoration: BoxDecoration(color: const Color(0xFFFFD77D).withOpacity(.16), shape: BoxShape.circle),
        child: Icon(icon, color: const Color(0xFFFFD77D), size: 28),
      ),
      const SizedBox(height: 9),
      Text(title, textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis,
        style: const TextStyle(color: Color(0xFFFFF2D6), fontSize: 11.5, fontWeight: FontWeight.w800)),
      const SizedBox(height: 5),
      FittedBox(fit: BoxFit.scaleDown, child: Text(value,
        style: const TextStyle(color: Color(0xFFFFD77D), fontWeight: FontWeight.w900, fontSize: 16))),
    ]),
  );
}

class _RecentSalesCard extends StatelessWidget {
  const _RecentSalesCard({required this.sales, required this.onViewAll});
  final List<Map<String, Object?>> sales;
  final VoidCallback onViewAll;
  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(color: const Color(0xFFFCFBF5).withOpacity(.98), borderRadius: BorderRadius.circular(22), border: Border.all(color: const Color(0xFFFFD77D), width: 1.4)),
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

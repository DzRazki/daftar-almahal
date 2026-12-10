// ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart';
import '../db/app_database.dart';
import '../utils/format.dart';
import 'settings_screen.dart';
import 'inventory_screen.dart';
import 'expenses_screen.dart';
import 'sales_screen.dart';
import 'reports_screen.dart';
import 'suppliers_screen.dart';
import 'customers_screen.dart';

const _green = Color(0xFF003D2B);
const _deepGreen = Color(0xFF002D20);
const _gold = Color(0xFFFFD36F);
const _cream = Color(0xFFFFF2D6);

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
    _profit = _sales - ((totals['cost'] as num?)?.toDouble() ?? 0) -
        ((totals['expenses'] as num?)?.toDouble() ?? 0);
    _invoiceCount = (totals['count'] as num?)?.toInt() ?? 0;
    _recentSales = (values[2] as List<Map<String, Object?>>).take(3).toList();
    setState(() => _lowStockCount = (values[0] as List).length);
  }

  void _open(Widget page) => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => page),
      ).then((_) => _refreshStats());

  @override
  Widget build(BuildContext context) {
    final screenHeight = MediaQuery.sizeOf(context).height;
    final heroHeight = (screenHeight * .41).clamp(220.0, 350.0).toDouble();
    final heroSpacer = (screenHeight * .215).clamp(105.0, 170.0).toDouble();

    return Scaffold(
      backgroundColor: _deepGreen,
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFF005039), Color(0xFF002F23)],
          ),
          border: Border(top: BorderSide(color: _gold, width: 1.4)),
        ),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: 72,
            child: Row(children: [
              _BottomItem(
                icon: Icons.home_rounded,
                label: 'الرئيسية',
                selected: true,
                onTap: () {},
              ),
              _BottomItem(
                icon: Icons.query_stats_rounded,
                label: 'التقارير',
                onTap: () => _open(const ReportsScreen()),
              ),
              _BottomItem(
                icon: Icons.receipt_long_rounded,
                label: 'الفواتير',
                onTap: () => _open(const SalesScreen()),
              ),
              _BottomItem(
                icon: Icons.more_horiz_rounded,
                label: 'المزيد',
                onTap: () => _open(const SettingsScreen()),
              ),
            ]),
          ),
        ),
      ),
      body: SafeArea(
        bottom: false,
        child: Column(children: [
          Container(
            height: 76,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [Color(0xFF00432F), Color(0xFF002F22)],
              ),
              border: Border(bottom: BorderSide(color: _gold, width: 1.5)),
            ),
            child: Row(children: [
              IconButton(
                tooltip: 'الإعدادات',
                onPressed: () => _open(const SettingsScreen()),
                icon: const Icon(Icons.settings, color: _gold, size: 30),
              ),
              const Expanded(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.shopping_cart_rounded,
                        color: _gold, size: 43),
                    SizedBox(width: 10),
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          'متجري',
                          style: TextStyle(
                            color: _gold,
                            fontSize: 35,
                            fontWeight: FontWeight.w900,
                            shadows: [
                              Shadow(
                                color: Colors.black45,
                                blurRadius: 5,
                                offset: Offset(0, 2),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'تحديث البيانات',
                onPressed: _refreshStats,
                icon: const Icon(Icons.refresh_rounded,
                    color: _cream, size: 27),
              ),
            ]),
          ),
          Expanded(
            child: Stack(children: [
              const Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0xFF07533B), _green, _deepGreen],
                    ),
                  ),
                ),
              ),
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: heroHeight,
                child: Image.asset(
                  'assets/images/matjari_supermarket_bg.webp',
                  fit: BoxFit.cover,
                  alignment: Alignment.center,
                  filterQuality: FilterQuality.high,
                  errorBuilder: (_, __, ___) =>
                      const ColoredBox(color: Color(0xFF07533B)),
                ),
              ),
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: heroHeight,
                child: const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Color(0x12002D20),
                        Color(0x22002D20),
                        Color(0xDD003D2B),
                      ],
                    ),
                  ),
                ),
              ),
              RefreshIndicator(
                onRefresh: _refreshStats,
                color: _gold,
                backgroundColor: _green,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 40),
                  children: [
                    SizedBox(height: heroSpacer),
                    SizedBox(
                      height: 132,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(
                            child: _StatCard(
                              title: 'الأرباح الصافية',
                              value: formatMoney(_profit),
                              icon: Icons.trending_up_rounded,
                            ),
                          ),
                          const SizedBox(width: 7),
                          Expanded(
                            child: _StatCard(
                              title: 'إجمالي المبيعات',
                              value: formatMoney(_sales),
                              icon: Icons.monetization_on_rounded,
                            ),
                          ),
                          const SizedBox(width: 7),
                          Expanded(
                            child: _StatCard(
                              title: 'عدد الفواتير',
                              value: '$_invoiceCount',
                              icon: Icons.receipt_long_rounded,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (_lowStockCount > 0) ...[
                      const SizedBox(height: 10),
                      Material(
                        color: const Color(0xFFFFD982),
                        borderRadius: BorderRadius.circular(14),
                        child: ListTile(
                          leading: const Icon(Icons.warning_amber_rounded,
                              color: Color(0xFF9B4200), size: 28),
                          title: Text(
                            'تنبيه: $_lowStockCount منتجات منخفضة المخزون',
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              color: Color(0xFF68400B),
                            ),
                          ),
                          trailing: const Icon(Icons.chevron_left,
                              color: Color(0xFF68400B)),
                          onTap: () => _open(const InventoryScreen()),
                        ),
                      ),
                    ],
                    const SizedBox(height: 20),
                    Row(children: [
                      const Expanded(child: _GoldRule()),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 22, vertical: 9),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [Color(0xFF07583C), _green],
                          ),
                          borderRadius: BorderRadius.circular(22),
                          border: Border.all(color: _gold, width: 2),
                          boxShadow: const [
                            BoxShadow(
                              color: Colors.black26,
                              blurRadius: 7,
                              offset: Offset(0, 3),
                            ),
                          ],
                        ),
                        child: const Text(
                          'الخدمات الرئيسية',
                          style: TextStyle(
                            color: _gold,
                            fontSize: 21,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                      const Expanded(child: _GoldRule()),
                    ]),
                    const SizedBox(height: 14),
                    GridView.count(
                      crossAxisCount: 3,
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      crossAxisSpacing: 9,
                      mainAxisSpacing: 10,
                      childAspectRatio: .92,
                      children: [
                        _QuickActionCard(
                          title: 'المخزون',
                          icon: Icons.inventory_2_rounded,
                          onTap: () => _open(const InventoryScreen()),
                        ),
                        _QuickActionCard(
                          title: 'نقطة البيع',
                          icon: Icons.point_of_sale_rounded,
                          onTap: () => _open(const SalesScreen()),
                        ),
                        _QuickActionCard(
                          title: 'الزبائن',
                          icon: Icons.groups_rounded,
                          onTap: () => _open(const CustomersScreen()),
                        ),
                        _QuickActionCard(
                          title: 'التقارير',
                          icon: Icons.query_stats_rounded,
                          onTap: () => _open(const ReportsScreen()),
                        ),
                        _QuickActionCard(
                          title: 'المصاريف',
                          icon: Icons.account_balance_wallet_rounded,
                          onTap: () => _open(const ExpensesScreen()),
                        ),
                        _QuickActionCard(
                          title: 'الموردون',
                          icon: Icons.local_shipping_rounded,
                          onTap: () => _open(const SuppliersScreen()),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    _RecentSalesCard(
                      sales: _recentSales,
                      onViewAll: () => _open(const SalesScreen()),
                    ),
                  ],
                ),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _GoldRule extends StatelessWidget {
  const _GoldRule();
  @override
  Widget build(BuildContext context) => Container(
        height: 3,
        margin: const EdgeInsets.symmetric(horizontal: 7),
        decoration: BoxDecoration(
          color: _gold,
          borderRadius: BorderRadius.circular(5),
          boxShadow: const [
            BoxShadow(color: Colors.black26, blurRadius: 4, offset: Offset(0, 2)),
          ],
        ),
      );
}

class _QuickActionCard extends StatelessWidget {
  const _QuickActionCard({
    required this.title,
    required this.icon,
    required this.onTap,
  });
  final String title;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(19),
        elevation: 5,
        shadowColor: Colors.black45,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(19),
          child: Ink(
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF087044), Color(0xFF003D29)],
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
              ),
              borderRadius: BorderRadius.circular(19),
              border: Border.all(color: _gold, width: 2),
              boxShadow: const [
                BoxShadow(
                  color: Colors.black26,
                  blurRadius: 5,
                  offset: Offset(0, 3),
                ),
              ],
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 8),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, color: _gold, size: 47),
                  const SizedBox(height: 10),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      title,
                      maxLines: 1,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w900,
                        fontSize: 17,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.title,
    required this.value,
    required this.icon,
  });
  final String title, value;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 9),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFF087044), Color(0xFF003D29)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(19),
          border: Border.all(color: _gold, width: 2),
          boxShadow: const [
            BoxShadow(
              color: Colors.black38,
              blurRadius: 8,
              offset: Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: _gold, size: 35),
            const SizedBox(height: 7),
            Text(
              title,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: _cream,
                fontSize: 12,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                value,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w900,
                  fontSize: 18,
                ),
              ),
            ),
          ],
        ),
      );
}

class _RecentSalesCard extends StatelessWidget {
  const _RecentSalesCard({required this.sales, required this.onViewAll});
  final List<Map<String, Object?>> sales;
  final VoidCallback onViewAll;

  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(
          color: const Color(0xFFFCFBF5).withOpacity(.98),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: _gold, width: 1.4),
        ),
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 3),
            child: Row(children: [
              const Icon(Icons.history_rounded, color: Color(0xFF07563F)),
              const SizedBox(width: 7),
              const Expanded(
                child: Text(
                  'آخر العمليات',
                  style: TextStyle(fontWeight: FontWeight.w900, fontSize: 18),
                ),
              ),
              TextButton(onPressed: onViewAll, child: const Text('عرض الكل')),
            ]),
          ),
          if (sales.isEmpty)
            const Padding(
              padding: EdgeInsets.all(18),
              child: Text('لا توجد عمليات بعد'),
            )
          else
            ...sales.map((sale) {
              final id = sale['id'];
              final amount = (sale['amount'] as num?)?.toDouble() ?? 0;
              final date = DateTime.tryParse(
                  sale['created_at'] as String? ?? '');
              final isPayment = sale['type'] == 'payment';
              final label = sale['label'] as String? ?? '';
              return ListTile(
                dense: true,
                leading: CircleAvatar(
                  backgroundColor: const Color(0xFFE5F3E3),
                  child: Icon(
                    isPayment
                        ? Icons.payments_rounded
                        : Icons.receipt_long,
                    color: const Color(0xFF2D8545),
                  ),
                ),
                title: Text(
                  isPayment
                      ? 'دفعة من: $label'
                      : 'فاتورة رقم #${id.toString().padLeft(5, '0')}',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                subtitle: Text(
                  date == null
                      ? (isPayment ? 'دفعة زبون' : 'فاتورة بيع')
                      : formatDate(date),
                ),
                trailing: Text(
                  formatMoney(amount),
                  style: const TextStyle(
                    color: Color(0xFF167344),
                    fontWeight: FontWeight.w900,
                  ),
                ),
              );
            }),
        ]),
      );
}

class _BottomItem extends StatelessWidget {
  const _BottomItem({
    required this.icon,
    required this.label,
    required this.onTap,
    this.selected = false,
  });
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool selected;

  @override
  Widget build(BuildContext context) => Expanded(
        child: InkWell(
          onTap: onTap,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                color: selected ? _gold : Colors.white70,
                size: 25,
              ),
              const SizedBox(height: 4),
              Text(
                label,
                style: TextStyle(
                  color: selected ? _gold : Colors.white70,
                  fontSize: 11,
                  fontWeight:
                      selected ? FontWeight.w900 : FontWeight.normal,
                ),
              ),
            ],
          ),
        ),
      );
}

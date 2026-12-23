// ignore_for_file: deprecated_member_use

import 'dart:async';

import 'package:flutter/material.dart' hide Text;
import '../widgets/auto_text.dart';
import '../db/app_database.dart';
import '../services/expiry_notification_service.dart';
import '../utils/format.dart';
import '../services/app_strings.dart';
import '../services/pos_session.dart';
import 'pos_mode_screen.dart';
import 'pos_sell_screen.dart';
import 'pos_customers_screen.dart';
import 'pos_sales_screen.dart';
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
  int _lowStockCount = 0, _invoiceCount = 0, _expiredCount = 0, _nearExpiryCount = 0;
  double _sales = 0, _profit = 0;
  List<Map<String, Object?>> _recentSales = [];
  bool _notificationsOff = false;

  PosSession? get _pos => PosSessionStore.instance.session.value;

  void _onSessionChanged() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    PosSessionStore.instance.session.addListener(_onSessionChanged);
    _refreshStats();
    unawaited(_checkNotifications());
  }

  @override
  void dispose() {
    PosSessionStore.instance.session.removeListener(_onSessionChanged);
    super.dispose();
  }

  Future<void> _checkNotifications() async {
    final enabled = await ExpiryNotificationService.areEnabled().catchError((_) => true);
    if (mounted) setState(() => _notificationsOff = !enabled);
  }

  Future<void> _enableNotifications() async {
    final granted = await ExpiryNotificationService.requestPermission().catchError((_) => false);
    if (!mounted) return;
    setState(() => _notificationsOff = !granted);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(AppStrings.current(granted
          ? 'تم تفعيل إشعارات الصلاحية'
          : 'الإشعارات متوقفة. يمكنك تفعيلها من إعدادات الهاتف ثم الإشعارات.')),
    ));
  }

  Future<void> _refreshStats() async {
    unawaited(ExpiryNotificationService.refreshSchedule().catchError((_) {}));
    final values = await Future.wait([
      AppDatabase.instance.getLowStockProducts(),
      AppDatabase.instance.getSalesTotals(DateTime.now()),
      AppDatabase.instance.getRecentOperations(),
      AppDatabase.instance.getExpiryAlerts(),
    ]);
    if (!mounted) return;
    final totals = values[1] as Map<String, Object?>;
    _sales = (totals['sales'] as num?)?.toDouble() ?? 0;
    _profit = _sales - ((totals['cost'] as num?)?.toDouble() ?? 0) -
        ((totals['expenses'] as num?)?.toDouble() ?? 0);
    _invoiceCount = (totals['count'] as num?)?.toInt() ?? 0;
    _recentSales = (values[2] as List<Map<String, Object?>>).take(3).toList();
    final expiryAlerts = values[3] as List<Map<String, Object?>>;
    final expired = expiryAlerts.where((row) => ((row['days_left'] as num?)?.toInt() ?? 0) < 0).length;
    setState(() {
      _lowStockCount = (values[0] as List).length;
      _expiredCount = expired;
      _nearExpiryCount = expiryAlerts.length - expired;
    });
  }

  void _open(Widget page) => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => page),
      ).then((_) => _refreshStats());

  @override
  Widget build(BuildContext context) {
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
                asset: 'gold_home',
                label: AppStrings.current('الرئيسية'),
                selected: true,
                onTap: () {},
              ),
              if (PosAccess.canViewReports(_pos))
                _BottomItem(
                  asset: 'gold_reports',
                  label: AppStrings.current('التقارير'),
                  onTap: () => _open(const ReportsScreen()),
                ),
              _BottomItem(
                asset: 'gold_invoices',
                label: AppStrings.current('الفواتير'),
                onTap: () => _open(_pos?.isSeller == true ? const PosSalesScreen() : const SalesScreen()),
              ),
              _BottomItem(
                icon: Icons.more_horiz_rounded,
                label: AppStrings.current('المزيد'),
                onTap: () => _open(PosAccess.canUseBackupAndImport(_pos)
                    ? const SettingsScreen()
                    : const PosModeScreen()),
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
              const SizedBox(width: 48),
              Expanded(
                child: Directionality(
                  textDirection: TextDirection.ltr,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Image.asset('assets/images/gold_cart.png', width: 40, height: 40),
                      const SizedBox(width: 10),
                      const Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            'متجري',
                            style: TextStyle(
                              color: _gold,
                              fontSize: 39,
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
              ),
              if (_notificationsOff)
                IconButton(
                  tooltip: AppStrings.current('تفعيل إشعارات الصلاحية'),
                  onPressed: _enableNotifications,
                  icon: const Icon(Icons.notifications_off_outlined, color: Color(0xFFD9A441), size: 27),
                ),
              IconButton(
                tooltip: AppStrings.current('الإعدادات'),
                onPressed: () => _open(PosAccess.canUseBackupAndImport(_pos)
                        ? const SettingsScreen()
                        : const PosModeScreen()),
                icon: Image.asset('assets/images/gold_settings.png', width: 27, height: 27),
              ),
            ]),
          ),
          Expanded(
            child: LayoutBuilder(builder: (context, box) {
              // Scale all home blocks so the six service cards fit one screen
              // (proportions follow the approved reference design).
              final s = (box.maxHeight / 1355).clamp(.46, .62).toDouble();
              final heroHeight = 560 * s;
              final heroSpacer = 527 * s;
              final cardW = (box.maxWidth - 24 - 18) / 3;
              final cardH = 204 * s;
              return Stack(children: [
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
                  'assets/images/matjari_hero.webp',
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
                      height: 208 * s,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (PosAccess.canViewReports(_pos)) ...[
                            Expanded(
                              child: _StatCard(
                                title: AppStrings.current('الأرباح الصافية'),
                                value: formatDashMoney(_profit),
                                unit: 'د.ج',
                                asset: 'icon_profit',
                              ),
                            ),
                            const SizedBox(width: 7),
                          ],
                          Expanded(
                            child: _StatCard(
                              title: AppStrings.current('إجمالي المبيعات'),
                              value: formatDashMoney(_sales),
                              unit: 'د.ج',
                              asset: 'icon_sales',
                            ),
                          ),
                          const SizedBox(width: 7),
                          Expanded(
                            child: _StatCard(
                              title: AppStrings.current('عدد الفواتير'),
                              value: '$_invoiceCount',
                              asset: 'icon_invoices',
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (PosAccess.canManageInventory(_pos) && _lowStockCount > 0) ...[
                      const SizedBox(height: 10),
                      Material(
                        color: const Color(0xFFFFD982),
                        borderRadius: BorderRadius.circular(14),
                        child: ListTile(
                          leading: const Icon(Icons.warning_amber_rounded,
                              color: Color(0xFF9B4200), size: 28),
                          title: Text(
                            '${AppStrings.current('تنبيه')}: $_lowStockCount ${AppStrings.current('منتجات منخفضة المخزون')}',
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
                    if (PosAccess.canManageInventory(_pos) && _expiredCount > 0) ...[
                      const SizedBox(height: 10),
                      Material(
                        color: const Color(0xFFFFD9DE),
                        borderRadius: BorderRadius.circular(14),
                        child: ListTile(
                          leading: const Icon(Icons.error_outline, color: Color(0xFFB42318), size: 28),
                          title: Text(
                            '${AppStrings.current('تحذير')}: $_expiredCount ${AppStrings.current('منتجات منتهية الصلاحية')}',
                            style: const TextStyle(fontWeight: FontWeight.w800, color: Color(0xFF8A1C13)),
                          ),
                          trailing: const Icon(Icons.chevron_left, color: Color(0xFF8A1C13)),
                          onTap: () => _open(const InventoryScreen()),
                        ),
                      ),
                    ],
                    if (PosAccess.canManageInventory(_pos) && _nearExpiryCount > 0) ...[
                      const SizedBox(height: 10),
                      Material(
                        color: const Color(0xFFFFE7C2),
                        borderRadius: BorderRadius.circular(14),
                        child: ListTile(
                          leading: const Icon(Icons.schedule, color: Color(0xFF9B5700), size: 28),
                          title: Text(
                            '${AppStrings.current('تنبيه')}: $_nearExpiryCount ${AppStrings.current('منتجات قاربت على الانتهاء')}',
                            style: const TextStyle(fontWeight: FontWeight.w800, color: Color(0xFF754000)),
                          ),
                          trailing: const Icon(Icons.chevron_left, color: Color(0xFF754000)),
                          onTap: () => _open(const InventoryScreen()),
                        ),
                      ),
                    ],
                    SizedBox(height: 35 * s),
                    Row(children: [
                      const Expanded(child: _GoldRule()),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 22, vertical: 6),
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
                        child: Text(
                          AppStrings.current('الخدمات الرئيسية'),
                          style: const TextStyle(
                            color: _gold,
                            fontSize: 19,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                      const Expanded(child: _GoldRule()),
                    ]),
                    SizedBox(height: 23 * s),
                    GridView.count(
                      crossAxisCount: 3,
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      crossAxisSpacing: 9,
                      mainAxisSpacing: 30 * s,
                      childAspectRatio: cardW / cardH,
                      children: [
                        _QuickActionCard(
                          title: AppStrings.current('الزبائن'),
                          asset: 'icon_customers',
                          iconHeight: 100 * s,
                          onTap: () => _open(_pos?.isSeller == true ? const PosCustomersScreen() : const CustomersScreen()),
                        ),
                        _QuickActionCard(
                          title: AppStrings.current('نقطة البيع'),
                          asset: 'icon_pos',
                          iconHeight: 100 * s,
                          onTap: () => _open(_pos != null ? const PosSellScreen() : const SalesScreen()),
                        ),
                        if (PosAccess.canManageInventory(_pos))
                          _QuickActionCard(
                            title: AppStrings.current('المخزون'),
                            asset: 'icon_inventory',
                            iconHeight: 100 * s,
                            onTap: () => _open(const InventoryScreen()),
                          ),
                        if (PosAccess.canManageSuppliers(_pos))
                          _QuickActionCard(
                            title: AppStrings.current('الموردون'),
                            asset: 'icon_suppliers',
                            iconHeight: 100 * s,
                            onTap: () => _open(const SuppliersScreen()),
                          ),
                        if (PosAccess.canManageExpenses(_pos))
                          _QuickActionCard(
                            title: AppStrings.current('المصاريف'),
                            asset: 'icon_expenses',
                            iconHeight: 100 * s,
                            onTap: () => _open(const ExpensesScreen()),
                          ),
                        if (PosAccess.canViewReports(_pos))
                          _QuickActionCard(
                            title: AppStrings.current('التقارير'),
                            asset: 'icon_reports',
                            iconHeight: 100 * s,
                            onTap: () => _open(const ReportsScreen()),
                          ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    _RecentSalesCard(
                      sales: _recentSales,
                      onViewAll: () => _open(_pos?.isSeller == true ? const PosSalesScreen() : const SalesScreen()),
                    ),
                  ],
                ),
              ),
              ]);
            }),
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
    required this.asset,
    required this.onTap,
    this.iconHeight = 62,
  });
  final String title;
  final String asset;
  final VoidCallback onTap;
  final double iconHeight;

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
              padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 6),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SizedBox(
                    height: iconHeight,
                    child: Image.asset('assets/images/$asset.png',
                        fit: BoxFit.contain),
                  ),
                  const SizedBox(height: 6),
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
    required this.asset,
    this.unit,
  });
  final String title, value;
  final String asset;
  final String? unit;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 6),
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
            SizedBox(
              height: 25,
              child: Image.asset('assets/images/$asset.png',
                  fit: BoxFit.contain),
            ),
            const SizedBox(height: 4),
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
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                textDirection: TextDirection.ltr,
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  if (unit != null)
                    Text('$unit ',
                        style: const TextStyle(
                            color: _cream,
                            fontSize: 12,
                            fontWeight: FontWeight.w700)),
                  Text(value,
                      style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w900,
                          fontSize: 22)),
                ],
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
              Expanded(
                child: Text(
                  AppStrings.current('آخر العمليات'),
                  style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18),
                ),
              ),
              TextButton(onPressed: onViewAll, child: Text(AppStrings.current('عرض الكل'))),
            ]),
          ),
          if (sales.isEmpty)
            Padding(
              padding: const EdgeInsets.all(18),
              child: Text(AppStrings.current('لا توجد عمليات بعد')),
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
                      ? (isPayment ? AppStrings.current('دفعة زبون') : AppStrings.current('فاتورة بيع'))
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
    this.icon,
    this.asset,
    required this.label,
    required this.onTap,
    this.selected = false,
  });
  final IconData? icon;
  final String? asset;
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
              if (asset != null)
                Opacity(
                  opacity: selected ? 1 : .75,
                  child: Image.asset('assets/images/$asset.png',
                      width: 30, height: 30),
                )
              else
                Icon(
                  icon,
                  color: selected ? _gold : Colors.white70,
                  size: 28,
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

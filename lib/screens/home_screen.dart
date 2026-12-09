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

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _search = TextEditingController();
  late Future<List<Customer>> _customers;
  double _total = 0, _today = 0;
  int _lowStockCount = 0;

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
      AppDatabase.instance.getTotalDebt(),
      AppDatabase.instance.getCollectedToday(),
      AppDatabase.instance.getLowStockProducts(),
    ]);
    if (!mounted) return;
    setState(() { _total = values[0] as double; _today = values[1] as double; _lowStockCount = (values[2] as List).length; });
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
      appBar: AppBar(
        title: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(AppBrand.nameArabic, style: TextStyle(fontWeight: FontWeight.w800)),
          Text(AppBrand.tagline, style: TextStyle(fontSize: 12, color: Colors.black54)),
        ]),
        actions: [
          IconButton(tooltip: 'الإعدادات', onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SettingsScreen())), icon: const Icon(Icons.settings_outlined)),
          IconButton(tooltip: 'تحديث', onPressed: _reload, icon: const Icon(Icons.refresh)),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _addCustomer, icon: const Icon(Icons.person_add_alt_1), label: const Text('زبون جديد'),
      ),
      body: RefreshIndicator(
        onRefresh: _reload,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 100), children: [
          Row(children: [
            Expanded(child: _StatCard(title: 'إجمالي الديون', value: formatMoney(_total), icon: Icons.account_balance_wallet, color: const Color(0xFFB45309))),
            const SizedBox(width: 10),
            Expanded(child: _StatCard(title: 'المحصل اليوم', value: formatMoney(_today), icon: Icons.payments_outlined, color: const Color(0xFF16835F))),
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
          const Text('إدارة المحل', style: TextStyle(
            fontSize: 18, fontWeight: FontWeight.w800, color: Color(0xFF163C32))),
          const SizedBox(height: 10),
          LayoutBuilder(builder: (context, constraints) {
            final columns = constraints.maxWidth < 360 ? 1 : 2;
            return GridView.count(
              crossAxisCount: columns,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisSpacing: 10,
              mainAxisSpacing: 10,
              childAspectRatio: columns == 1 ? 4.2 : 2.65,
              children: [
                _QuickActionCard(
                  title: 'إدارة المخزون',
                  subtitle: 'المنتجات والكميات',
                  icon: Icons.inventory_2_outlined,
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const InventoryScreen())),
                ),
                _QuickActionCard(
                  title: 'المبيعات',
                  subtitle: 'فواتير البيع',
                  icon: Icons.point_of_sale_outlined,
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SalesScreen())),
                ),
                _QuickActionCard(
                  title: 'المصاريف',
                  subtitle: 'تسجيل ومتابعة المصاريف',
                  icon: Icons.receipt_long_outlined,
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ExpensesScreen())),
                ),
              ],
            );
          }),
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
  Widget build(BuildContext context) => Material(
    color: Colors.white,
    borderRadius: BorderRadius.circular(18),
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: const Color(0xFFE5F1EC),
              borderRadius: BorderRadius.circular(13),
            ),
            child: Icon(icon, color: const Color(0xFF176B57), size: 23),
          ),
          const SizedBox(width: 12),
          Expanded(child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, maxLines: 1, softWrap: false,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
              const SizedBox(height: 3),
              Text(subtitle, maxLines: 1, softWrap: false,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.black54, fontSize: 11)),
            ],
          )),
          const Icon(Icons.chevron_left, color: Color(0xFF8A9992), size: 20),
        ]),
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

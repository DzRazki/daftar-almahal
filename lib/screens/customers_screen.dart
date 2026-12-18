// ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart';
import '../db/app_database.dart';
import '../models/customer.dart';
import '../utils/format.dart';
import '../services/app_locale.dart';
import '../services/app_strings.dart';
import 'customer_detail_screen.dart';

import '../widgets/entry_form_page.dart';

class CustomersScreen extends StatefulWidget {
  const CustomersScreen({super.key});
  @override
  State<CustomersScreen> createState() => _CustomersScreenState();
}

class _CustomersScreenState extends State<CustomersScreen> {
  final _search = TextEditingController();
  late Future<List<Customer>> _customers;
  late Future<double> _totalCustomerDebt;

  @override
  void initState() {
    super.initState();
    _customers = AppDatabase.instance.getCustomers();
    _totalCustomerDebt = _loadTotalCustomerDebt();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<double> _loadTotalCustomerDebt() async {
    final customers = await AppDatabase.instance.getCustomers();
    return customers.fold<double>(0, (total, customer) =>
        total + (customer.balance > 0 ? customer.balance : 0));
  }

  void _reload() {
    setState(() {
      _customers = AppDatabase.instance.getCustomers(query: _search.text.trim());
      _totalCustomerDebt = _loadTotalCustomerDebt();
    });
  }

  Future<void> _addCustomer() async {
    final name = TextEditingController();
    final phone = TextEditingController();
    final note = TextEditingController();
    final saved = await Navigator.push<bool>(context, MaterialPageRoute(
      builder: (_) => EntryFormPage(
        title: AppStrings.current('إضافة زبون جديد'),
        subtitle: AppStrings.current('أدخل بيانات الزبون لحفظ حسابه ومتابعة معاملاته'),
        icon: Icons.person_add_alt_1_rounded,
        fields: [
          TextField(controller: name, autofocus: true, textInputAction: TextInputAction.next,
            decoration: InputDecoration(labelText: AppStrings.current('اسم الزبون *'), prefixIcon: Icon(Icons.person_outline), border: OutlineInputBorder())),
          TextField(controller: phone, keyboardType: TextInputType.phone,
            decoration: InputDecoration(labelText: AppStrings.current('رقم الهاتف'), prefixIcon: Icon(Icons.phone_outlined), border: OutlineInputBorder())),
          TextField(controller: note, maxLines: 3,
            decoration: InputDecoration(labelText: AppStrings.current('ملاحظة'), prefixIcon: Icon(Icons.notes), border: OutlineInputBorder())),
        ],
        onSave: () async {
          if (name.text.trim().isEmpty) return false;
          await AppDatabase.instance.addCustomer(Customer(
            id: null, name: name.text.trim(), phone: phone.text.trim(),
            note: note.text.trim(), createdAt: DateTime.now(),
          ));
          return true;
        },
      ),
    ));
    name.dispose(); phone.dispose(); note.dispose();
    if (saved == true) _reload();
  }

  
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<String>(
    valueListenable: AppLocale.language,
    builder: (context, language, _) => _buildLocalized(context),
  );
Widget _buildLocalized(BuildContext context) => ValueListenableBuilder<String>(
    valueListenable: AppLocale.language,
    builder: (context, language, _) => Scaffold(
    appBar: AppBar(
      title: Text(AppStrings.current('الزبائن'), style: TextStyle(fontWeight: FontWeight.w900)),
      actions: [
        IconButton(tooltip: AppStrings.current('تحديث'), onPressed: _reload, icon: const Icon(Icons.refresh)),
      ],
    ),
    floatingActionButton: FloatingActionButton.extended(
      onPressed: _addCustomer,
      icon: const Icon(Icons.person_add_alt_1),
      label: Text(AppStrings.current('زبون جديد')),
    ),
    body: Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
        child: TextField(
          controller: _search,
          onChanged: (_) => _reload(),
          decoration: InputDecoration(
            hintText: AppStrings.current('ابحث باسم الزبون أو رقم الهاتف'),
            prefixIcon: const Icon(Icons.search),
            filled: true,
            fillColor: const Color(0xFFF0F5F2),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
          ),
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
        child: FutureBuilder<double>(
          future: _totalCustomerDebt,
          builder: (context, snapshot) {
            final total = snapshot.data ?? 0;
            return Card(
              margin: EdgeInsets.zero,
              color: const Color(0xFF003D2B),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                child: Row(children: [
                  const Icon(Icons.account_balance_wallet_outlined, color: Colors.white, size: 28),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(AppStrings.current('الديون على عاتق الزبائن'),
                      style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white)),
                  ),
                  Text(snapshot.connectionState == ConnectionState.waiting ? '...' : formatMoney(total),
                    style: const TextStyle(fontWeight: FontWeight.w900, color: Colors.white)),
                ]),
              ),
            );
          },
        ),
      ),
      Expanded(child: FutureBuilder<List<Customer>>(
        future: _customers,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
          if (snapshot.hasError) return Center(child: Text(AppStrings.current('تعذر تحميل قائمة الزبائن')));
          final customers = snapshot.data ?? [];
          if (customers.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.people_outline, size: 58, color: Colors.black38),
                    const SizedBox(height: 12),
                    Text(
                      AppStrings.current(_search.text.isEmpty ? 'لا يوجد زبائن بعد' : 'لا توجد نتائج مطابقة'),
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
                    ),
                    if (_search.text.isEmpty)
                      Text(
                        AppStrings.current('اضغط على «زبون جديد» لإضافة أول زبون'),
                        style: TextStyle(color: Colors.black54),
                      ),
                  ],
                ),
              ),
            );
          }

          return ListView.builder(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 90),
            itemCount: customers.length,
            itemBuilder: (context, index) {
              final customer = customers[index];
              return Card(
                margin: const EdgeInsets.only(bottom: 9),
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                  leading: CircleAvatar(
                    backgroundColor: const Color(0xFFE5F1EC),
                    child: Text(customer.name.isEmpty ? '?' : customer.name.characters.first,
                      style: const TextStyle(color: Color(0xFF176B57), fontWeight: FontWeight.bold)),
                  ),
                  title: Text(customer.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text(customer.phone.isEmpty ? AppStrings.current('لا يوجد رقم هاتف') : customer.phone),
                  trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                    Text(formatMoney(customer.balance), style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: customer.balance > 0 ? const Color(0xFFB45309) : const Color(0xFF16835F))),
                    Text(AppStrings.current('الرصيد'), style: const TextStyle(fontSize: 11, color: Colors.black45)),
                  ]),
                  onTap: () async {
                    await Navigator.push(context, MaterialPageRoute(builder: (_) => CustomerDetailScreen(customerId: customer.id!)));
                    _reload();
                  },
                ),
              );
            },
          );
        },
      )),
    ]),
    ),
  );
}

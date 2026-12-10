// ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart';
import '../db/app_database.dart';
import '../models/customer.dart';
import '../utils/format.dart';
import 'customer_detail_screen.dart';

class CustomersScreen extends StatefulWidget {
  const CustomersScreen({super.key});
  @override
  State<CustomersScreen> createState() => _CustomersScreenState();
}

class _CustomersScreenState extends State<CustomersScreen> {
  final _search = TextEditingController();
  late Future<List<Customer>> _customers;

  @override
  void initState() {
    super.initState();
    _customers = AppDatabase.instance.getCustomers();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _reload() {
    setState(() => _customers = AppDatabase.instance.getCustomers(query: _search.text.trim()));
  }

  Future<void> _addCustomer() async {
    final name = TextEditingController();
    final phone = TextEditingController();
    final note = TextEditingController();
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('إضافة زبون جديد'),
        content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: name, autofocus: true, textInputAction: TextInputAction.next,
            decoration: const InputDecoration(labelText: 'اسم الزبون *')),
          const SizedBox(height: 10),
          TextField(controller: phone, keyboardType: TextInputType.phone,
            decoration: const InputDecoration(labelText: 'رقم الهاتف')),
          const SizedBox(height: 10),
          TextField(controller: note, decoration: const InputDecoration(labelText: 'ملاحظة')),
        ])),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حفظ')),
        ],
      ),
    );
    if (saved == true) {
      if (name.text.trim().isEmpty) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('اسم الزبون مطلوب')));
      } else {
        await AppDatabase.instance.addCustomer(Customer(
          id: null, name: name.text.trim(), phone: phone.text.trim(),
          note: note.text.trim(), createdAt: DateTime.now(),
        ));
        _reload();
      }
    }
    name.dispose();
    phone.dispose();
    note.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('الزبائن', style: TextStyle(fontWeight: FontWeight.w900)),
      actions: [
        IconButton(tooltip: 'تحديث', onPressed: _reload, icon: const Icon(Icons.refresh)),
      ],
    ),
    floatingActionButton: FloatingActionButton.extended(
      onPressed: _addCustomer,
      icon: const Icon(Icons.person_add_alt_1),
      label: const Text('زبون جديد'),
    ),
    body: Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
        child: TextField(
          controller: _search,
          onChanged: (_) => _reload(),
          decoration: InputDecoration(
            hintText: 'ابحث باسم الزبون أو رقم الهاتف',
            prefixIcon: const Icon(Icons.search),
            filled: true,
            fillColor: const Color(0xFFF0F5F2),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
          ),
        ),
      ),
      Expanded(child: FutureBuilder<List<Customer>>(
        future: _customers,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
          if (snapshot.hasError) return const Center(child: Text('تعذر تحميل قائمة الزبائن'));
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
                      _search.text.isEmpty ? 'لا يوجد زبائن بعد' : 'لا توجد نتائج مطابقة',
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
                    ),
                    if (_search.text.isEmpty)
                      const Text(
                        'اضغط على «زبون جديد» لإضافة أول زبون',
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
                  subtitle: Text(customer.phone.isEmpty ? 'لا يوجد رقم هاتف' : customer.phone),
                  trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                    Text(formatMoney(customer.balance), style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: customer.balance > 0 ? const Color(0xFFB45309) : const Color(0xFF16835F))),
                    const Text('الرصيد', style: TextStyle(fontSize: 11, color: Colors.black45)),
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
  );
}

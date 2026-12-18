// ignore_for_file: deprecated_member_use, use_build_context_synchronously

import '../services/app_locale.dart';
import 'package:flutter/material.dart';
import '../db/app_database.dart';
import '../utils/format.dart';
import '../widgets/entry_form_page.dart';
import 'purchase_invoice_form_page.dart';
import 'supplier_return_form_page.dart';
import 'supplier_document_detail_page.dart';
import 'invoice_photo_import_page.dart';
import 'invoice_excel_import_page.dart';
import '../services/app_strings.dart';
import 'supplier_profiles_import_page.dart';

class SuppliersScreen extends StatefulWidget {
  const SuppliersScreen({super.key});
  @override
  State<SuppliersScreen> createState() => _SuppliersScreenState();
}

class _SuppliersScreenState extends State<SuppliersScreen> {
  final _search = TextEditingController();
  late Future<List<Map<String, Object?>>> _suppliers;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _reload() {
    _suppliers = AppDatabase.instance.getSuppliers(query: _search.text);
    if (mounted) setState(() {});
  }

  Future<void> _editSupplier([Map<String, Object?>? old]) async {
    final name = TextEditingController(text: old?['name']?.toString() ?? '');
    final phone = TextEditingController(text: old?['phone']?.toString() ?? '');
    final address = TextEditingController(text: old?['address']?.toString() ?? '');
    final email = TextEditingController(text: old?['email']?.toString() ?? '');
    final nif = TextEditingController(text: old?['nif']?.toString() ?? '');
    final rc = TextEditingController(text: old?['rc']?.toString() ?? '');
    final nis = TextEditingController(text: old?['nis']?.toString() ?? '');
    final note = TextEditingController(text: old?['note']?.toString() ?? '');
    final saved = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => EntryFormPage(
      title: old == null ? 'إضافة مورد' : 'تعديل بيانات المورد',
      subtitle: 'بيانات الموردين ومتابعة المشتريات والمستحقات',
      icon: Icons.handshake_outlined,
      fields: [
        TextField(controller: name, autofocus: true, decoration: const InputDecoration(labelText: 'اسم المورد *', prefixIcon: Icon(Icons.person_outline), border: OutlineInputBorder())),
        TextField(controller: phone, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'رقم الهاتف', prefixIcon: Icon(Icons.phone_outlined), border: OutlineInputBorder())),
        TextField(controller: address, maxLines: 2, decoration: InputDecoration(labelText: AppStrings.current('العنوان'), prefixIcon: const Icon(Icons.location_on_outlined), border: const OutlineInputBorder())),
        TextField(controller: email, keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(labelText: 'البريد الإلكتروني', prefixIcon: Icon(Icons.email_outlined), border: OutlineInputBorder())),
        TextField(controller: nif, decoration: const InputDecoration(labelText: 'الرقم الجبائي NIF', border: OutlineInputBorder())),
        TextField(controller: rc, decoration: const InputDecoration(labelText: 'السجل التجاري RC', border: OutlineInputBorder())),
        TextField(controller: nis, decoration: const InputDecoration(labelText: 'NIS', border: OutlineInputBorder())),
        TextField(controller: note, maxLines: 3, decoration: const InputDecoration(labelText: 'ملاحظات', prefixIcon: Icon(Icons.notes), border: OutlineInputBorder())),
      ],
      onSave: () async {
        if (name.text.trim().isEmpty) return false;
        await AppDatabase.instance.saveSupplier(
          id: old?['id'] as int?, name: name.text.trim(), phone: phone.text.trim(),
          address: address.text.trim(), email: email.text.trim(), nif: nif.text.trim(),
          rc: rc.text.trim(), nis: nis.text.trim(), note: note.text.trim(),
        );
        return true;
      },
    )));
    name.dispose(); phone.dispose(); address.dispose(); email.dispose();
    nif.dispose(); rc.dispose(); nis.dispose(); note.dispose();
    if (saved == true) _reload();
  }

  Future<void> _importSupplierProfiles() async {
    final imported = await Navigator.push<List<Map<String, String>>>(
      context,
      MaterialPageRoute(builder: (_) => const SupplierProfilesImportPage()),
    );
    if (!mounted || imported == null || imported.isEmpty) return;

    final approved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('تأكيد استيراد الموردين'),
        content: Text('سيتم فحص ${imported.length} سجل. المورد المطابق بالاسم سيُحدّث، والاسم الجديد سيُضاف. لن تُمس الفواتير أو الأرصدة أو الحركات المالية.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(AppStrings.current('إلغاء'))),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('تأكيد الاستيراد')),
        ],
      ),
    );
    if (approved != true || !mounted) return;

    try {
      final existing = List<Map<String, Object?>>.from(await AppDatabase.instance.getSuppliers());
      String key(String value) => value.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
      var added = 0;
      var updated = 0;
      for (final record in imported) {
        final name = (record['name'] ?? '').trim();
        if (name.isEmpty) continue;
        Map<String, Object?>? old;
        for (final supplier in existing) {
          if (key(supplier['name']?.toString() ?? '') == key(name)) {
            old = supplier;
            break;
          }
        }
        final savedId = await AppDatabase.instance.saveSupplier(
          id: old?['id'] as int?,
          name: name,
          phone: (record['phone'] ?? '').isNotEmpty ? record['phone']! : old?['phone']?.toString() ?? '',
          address: (record['address'] ?? '').isNotEmpty ? record['address']! : old?['address']?.toString() ?? '',
          email: (record['email'] ?? '').isNotEmpty ? record['email']! : old?['email']?.toString() ?? '',
          nif: (record['nif'] ?? '').isNotEmpty ? record['nif']! : old?['nif']?.toString() ?? '',
          rc: (record['rc'] ?? '').isNotEmpty ? record['rc']! : old?['rc']?.toString() ?? '',
          nis: (record['nis'] ?? '').isNotEmpty ? record['nis']! : old?['nis']?.toString() ?? '',
          note: (record['note'] ?? '').isNotEmpty ? record['note']! : old?['note']?.toString() ?? '',
        );
        if (old == null) {
          added++;
          existing.add({'id': savedId, 'name': name});
        } else {
          updated++;
        }
      }
      _reload();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('اكتمل الاستيراد: إضافة $added مورد وتحديث $updated مورد.')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر استيراد الموردين: $e')));
      }
    }
  }

  Future<void> _details(Map<String, Object?> supplier) async {
    final id = supplier['id'] as int;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (c) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: FutureBuilder<List<Map<String, Object?>>>(
            future: AppDatabase.instance.getSupplierEntries(id),
            builder: (context, snapshot) {
              final entries = snapshot.data ?? [];
              return SizedBox(
                height: MediaQuery.of(context).size.height * .68,
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Text(supplier['name'].toString(), style: Theme.of(context).textTheme.titleLarge, textAlign: TextAlign.center),
                  const SizedBox(height: 6),
                  Text('الرصيد المستحق للمورد: ${formatMoney((supplier['balance'] as num).toDouble())}',
                    style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFFB45309)), textAlign: TextAlign.center),
                  const SizedBox(height: 14),
                  Row(children: [
                    Expanded(child: FilledButton.icon(
                      onPressed: () async {
                        Navigator.pop(c);
                        final saved = await Navigator.push<bool>(context, MaterialPageRoute(
                          builder: (_) => PurchaseInvoiceFormPage(supplierId: id, supplierName: supplier['name'].toString()),
                        ));
                        if (saved == true) _reload();
                      },
                      icon: const Icon(Icons.add_shopping_cart),
                      label: const Text('فاتورة شراء'),
                    )),
                    const SizedBox(width: 8),
                    Expanded(child: OutlinedButton.icon(
                      onPressed: () async {
                        Navigator.pop(c);
                        final saved = await Navigator.push<bool>(context, MaterialPageRoute(
                          builder: (_) => SupplierReturnFormPage(supplierId: id, supplierName: supplier['name'].toString()),
                        ));
                        if (saved == true) _reload();
                      },
                      icon: const Icon(Icons.assignment_return),
                      label: const Text('مرتجع'),
                    )),
                  ]),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: () async {
                      Navigator.pop(c);
                      final imported = await Navigator.push<Map<String, Object?>>(
                        context,
                        MaterialPageRoute(builder: (_) => InvoicePhotoImportPage(
                          supplierName: supplier['name'].toString(),
                        )),
                      );
                      if (imported == null || !mounted) return;
                      final detected = Map<String, Object?>.from(
                        imported['supplierFields'] as Map? ?? const <String, Object?>{},
                      );
                      final updates = Map<String, String>.fromEntries(
                        detected.entries
                            .map((entry) => MapEntry(entry.key, entry.value.toString().trim()))
                            .where((entry) => entry.value.isNotEmpty),
                      );
                      if (updates.isNotEmpty) {
                        final labels = <String, String>{
                          'name': 'اسم المورد', 'phone': 'الهاتف', 'address': 'العنوان',
                          'email': 'البريد الإلكتروني', 'nif': 'NIF', 'rc': 'RC', 'nis': 'NIS',
                        };
                        final approved = await showDialog<bool>(
                          context: context,
                          builder: (dialogContext) => AlertDialog(
                            title: const Text('تحديث بيانات المورد؟'),
                            content: SingleChildScrollView(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Text('استخرج التطبيق البيانات التالية من الصورة. لن يتم تحديثها إلا بموافقتك:'),
                                  const SizedBox(height: 10),
                                  ...updates.entries.map((entry) => Padding(
                                    padding: const EdgeInsets.only(bottom: 6),
                                    child: Text('${labels[entry.key] ?? entry.key}: ${entry.value}'),
                                  )),
                                ],
                              ),
                            ),
                            actions: [
                              TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('تخطي')),
                              FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('تحديث بيانات المورد')),
                            ],
                          ),
                        );
                        if (approved == true) {
                          await AppDatabase.instance.saveSupplier(
                            id: id,
                            name: updates['name'] ?? supplier['name'].toString(),
                            phone: updates['phone'] ?? supplier['phone']?.toString() ?? '',
                            address: updates['address'] ?? supplier['address']?.toString() ?? '',
                            email: updates['email'] ?? supplier['email']?.toString() ?? '',
                            nif: updates['nif'] ?? supplier['nif']?.toString() ?? '',
                            rc: updates['rc'] ?? supplier['rc']?.toString() ?? '',
                            nis: updates['nis'] ?? supplier['nis']?.toString() ?? '',
                            note: supplier['note']?.toString() ?? '',
                          );
                          _reload();
                        }
                      }
                      final rawItems = imported['items'] as List? ?? const [];
                      final initialItems = rawItems
                          .whereType<Map>()
                          .map((item) => Map<String, Object?>.from(item))
                          .toList();
                      final saved = await Navigator.push<bool>(
                        context,
                        MaterialPageRoute(builder: (_) => PurchaseInvoiceFormPage(
                          supplierId: id,
                          supplierName: supplier['name'].toString(),
                          initialInvoiceNumber: imported['invoiceNumber']?.toString(),
                          initialItems: initialItems,
                        )),
                      );
                      if (saved == true) _reload();
                    },
                    icon: const Icon(Icons.document_scanner_outlined),
                    label: const Text('استيراد فاتورة من صورة'),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: () async {
                      Navigator.pop(c);
                      final imported = await Navigator.push<Map<String, Object?>>(
                        context,
                        MaterialPageRoute(builder: (_) => InvoiceExcelImportPage(
                          supplierName: supplier['name'].toString(),
                        )),
                      );
                      if (imported == null || !mounted) return;
                      final invoices = (imported['invoices'] as List? ?? const [])
                          .whereType<Map>()
                          .map((item) => Map<String, Object?>.from(item))
                          .toList();
                      if (invoices.isEmpty) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('لم يتم العثور على فواتير صالحة في الملف.')),
                        );
                        return;
                      }
                      final summary = invoices.map((invoice) =>
                        '• ${invoice['supplierName']} — ${(invoice['items'] as List).length} صنف').join('\n');
                      final approved = await showDialog<bool>(
                        context: context,
                        builder: (dialogContext) => AlertDialog(
                          title: const Text('مراجعة استيراد Excel'),
                          content: SingleChildScrollView(child: Text(
                            'تم التعرف على ${invoices.length} فاتورة من أوراق الملف:\n\n$summary\n\nستُفتح كل فاتورة للمراجعة قبل الحفظ. هل تريد المتابعة؟',
                          )),
                          actions: [
                            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(AppStrings.current('إلغاء'))),
                            FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: Text(AppStrings.current('متابعة'))),
                          ],
                        ),
                      );
                      if (approved != true || !mounted) return;

                      var savedCount = 0;
                      for (final invoice in invoices) {
                        final supplierName = (invoice['supplierName'] ?? '').toString().trim();
                        if (supplierName.isEmpty) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('اسم المورد غير محدد في إحدى الأوراق؛ أوقفنا الاستيراد لتجنب ربط الفاتورة بمورد خاطئ.')),
                          );
                          break;
                        }
                        final allSuppliers = await AppDatabase.instance.getSuppliers();
                        final normalized = supplierName.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();
                        final matched = allSuppliers.where((item) =>
                          item['name'].toString().toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim() == normalized
                        ).toList();
                        final supplierId = matched.isNotEmpty
                          ? matched.first['id'] as int
                          : await AppDatabase.instance.saveSupplier(
                              name: supplierName,
                              phone: '',
                              note: '',
                            );
                        final rawItems = invoice['items'] as List? ?? const [];
                        final initialItems = rawItems.whereType<Map>()
                          .map((item) => Map<String, Object?>.from(item)).toList();
                        final saved = await Navigator.push<bool>(
                          context,
                          MaterialPageRoute(builder: (_) => PurchaseInvoiceFormPage(
                            supplierId: supplierId,
                            supplierName: supplierName,
                            initialInvoiceNumber: invoice['invoiceNumber']?.toString(),
                            initialItems: initialItems,
                          )),
                        );
                        if (saved != true) break;
                        savedCount++;
                      }
                      if (!mounted) return;
                      _reload();
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('تم حفظ $savedCount من أصل ${invoices.length} فاتورة بعد المراجعة.')),
                      );
                    },
                    icon: const Icon(Icons.table_view_outlined),
                    label: const Text('استيراد فواتير الموردين من Excel'),
                  ),
                  const Divider(height: 24),
                  const Text('كشف حساب المورد', style: TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  Expanded(child: snapshot.connectionState == ConnectionState.waiting
                    ? const Center(child: CircularProgressIndicator())
                    : entries.isEmpty
                      ? const Center(child: Text('لا توجد حركات مسجلة'))
                      : ListView.builder(itemCount: entries.length, itemBuilder: (_, i) {
                          final e = entries[i];
                          final purchase = e['type'] == 'purchase';
                          final returned = e['type'] == 'return';
                          final refund = e['type'] == 'refund';
                          final date = DateTime.tryParse(e['created_at'] as String? ?? '');
                          return ListTile(
                            dense: true,
                            onTap: purchase || returned
                                ? () {
                                    Navigator.pop(c);
                                    Navigator.push(context, MaterialPageRoute(
                                      builder: (_) => SupplierDocumentDetailPage(
                                        documentId: e['id'] as int,
                                        isReturn: returned,
                                      ),
                                    ));
                                  }
                                : null,
                            leading: Icon(
                              purchase ? Icons.shopping_bag_outlined
                                : returned ? Icons.assignment_return_outlined
                                : refund ? Icons.account_balance_wallet_outlined
                                : Icons.payments_outlined,
                              color: purchase ? Colors.deepOrange
                                : returned ? Colors.red
                                : Colors.green,
                            ),
                            title: Text(
                              purchase ? 'فاتورة شراء'
                                : returned ? 'مرتجع للمورد'
                                : refund ? 'استرداد نقدي من المورد'
                                : 'دفعة للمورد',
                            ),
                            subtitle: Text('${e['note']} • ${date == null ? '' : formatDate(date)}'),
                            trailing: Text(formatMoney((e['amount'] as num).toDouble()), style: const TextStyle(fontWeight: FontWeight.bold)),
                          );
                        })),
                ]),
              );
            },
          ),
        ),
      ),
    );
    _reload();
  }

  
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<String>(
    valueListenable: AppLocale.language,
    builder: (context, language, _) => _buildLocalized(context),
  );
Widget _buildLocalized(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('إدارة الموردين')),
    floatingActionButton: FloatingActionButton.extended(
      onPressed: () => _editSupplier(), icon: const Icon(Icons.person_add_alt_1), label: const Text('مورد جديد'),
    ),
    body: Column(children: [
      Padding(
        padding: const EdgeInsets.all(16),
        child: TextField(controller: _search, onChanged: (_) => _reload(),
          decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'ابحث عن مورد بالاسم أو الهاتف')),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: OutlinedButton.icon(
          onPressed: _importSupplierProfiles,
          icon: const Icon(Icons.file_upload_outlined),
          label: const Text('استيراد معلومات الموردين من صورة أو Excel'),
        ),
      ),
      Expanded(child: FutureBuilder<List<Map<String, Object?>>>(
        future: _suppliers,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
          if (snapshot.hasError) return const Center(child: Text('تعذر تحميل الموردين'));
          final rows = snapshot.data ?? [];
          if (rows.isEmpty) return const Center(child: Text('لا يوجد موردون بعد. أضف أول مورد للبدء.'));
          return ListView.builder(itemCount: rows.length, itemBuilder: (context, i) {
            final s = rows[i];
            final balance = (s['balance'] as num).toDouble();
            return Card(
              margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
              child: ListTile(
                leading: const CircleAvatar(child: Icon(Icons.handshake_outlined)),
                title: Text(s['name'].toString(), style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text(s['phone'].toString().isEmpty ? 'لا يوجد رقم هاتف' : s['phone'].toString()),
                trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Text(formatMoney(balance), style: TextStyle(fontWeight: FontWeight.bold, color: balance > 0 ? Colors.deepOrange : Colors.green)),
                  const Text('المستحق', style: TextStyle(fontSize: 11, color: Colors.black54)),
                ]),
                onTap: () => _details(s),
                onLongPress: () => _editSupplier(s),
              ),
            );
          });
        },
      )),
    ]),
  );
}

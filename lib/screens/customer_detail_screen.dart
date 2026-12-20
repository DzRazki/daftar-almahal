// ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart' hide Text;
import '../widgets/auto_text.dart';
import '../services/app_strings.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:share_plus/share_plus.dart';
import '../db/app_database.dart';
import '../models/customer.dart';
import '../models/ledger_entry.dart';
import '../utils/format.dart';
import '../services/report_service.dart';
import '../widgets/document_language_sheet.dart';

class CustomerDetailScreen extends StatefulWidget {
  CustomerDetailScreen({super.key, required this.customerId});
  final int customerId;
  @override
  State<CustomerDetailScreen> createState() => _CustomerDetailScreenState();
}

class _CustomerDetailScreenState extends State<CustomerDetailScreen> {
  Customer? _customer;
  List<LedgerEntry> _entries = [];
  bool _loading = true;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    final customer = await AppDatabase.instance.getCustomer(widget.customerId);
    final entries = await AppDatabase.instance.getEntries(widget.customerId);
    if (!mounted) return;
    setState(() { _customer = customer; _entries = entries; _loading = false; });
  }

  Future<void> _addEntry(EntryType type, [LedgerEntry? old]) async {
    final amount = TextEditingController(text: old?.amount.toString() ?? '');
    final note = TextEditingController(text: old?.note ?? '');
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(old != null ? 'تعديل العملية' : type == EntryType.debt ? 'تسجيل دين جديد' : 'تسجيل دفعة'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: amount, autofocus: true, keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(labelText: AppStrings.current('المبلغ'), suffixText: currencyLabel())),
          SizedBox(height: 10),
          TextField(controller: note, decoration: InputDecoration(labelText: AppStrings.current('ملاحظة (اختياري)'))),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(AppStrings.current('إلغاء'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(AppStrings.current('حفظ'))),
        ],
      ),
    );
    final value = parseAmount(amount.text);
    if (result == true && value != null) {
      final entry = LedgerEntry(
        id: old?.id, customerId: widget.customerId, type: old?.type ?? type,
        amount: value, note: note.text.trim(), createdAt: old?.createdAt ?? DateTime.now(),
      );
      if (old == null) { await AppDatabase.instance.addEntry(entry); }
      else { await AppDatabase.instance.updateEntry(entry); }
      await _load();
    } else if (result == true && value == null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(AppStrings.current('أدخل مبلغاً صحيحاً أكبر من صفر'))));
    }
    amount.dispose(); note.dispose();
  }

  Future<void> _deleteEntry(LedgerEntry entry) async {
    final yes = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: Text(AppStrings.current('حذف العملية؟')),
      content: Text(AppStrings.current('سيتم تحديث رصيد الزبون بعد الحذف.')),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(AppStrings.current('إلغاء'))),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(AppStrings.current('حذف'))),
      ],
    ));
    if (yes == true) { await AppDatabase.instance.deleteEntry(entry.id!); await _load(); }
  }

  Future<void> _remind() async {
    final phone = (_customer?.phone ?? '').replaceAll(RegExp(r'[^0-9+]'), '');
    if (phone.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(AppStrings.current('أضف رقم هاتف الزبون أولاً'))));
      return;
    }
    var normalized = phone.startsWith('+') ? phone.substring(1) : phone;
    if (normalized.startsWith('0')) normalized = '213${normalized.substring(1)}';
    final message = Uri.encodeComponent('السلام عليكم، نذكركم بأن رصيدكم في دفتر المحل هو ${formatMoney(_customer?.balance ?? 0)}. شكراً لكم.');
    final uri = Uri.parse('https://wa.me/$normalized?text=$message');
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication) && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(AppStrings.current('تعذر فتح واتساب'))));
    }
  }


  Future<void> _exportStatement() async {
    final lang = await pickDocumentLanguage(context);
    if (lang == null || !mounted) return;
    try {
      final file = await ReportService.createCustomerStatementPdf(_customer!, _entries, lang: lang);
      await Share.shareXFiles(
        [XFile(file.path)],
        text: AppStrings.current('كشف حساب ${_customer!.name} - دفتر المحل'),
      );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذر إنشاء كشف الحساب: $error')),
        );
      }
    }
  }

  Future<void> _deleteCustomer() async {
    final yes = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: Text(AppStrings.current('حذف الزبون؟')),
      content: Text(AppStrings.current('سيتم حذف الزبون وجميع عملياته نهائياً.')),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(AppStrings.current('إلغاء'))),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(AppStrings.current('حذف نهائياً'))),
      ],
    ));
    if (yes == true && mounted) {
      await AppDatabase.instance.deleteCustomer(widget.customerId);
      if (mounted) Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return Scaffold(body: Center(child: CircularProgressIndicator()));
    final c = _customer;
    if (c == null) return Scaffold(body: Center(child: Text(AppStrings.current('الزبون غير موجود'))));
    return Scaffold(
      appBar: AppBar(
        title: Text(c.name, style: TextStyle(fontWeight: FontWeight.bold)),
        actions: [
          IconButton(tooltip: AppStrings.current('تصدير كشف الحساب PDF'), onPressed: _exportStatement, icon: Icon(Icons.picture_as_pdf_outlined)),
          IconButton(tooltip: AppStrings.current('تذكير واتساب'), onPressed: _remind, icon: Icon(Icons.chat_outlined)),
          IconButton(tooltip: AppStrings.current('حذف الزبون'), onPressed: _deleteCustomer, icon: Icon(Icons.delete_outline)),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _addEntry(EntryType.debt),
        icon: Icon(Icons.add), label: Text(AppStrings.current('تسجيل دين')),
      ),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 100), children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: [Color(0xFF176B57), Color(0xFF104B3D)]),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('الرصيد الحالي', style: TextStyle(color: Colors.white70)),
            SizedBox(height: 8),
            Text(formatMoney(c.balance), style: TextStyle(color: Colors.white, fontSize: 27, fontWeight: FontWeight.w800)),
            if (c.phone.isNotEmpty) ...[
              SizedBox(height: 8),
              Text(c.phone, style: TextStyle(color: Colors.white70)),
            ],
            if (c.note.isNotEmpty) ...[
              SizedBox(height: 8),
              Text(c.note, style: TextStyle(color: Colors.white70)),
            ],
          ]),
        ),
        SizedBox(height: 14),
        Row(children: [
          Expanded(child: OutlinedButton.icon(
            onPressed: () => _addEntry(EntryType.payment),
            icon: Icon(Icons.payments_outlined), label: Text(AppStrings.current('تسجيل دفعة')),
            style: OutlinedButton.styleFrom(minimumSize: Size(0, 48)),
          )),
          SizedBox(width: 10),
          Expanded(child: FilledButton.icon(
            onPressed: _remind, icon: Icon(Icons.message_outlined),
            label: Text(AppStrings.current('تذكير واتساب')), style: FilledButton.styleFrom(minimumSize: Size(0, 48)),
          )),
        ]),
        SizedBox(height: 22),
        Text('سجل العمليات', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        SizedBox(height: 10),
        if (_entries.isEmpty)
          Padding(padding: EdgeInsets.all(25), child: Center(child: Text('لا توجد عمليات مسجلة بعد', style: TextStyle(color: Colors.black54))))
        else
          ..._entries.map((e) => Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              leading: CircleAvatar(
                backgroundColor: e.isDebt ? Color(0xFFFFF1DB) : Color(0xFFE4F4EC),
                child: Icon(e.isDebt ? Icons.arrow_upward : Icons.arrow_downward,
                  color: e.isDebt ? Color(0xFFB45309) : Color(0xFF16835F)),
              ),
              title: Text(e.isDebt ? 'دين' : 'دفعة', style: TextStyle(fontWeight: FontWeight.bold)),
              subtitle: Text('${formatDate(e.createdAt)}${e.note.isEmpty ? '' : '\n${e.note}'}'),
              isThreeLine: e.note.isNotEmpty,
              trailing: Text('${e.isDebt ? '+' : '-'}${formatMoney(e.amount)}',
                style: TextStyle(fontWeight: FontWeight.bold, color: e.isDebt ? Color(0xFFB45309) : Color(0xFF16835F))),
              onTap: () => _addEntry(e.type, e),
              onLongPress: () => _deleteEntry(e),
            ),
          )),
        SizedBox(height: 8),
        Text('اضغط على العملية لتعديلها، أو اضغط مطولاً لحذفها.', textAlign: TextAlign.center,
          style: TextStyle(fontSize: 11, color: Colors.black45)),
      ]),
    );
  }
}

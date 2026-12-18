// ignore_for_file: deprecated_member_use

import '../services/app_locale.dart';
import 'package:flutter/material.dart';
import '../db/app_database.dart';
import '../utils/format.dart';
import '../services/app_strings.dart';

import '../widgets/entry_form_page.dart';

class ExpensesScreen extends StatefulWidget {
 const ExpensesScreen({super.key});
 @override State<ExpensesScreen> createState()=>_ExpensesScreenState();
}
class _ExpensesScreenState extends State<ExpensesScreen>{
 late Future<List<Map<String,Object?>>> items;
 double total=0;
 double supplierPaymentsTotal=0;
 @override void initState(){super.initState();reload();}
 Future<void> reload()async{
  final list=AppDatabase.instance.getExpenses();
  final sum=await AppDatabase.instance.getExpensesTotal();
  final supplierSum=await AppDatabase.instance.getSupplierPaymentsTotal();
  if(mounted)setState((){items=list;total=sum;supplierPaymentsTotal=supplierSum;});
 }
 Future<void> _addOtherExpense() async {
  final title=TextEditingController(),cat=TextEditingController(),amount=TextEditingController(),note=TextEditingController();
  final saved=await Navigator.push<bool>(context,MaterialPageRoute(builder:(_)=>EntryFormPage(
   title:'تسجيل مصروف',subtitle:'سجل مصروفات المحل لمتابعة صافي الأرباح',icon:Icons.account_balance_wallet_outlined,
   fields:[
    TextField(controller:title,decoration:const InputDecoration(labelText:'بيان المصروف *',prefixIcon:Icon(Icons.description_outlined),border:OutlineInputBorder())),
    TextField(controller:cat,decoration:const InputDecoration(labelText:'التصنيف',prefixIcon:Icon(Icons.category_outlined),border:OutlineInputBorder())),
    TextField(controller:amount,keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:const InputDecoration(labelText:'المبلغ *',prefixIcon:Icon(Icons.payments_outlined),border:OutlineInputBorder())),
    TextField(controller:note,maxLines:3,decoration:const InputDecoration(labelText:'ملاحظة',prefixIcon:Icon(Icons.notes),border:OutlineInputBorder())),
   ],
   onSave:() async{
    final n=double.tryParse(amount.text.trim().replaceAll(',','.'));
    if(title.text.trim().isEmpty||n==null||n<=0)return false;
    await AppDatabase.instance.addExpense(title:title.text.trim(),category:cat.text.trim(),amount:n,note:note.text.trim());
    return true;
   },
  )));
  for(final x in [title,cat,amount,note]){x.dispose();}
  if(saved==true)await reload();
 }

 Future<void> add() async {
  final kind = await showDialog<String>(context: context, builder: (d) => AlertDialog(
   title: const Text('نوع العملية'),
   content: Column(mainAxisSize: MainAxisSize.min, children: [
    ListTile(leading: const Icon(Icons.handshake_outlined), title: const Text('تخليص مورد'), subtitle: const Text('دفع كلي أو جزئي لفاتورة شراء'), onTap: () => Navigator.pop(d, 'supplier')),
    ListTile(leading: const Icon(Icons.receipt_long), title: const Text('مصاريف أخرى'), subtitle: const Text('كهرباء، كراء، نقل...'), onTap: () => Navigator.pop(d, 'other')),
   ]),
  ));
  if (kind == 'supplier') {
   await _addSupplierPayment();
  } else if (kind == 'other') {
   await _addOtherExpense();
  }
 }

 Future<void> _addSupplierPayment() async {
  final suppliers = await AppDatabase.instance.getSuppliers();
  if (!mounted) return;
  if (suppliers.isEmpty) {
   ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('أضف المورد أولاً')));
   return;
  }
  int selectedSupplier = suppliers.first['id'] as int;
  int? selectedInvoice;
  var invoiceFuture = AppDatabase.instance.getSupplierInvoiceBalance(selectedSupplier);
  final amount = TextEditingController();
  final note = TextEditingController();
  final saved = await showDialog<bool>(context: context, builder: (dialogContext) => StatefulBuilder(
   builder: (dialogContext, setDialogState) => AlertDialog(
    title: const Text('تخليص فاتورة مورد'),
    content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
     DropdownButtonFormField<int>(
      value: selectedSupplier,
      isExpanded: true,
      decoration: const InputDecoration(labelText: 'المورد', border: OutlineInputBorder()),
      items: suppliers.map((s) => DropdownMenuItem<int>(value: s['id'] as int, child: Text(s['name'].toString(), overflow: TextOverflow.ellipsis))).toList(),
      onChanged: (value) {
       if (value == null) return;
       setDialogState(() { selectedSupplier = value; selectedInvoice = null; amount.clear(); invoiceFuture = AppDatabase.instance.getSupplierInvoiceBalance(value); });
      },
     ),
     const SizedBox(height: 12),
     FutureBuilder<List<Map<String,Object?>>>(
      future: invoiceFuture,
      builder: (context, snapshot) {
       final rows = snapshot.data ?? [];
       if (snapshot.connectionState == ConnectionState.waiting) return const LinearProgressIndicator();
       if (rows.isEmpty) return const Align(alignment: Alignment.centerRight, child: Text('لا توجد فواتير غير مخلصة لهذا المورد'));
       return DropdownButtonFormField<int>(
        value: selectedInvoice,
        isExpanded: true,
        decoration: const InputDecoration(labelText: 'فاتورة الشراء', border: OutlineInputBorder()),
        items: rows.map((invoice) {
         final remaining = (invoice['remaining'] as num).toDouble();
         final number = invoice['invoice_number'].toString().isEmpty ? invoice['id'].toString() : invoice['invoice_number'].toString();
         return DropdownMenuItem<int>(value: invoice['id'] as int, child: Text('فاتورة $number • متبقي ${remaining.toStringAsFixed(2)}', overflow: TextOverflow.ellipsis));
        }).toList(),
        onChanged: (value) {
         final row = rows.firstWhere((x) => x['id'] == value);
         setDialogState(() { selectedInvoice = value; amount.text = (row['remaining'] as num).toString(); });
        },
       );
      },
     ),
     const SizedBox(height: 12),
     TextField(controller: amount, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'مبلغ الدفعة *', border: OutlineInputBorder())),
     const SizedBox(height: 12),
     TextField(controller: note, decoration: const InputDecoration(labelText: 'ملاحظة (اختياري)', border: OutlineInputBorder())),
    ])),
    actions: [
     TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(AppStrings.current('إلغاء'))),
     FilledButton(onPressed: selectedInvoice == null ? null : () async {
      final value = double.tryParse(amount.text.trim().replaceAll(',', '.'));
      if (value == null || value <= 0) {
       ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('أدخل مبلغاً صحيحاً')));
       return;
      }
      try {
       await AppDatabase.instance.payPurchaseInvoice(invoiceId: selectedInvoice!, amount: value, note: note.text.trim());
       if (dialogContext.mounted) Navigator.pop(dialogContext, true);
      } catch (e) {
       if (dialogContext.mounted) ScaffoldMessenger.of(dialogContext).showSnackBar(SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))));
      }
     }, child: const Text('تأكيد الدفع')),
    ],
   ),
  ));
  amount.dispose(); note.dispose();
  if (saved == true) await reload();
 }

 
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<String>(
    valueListenable: AppLocale.language,
    builder: (context, language, _) => _buildLocalized(context),
  );
Widget _buildLocalized(BuildContext context) =>Scaffold(
  appBar:AppBar(title:const Text('مصاريف المحل')),
  floatingActionButton:FloatingActionButton.extended(onPressed:add,icon:const Icon(Icons.add),label:const Text('مصروف جديد')),
  body:Column(children:[
   Container(width:double.infinity,margin:const EdgeInsets.all(16),padding:const EdgeInsets.all(18),decoration:BoxDecoration(color:Theme.of(context).colorScheme.primaryContainer,borderRadius:BorderRadius.circular(18)),
    child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
     const Text('مصاريف التشغيل'),
     const SizedBox(height:6),
     Text(formatMoney(total),style:Theme.of(context).textTheme.headlineSmall),
     const Divider(height:20),
     Row(children:[
      const Expanded(child:Text('تسديدات الموردين')),
      Text(formatMoney(supplierPaymentsTotal),style:const TextStyle(fontWeight:FontWeight.bold)),
     ]),
    ])),
   Expanded(child:FutureBuilder<List<Map<String,Object?>>>(future:items,builder:(c,s){
    if(s.connectionState==ConnectionState.waiting)return const Center(child:CircularProgressIndicator());
    if(s.hasError)return const Center(child:Text('تعذر تحميل المصاريف'));
    final rows=s.data??[];if(rows.isEmpty)return const Center(child:Text('لا توجد مصاريف'));
    return ListView.builder(itemCount:rows.length,itemBuilder:(c,i){final e=rows[i];return Card(margin:const EdgeInsets.symmetric(horizontal:16,vertical:4),child:ListTile(
     leading:const Icon(Icons.receipt_long),title:Text(e['title'].toString()),subtitle:Text('${e['category'] == 'supplier_payment' ? 'تخليص مورد' : e['category']} • ${formatDate(DateTime.parse(e['created_at'] as String))}'),
     trailing:Text(formatMoney((e['amount'] as num).toDouble()),style:const TextStyle(color:Colors.deepOrange,fontWeight:FontWeight.bold)),
     onLongPress:e['category'] == 'supplier_payment' ? null : ()async{final yes=await showDialog<bool>(context:context,builder:(d)=>AlertDialog(title:const Text('حذف المصروف؟'),actions:[TextButton(onPressed:()=>Navigator.pop(d,false),child:Text(AppStrings.current('إلغاء'))),FilledButton(onPressed:()=>Navigator.pop(d,true),child:Text(AppStrings.current('حذف')))]));if(yes==true){await AppDatabase.instance.deleteExpense(e['id'] as int);await reload();}}
    ));});
   }))
  ]));
}

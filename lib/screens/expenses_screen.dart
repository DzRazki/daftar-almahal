// ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart';
import '../db/app_database.dart';
import '../utils/format.dart';
import '../widgets/entry_form_page.dart';

class ExpensesScreen extends StatefulWidget {
 const ExpensesScreen({super.key});
 @override State<ExpensesScreen> createState()=>_ExpensesScreenState();
}
class _ExpensesScreenState extends State<ExpensesScreen>{
 late Future<List<Map<String,Object?>>> items;
 double total=0;
 @override void initState(){super.initState();reload();}
 Future<void> reload()async{
  final list=AppDatabase.instance.getExpenses();final sum=await AppDatabase.instance.getExpensesTotal();
  if(mounted)setState((){items=list;total=sum;});
 }
 Future<void> add() async {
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

 @override Widget build(BuildContext context)=>Scaffold(
  appBar:AppBar(title:const Text('مصاريف المحل')),
  floatingActionButton:FloatingActionButton.extended(onPressed:add,icon:const Icon(Icons.add),label:const Text('مصروف جديد')),
  body:Column(children:[
   Container(width:double.infinity,margin:const EdgeInsets.all(16),padding:const EdgeInsets.all(18),decoration:BoxDecoration(color:Theme.of(context).colorScheme.primaryContainer,borderRadius:BorderRadius.circular(18)),
    child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[const Text('إجمالي المصاريف'),const SizedBox(height:6),Text(formatMoney(total),style:Theme.of(context).textTheme.headlineSmall)])),
   Expanded(child:FutureBuilder<List<Map<String,Object?>>>(future:items,builder:(c,s){
    if(s.connectionState==ConnectionState.waiting)return const Center(child:CircularProgressIndicator());
    if(s.hasError)return const Center(child:Text('تعذر تحميل المصاريف'));
    final rows=s.data??[];if(rows.isEmpty)return const Center(child:Text('لا توجد مصاريف'));
    return ListView.builder(itemCount:rows.length,itemBuilder:(c,i){final e=rows[i];return Card(margin:const EdgeInsets.symmetric(horizontal:16,vertical:4),child:ListTile(
     leading:const Icon(Icons.receipt_long),title:Text(e['title'].toString()),subtitle:Text('${e['category']} • ${formatDate(DateTime.parse(e['created_at'] as String))}'),
     trailing:Text(formatMoney((e['amount'] as num).toDouble()),style:const TextStyle(color:Colors.deepOrange,fontWeight:FontWeight.bold)),
     onLongPress:()async{final yes=await showDialog<bool>(context:context,builder:(d)=>AlertDialog(title:const Text('حذف المصروف؟'),actions:[TextButton(onPressed:()=>Navigator.pop(d,false),child:const Text('إلغاء')),FilledButton(onPressed:()=>Navigator.pop(d,true),child:const Text('حذف'))]));if(yes==true){await AppDatabase.instance.deleteExpense(e['id'] as int);await reload();}}
    ));});
   }))
  ]));
}

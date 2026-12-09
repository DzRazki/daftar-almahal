// ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart';
import '../db/app_database.dart';
import '../utils/format.dart';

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
 Future<void> add()async{
  final title=TextEditingController(),cat=TextEditingController(),amount=TextEditingController(),note=TextEditingController();
  final ok=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(
   title:const Text('تسجيل مصروف'),
   content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
    TextField(controller:title,decoration:const InputDecoration(labelText:'بيان المصروف')),
    TextField(controller:cat,decoration:const InputDecoration(labelText:'التصنيف')),
    TextField(controller:amount,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'المبلغ')),
    TextField(controller:note,decoration:const InputDecoration(labelText:'ملاحظة')),
   ])),
   actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('إلغاء')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('حفظ'))]));
  final n=double.tryParse(amount.text.replaceAll(',','.'));
  if(ok==true&&title.text.trim().isNotEmpty&&n!=null&&n>0){await AppDatabase.instance.addExpense(title:title.text.trim(),category:cat.text.trim(),amount:n,note:note.text.trim());await reload();}
  else if(ok==true&&mounted){ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('أدخل بياناً ومبلغاً صحيحاً')));}
  for(final x in [title,cat,amount,note]){x.dispose();}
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

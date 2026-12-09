// ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart';
import 'package:excel/excel.dart';
import 'package:file_picker/file_picker.dart';
import '../db/app_database.dart';
import '../utils/format.dart';

class InventoryScreen extends StatefulWidget {
 const InventoryScreen({super.key});
 @override State<InventoryScreen> createState()=>_InventoryScreenState();
}
class _InventoryScreenState extends State<InventoryScreen>{
 final search=TextEditingController();
 late Future<List<Map<String,Object?>>> items;
 @override void initState(){super.initState();reload();}
 @override void dispose(){search.dispose();super.dispose();}
 void reload()=>setState(()=>items=AppDatabase.instance.getProducts(query:search.text));
 Future<void> importExcel() async {
  try {
   final picked=await FilePicker.platform.pickFiles(type:FileType.custom,allowedExtensions:['xlsx'],withData:true);
   if(picked==null)return;
   final bytes=picked.files.single.bytes;
   if(bytes==null)throw Exception('تعذر قراءة الملف');
   final workbook=Excel.decodeBytes(bytes);
   if(workbook.tables.isEmpty)throw Exception('ملف Excel لا يحتوي على ورقة بيانات');
   final sheet=workbook.tables.values.first;
   if(sheet.rows.length<2)throw Exception('لا توجد منتجات في الملف');
   String cellText(List<Data?> row,int index)=>index<row.length?(row[index]?.value?.toString().trim()??''):'';
   double number(List<Data?> row,int index,[double fallback=0]){
    final value=double.tryParse(cellText(row,index).replaceAll(',','.'));
    return value??fallback;
   }
   var imported=0;
   var skipped=0;
   for(var i=1;i<sheet.rows.length;i++){
    final row=sheet.rows[i];
    final name=cellText(row,0);
    if(name.isEmpty){skipped++;continue;}
    final matches=await AppDatabase.instance.getProducts(query:name);
    Map<String,Object?>? old;
    for(final candidate in matches){
     if(candidate['name'].toString().toLowerCase()==name.toLowerCase()){old=candidate;break;}
    }
    await AppDatabase.instance.saveProduct({
     'id':old?['id'],
     'name':name,
     'category':cellText(row,1),
     'barcode':old?['barcode']??'',
     'buy_price':number(row,2),
     'sell_price':number(row,3),
     'quantity':number(row,4,old==null?0:(old['quantity'] as num).toDouble()),
     'min_quantity':number(row,5),
    });
    imported++;
   }
   reload();
   if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('تم استيراد $imported منتج، وتجاوز $skipped صفوف فارغة')));
  }catch(error){
   if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('تعذر استيراد Excel: $error')));
  }
 }
 Future<void> edit([Map<String,Object?>? old])async{
  final name=TextEditingController(text:old==null?'':old['name'].toString());
  final cat=TextEditingController(text:old==null?'':old['category'].toString());
  final buy=TextEditingController(text:old==null?'0':old['buy_price'].toString());
  final sell=TextEditingController(text:old==null?'0':old['sell_price'].toString());
  final qty=TextEditingController(text:old==null?'0':old['quantity'].toString());
  final min=TextEditingController(text:old==null?'0':old['min_quantity'].toString());
  final ok=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(
   title:Text(old==null?'إضافة منتج':'تعديل منتج'),
   content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
    TextField(controller:name,decoration:const InputDecoration(labelText:'اسم المنتج')),
    TextField(controller:cat,decoration:const InputDecoration(labelText:'التصنيف')),
    TextField(controller:buy,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'سعر الشراء')),
    TextField(controller:sell,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'سعر البيع')),
    TextField(controller:qty,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'الكمية')),
    TextField(controller:min,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'حد التنبيه')),
   ])),
   actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('إلغاء')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('حفظ'))]));
  double val(String s)=>double.tryParse(s.replaceAll(',','.'))??-1;
  final b=val(buy.text),s=val(sell.text),q=val(qty.text),m=val(min.text);
  if(ok==true&&name.text.trim().isNotEmpty&&b>=0&&s>=0&&q>=0&&m>=0){
   await AppDatabase.instance.saveProduct({'id':old==null?null:old['id'],'name':name.text.trim(),'category':cat.text.trim(),'barcode':'','buy_price':b,'sell_price':s,'quantity':q,'min_quantity':m});
   reload();
  }else if(ok==true&&mounted){ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('تحقق من البيانات')));}
  for(final x in [name,cat,buy,sell,qty,min]){x.dispose();}
 }
 Future<void> move(Map<String,Object?> p,String type)async{
  final amount=TextEditingController();
  final ok=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(
   title:Text(type=='in'?'إدخال مخزون':'إخراج مخزون'),
   content:TextField(controller:amount,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'الكمية')),
   actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('إلغاء')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('تأكيد'))]));
  final n=double.tryParse(amount.text.replaceAll(',','.'));
  if(ok==true&&n!=null&&n>0){try{await AppDatabase.instance.adjustStock(p['id'] as int,type,n,'');reload();}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(e.toString())));}}
  amount.dispose();
 }
 @override Widget build(BuildContext context)=>Scaffold(
  appBar:AppBar(title:const Text('إدارة المخزون'),actions:[IconButton(tooltip:'استيراد منتجات Excel',onPressed:importExcel,icon:const Icon(Icons.file_upload_outlined))]),
  floatingActionButton:FloatingActionButton.extended(onPressed:()=>edit(),icon:const Icon(Icons.add),label:const Text('منتج جديد')),
  body:Column(children:[
   Padding(padding:const EdgeInsets.all(16),child:TextField(controller:search,onChanged:(_)=>reload(),decoration:const InputDecoration(prefixIcon:Icon(Icons.search),hintText:'بحث عن منتج'))),
   Expanded(child:FutureBuilder<List<Map<String,Object?>>>(future:items,builder:(c,s){
    if(s.connectionState==ConnectionState.waiting)return const Center(child:CircularProgressIndicator());
    if(s.hasError)return const Center(child:Text('تعذر تحميل المنتجات'));
    final rows=s.data??[];
    if(rows.isEmpty)return const Center(child:Text('لا توجد منتجات'));
    return ListView.builder(itemCount:rows.length,itemBuilder:(c,i){
     final p=rows[i];final q=(p['quantity'] as num).toDouble();final low=q<=(p['min_quantity'] as num).toDouble();
     final stockStatus=low?'منخفض':'متوفر';
     final salePrice=formatMoney((p['sell_price'] as num).toDouble());
     return Card(margin:const EdgeInsets.symmetric(horizontal:16,vertical:5),child:ListTile(
      leading:Icon(Icons.inventory_2_outlined,color:low?Colors.deepOrange:Colors.teal),
      title:Text(p['name'].toString(),style:const TextStyle(fontWeight:FontWeight.bold)),
      subtitle:Text('الكمية: $q - المخزون: $stockStatus - سعر البيع: $salePrice'),
      trailing:PopupMenuButton<String>(onSelected:(v){if(v=='edit')edit(p);if(v=='in')move(p,'in');if(v=='out')move(p,'out');},itemBuilder:(_)=>const [
       PopupMenuItem(value:'in',child:Text('إدخال كمية')),PopupMenuItem(value:'out',child:Text('إخراج كمية')),PopupMenuItem(value:'edit',child:Text('تعديل'))]),
     ));
    });
   }))
  ]));
}

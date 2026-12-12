// ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart';
import 'package:excel/excel.dart';
import 'package:file_picker/file_picker.dart';
import '../db/app_database.dart';
import '../utils/format.dart';
import '../widgets/entry_form_page.dart';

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
 Future<void> edit([Map<String,Object?>? old]) async {
  final name=TextEditingController(text:old?['name']?.toString()??'');
  final cat=TextEditingController(text:old?['category']?.toString()??'');
  final buy=TextEditingController(text:old?['buy_price']?.toString()??'0');
  final sell=TextEditingController(text:old?['sell_price']?.toString()??'0');
  final qty=TextEditingController(text:old?['quantity']?.toString()??'0');
  final min=TextEditingController(text:old?['min_quantity']?.toString()??'0');
  final saved=await Navigator.push<bool>(context,MaterialPageRoute(builder:(_)=>EntryFormPage(
   title:old==null?'إضافة منتج':'تعديل منتج',subtitle:'بيانات المنتج وأسعاره وكميته المتوفرة في المخزون',icon:Icons.inventory_2_outlined,
   fields:[
    TextField(controller:name,decoration:const InputDecoration(labelText:'اسم المنتج *',prefixIcon:Icon(Icons.shopping_bag_outlined),border:OutlineInputBorder())),
    TextField(controller:cat,decoration:const InputDecoration(labelText:'التصنيف',prefixIcon:Icon(Icons.category_outlined),border:OutlineInputBorder())),
    TextField(controller:buy,keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:const InputDecoration(labelText:'سعر الشراء',prefixIcon:Icon(Icons.price_change_outlined),border:OutlineInputBorder())),
    TextField(controller:sell,keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:const InputDecoration(labelText:'سعر البيع',prefixIcon:Icon(Icons.sell_outlined),border:OutlineInputBorder())),
    TextField(controller:qty,keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:const InputDecoration(labelText:'الكمية الحالية',prefixIcon:Icon(Icons.numbers),border:OutlineInputBorder())),
    TextField(controller:min,keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:const InputDecoration(labelText:'حد التنبيه للمخزون',prefixIcon:Icon(Icons.notifications_active_outlined),border:OutlineInputBorder())),
   ],
   onSave:() async{
    double val(String v)=>double.tryParse(v.trim().replaceAll(',','.'))??-1;
    final b=val(buy.text),sp=val(sell.text),q=val(qty.text),m=val(min.text);
    if(name.text.trim().isEmpty||b<0||sp<0||q<0||m<0)return false;
    await AppDatabase.instance.saveProduct({'id':old?['id'],'name':name.text.trim(),'category':cat.text.trim(),'barcode':old?['barcode']??'','buy_price':b,'sell_price':sp,'quantity':q,'min_quantity':m});
    return true;
   },
  )));
  for(final x in [name,cat,buy,sell,qty,min]){x.dispose();}
  if(saved==true)reload();
 }
 Future<void> move(Map<String,Object?> p,String type) async {
  final amount=TextEditingController();
  final saved=await Navigator.push<bool>(context,MaterialPageRoute(builder:(_)=>EntryFormPage(
   title:type=='in'?'إدخال مخزون':'إخراج مخزون',subtitle:'المنتج: ${p['name']} — تحديث الكمية المتوفرة',icon:type=='in'?Icons.add_box_outlined:Icons.outbox_outlined,
   fields:[TextField(controller:amount,keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:const InputDecoration(labelText:'الكمية *',prefixIcon:Icon(Icons.numbers),border:OutlineInputBorder()))],
   onSave:() async{final n=double.tryParse(amount.text.trim().replaceAll(',','.'));if(n==null||n<=0)return false;await AppDatabase.instance.adjustStock(p['id'] as int,type,n,'');return true;},
  )));
  amount.dispose();
  if(saved==true)reload();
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
     final expiryStatus=p['expiry_status']?.toString()??'ok';
     final expiryText=expiryStatus=='expired'?'منتهي: ${p['expired_quantity']}':expiryStatus=='soon'?'قريب الانتهاء: ${p['next_expiry']}':'';
     final salePrice=formatMoney((p['sell_price'] as num).toDouble());
     final itemColor=expiryStatus=='expired'?Colors.red:expiryStatus=='soon'?Colors.deepOrange:low?Colors.deepOrange:Colors.teal;
     return Card(
      color:expiryStatus=='expired'?const Color(0xFFFFE4E6):expiryStatus=='soon'?const Color(0xFFFFF7ED):null,
      margin:const EdgeInsets.symmetric(horizontal:16,vertical:5),child:ListTile(
      leading:Icon(Icons.inventory_2_outlined,color:itemColor),
      title:Text(p['name'].toString(),style:const TextStyle(fontWeight:FontWeight.bold)),
      subtitle:Text('الكمية: $q - المخزون: $stockStatus - سعر البيع: $salePrice${expiryText.isEmpty?'':' • $expiryText'}'),
      trailing:PopupMenuButton<String>(onSelected:(v){if(v=='edit')edit(p);if(v=='in')move(p,'in');if(v=='out')move(p,'out');},itemBuilder:(_)=>const [
       PopupMenuItem(value:'in',child:Text('إدخال كمية')),PopupMenuItem(value:'out',child:Text('إخراج كمية')),PopupMenuItem(value:'edit',child:Text('تعديل'))]),
     ));
    });
   }))
  ]));
}

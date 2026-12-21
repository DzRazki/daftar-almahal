// ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart' hide Text;
import '../widgets/auto_text.dart';
import '../utils/ocr_text_utils.dart';
import '../utils/xlsx_reader.dart';
import 'package:file_picker/file_picker.dart';
import '../db/app_database.dart';
import '../utils/format.dart';
import '../widgets/entry_form_page.dart';
import 'barcode_scanner_page.dart';
import '../services/app_strings.dart';
import 'supplier_return_form_page.dart';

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
   final workbook=XlsxReader.read(bytes);
   if(workbook.sheets.isEmpty)throw Exception('ملف Excel لا يحتوي على أوراق بيانات');
   final sheet=workbook.sheets.first;
   if(sheet.rows.length<2)throw Exception('لا توجد منتجات في الملف');
   String cellText(List<XlsxCell> row,int index)=>index<row.length?row[index].text.trim():'';
   double number(List<XlsxCell> row,int index,[double fallback=0]){
    if(index>=row.length)return fallback;
    final cell=row[index];
    return cell.number??OcrTextUtils.parseLocalizedNumber(cell.text)??fallback;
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
 Future<void> edit({Map<String,Object?>? old,String initialBarcode=''}) async {
  final name=TextEditingController(text:old?['name']?.toString()??'');
  final cat=TextEditingController(text:old?['category']?.toString()??'');
  final barcode=TextEditingController(text:old==null?initialBarcode:(old['barcode']?.toString()??''));
  final buy=TextEditingController(text:old?['buy_price']?.toString()??'0');
  final sell=TextEditingController(text:old?['sell_price']?.toString()??'0');
  final qty=TextEditingController(text:old?['quantity']?.toString()??'0');
  final min=TextEditingController(text:old?['min_quantity']?.toString()??'0');
  final saved=await Navigator.push<bool>(context,MaterialPageRoute(builder:(_)=>EntryFormPage(
   title:old==null?'إضافة منتج':'تعديل منتج',subtitle:'بيانات المنتج وأسعاره وكميته المتوفرة في المخزون',icon:Icons.inventory_2_outlined,
   fields:[
    TextField(controller:name,decoration:InputDecoration(labelText:AppStrings.current('اسم المنتج *'),prefixIcon:Icon(Icons.shopping_bag_outlined),border:OutlineInputBorder())),
    TextField(controller:cat,decoration:InputDecoration(labelText:AppStrings.current('التصنيف'),prefixIcon:Icon(Icons.category_outlined),border:OutlineInputBorder())),
    TextField(controller:barcode,decoration:InputDecoration(labelText:AppStrings.current('QR / الباركود'),helperText:AppStrings.current('يمكنك كتابة الرمز أو مسحه بالكاميرا لربطه بهذا المنتج'),prefixIcon:const Icon(Icons.qr_code_2),border:const OutlineInputBorder(),suffixIcon:IconButton(tooltip:AppStrings.current('مسح QR أو الباركود بالكاميرا'),icon:const Icon(Icons.qr_code_scanner),onPressed:()async{final value=await Navigator.push<String>(context,MaterialPageRoute(builder:(_)=>const BarcodeScannerPage()));if(value!=null&&mounted)setState(()=>barcode.text=value);}))),
    TextField(controller:buy,keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:InputDecoration(labelText:AppStrings.current('سعر الشراء'),prefixIcon:Icon(Icons.price_change_outlined),border:OutlineInputBorder())),
    TextField(controller:sell,keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:InputDecoration(labelText:AppStrings.current('سعر البيع'),prefixIcon:Icon(Icons.sell_outlined),border:OutlineInputBorder())),
    TextField(controller:qty,keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:InputDecoration(labelText:AppStrings.current('الكمية الحالية'),prefixIcon:Icon(Icons.numbers),border:OutlineInputBorder())),
    TextField(controller:min,keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:InputDecoration(labelText:AppStrings.current('حد التنبيه للمخزون'),prefixIcon:Icon(Icons.notifications_active_outlined),border:OutlineInputBorder())),
   ],
   onSave:() async{
    double val(String v)=>double.tryParse(v.trim().replaceAll(',','.'))??-1;
    final b=val(buy.text),sp=val(sell.text),q=val(qty.text),m=val(min.text);
    if(name.text.trim().isEmpty||b<0||sp<0||q<0||m<0)return false;
    await AppDatabase.instance.saveProduct({'id':old?['id'],'name':name.text.trim(),'category':cat.text.trim(),'barcode':barcode.text.trim(),'buy_price':b,'sell_price':sp,'quantity':q,'min_quantity':m});
    return true;
   },
  )));
  for(final x in [name,cat,barcode,buy,sell,qty,min]){x.dispose();}
  if(saved==true)reload();
 }
 Future<void> _scanInventorySearch() async {
  final value=await Navigator.push<String>(context,MaterialPageRoute(builder:(_)=>const BarcodeScannerPage()));
  if(value==null||!mounted)return;
  final matches=await AppDatabase.instance.getProducts(query:value);
  if(!mounted)return;
  final exists=matches.any((product)=>(product['barcode']??'').toString().trim()==value);
  if(exists){
   search.text=value;
   reload();
   return;
  }
  final add=await showDialog<bool>(context:context,builder:(d)=>AlertDialog(
   title:const Text('باركود غير مسجل'),
   content:const Text('لم يتم العثور على منتج بهذا الباركود. هل تريد إضافة منتج جديد وربط الباركود به؟'),
   actions:[
    TextButton(onPressed:()=>Navigator.pop(d,false),child:Text(AppStrings.current('إلغاء'))),
    FilledButton(onPressed:()=>Navigator.pop(d,true),child:Text(AppStrings.current('إضافة منتج'))),
   ],
  ));
  if(add==true&&mounted)await edit(initialBarcode:value);
 }
 Future<void> move(Map<String,Object?> p,String type) async {
  final amount=TextEditingController();
  final saved=await Navigator.push<bool>(context,MaterialPageRoute(builder:(_)=>EntryFormPage(
   title:type=='in'?'إدخال مخزون':'إخراج مخزون',subtitle:'المنتج: ${p['name']} — تحديث الكمية المتوفرة',icon:type=='in'?Icons.add_box_outlined:Icons.outbox_outlined,
   fields:[TextField(controller:amount,keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:InputDecoration(labelText:AppStrings.current('الكمية *'),prefixIcon:Icon(Icons.numbers),border:OutlineInputBorder()))],
   onSave:() async{final n=double.tryParse(amount.text.trim().replaceAll(',','.'));if(n==null||n<=0)return false;await AppDatabase.instance.adjustStock(p['id'] as int,type,n,'');return true;},
  )));
  amount.dispose();
  if(saved==true)reload();
 }

 Future<double?> _askBatchQuantity(String title,double max) async {
  final controller=TextEditingController(text:max.toString());
  final result=await showDialog<double>(context:context,builder:(d)=>AlertDialog(
   title:Text(title),
   content:TextField(controller:controller,keyboardType:const TextInputType.numberWithOptions(decimal:true),
    decoration:InputDecoration(labelText:AppStrings.current('الكمية (المتبقي $max)'),border:const OutlineInputBorder())),
   actions:[
    TextButton(onPressed:()=>Navigator.pop(d),child:Text(AppStrings.current('إلغاء'))),
    FilledButton(onPressed:(){
     final value=double.tryParse(controller.text.trim().replaceAll(',','.'));
     if(value==null||value<=0||value>max)return;
     Navigator.pop(d,value);
    },child:Text(AppStrings.current('تأكيد'))),
   ],
  ));
  controller.dispose();
  return result;
 }

 Future<void> _disposeExpiredBatch(Map<String,Object?> batch) async {
  final max=(batch['remaining_quantity'] as num).toDouble();
  final quantity=await _askBatchQuantity('إتلاف المنتج المنتهي',max);
  if(quantity==null)return;
  try{
   await AppDatabase.instance.disposeStockBatch(batchId:batch['id'] as int,quantity:quantity,reason:'expiry',note:'إتلاف من شاشة المخزون');
   reload();
   if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('تم تسجيل الإتلاف والخسارة بسعر الشراء')));
  }catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(e.toString())));}
 }

 Future<void> _replaceExpiredBatch(Map<String,Object?> batch) async {
  final max=(batch['remaining_quantity'] as num).toDouble();
  final quantity=await _askBatchQuantity('كمية الاستبدال',max);
  if(quantity==null||!mounted)return;
  final now=DateTime.now();
  final date=await showDatePicker(context:context,initialDate:DateTime(now.year+1,now.month,now.day),
   firstDate:DateTime(now.year,now.month,now.day+1),lastDate:DateTime(now.year+20));
  if(date==null)return;
  try{
   await AppDatabase.instance.replaceExpiredBatch(batchId:batch['id'] as int,quantity:quantity,newExpiryDate:date,note:'استبدال من شاشة المخزون');
   reload();
   if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('تم تسجيل الدفعة البديلة وتاريخ صلاحيتها')));
  }catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(e.toString())));}
 }

 Future<void> _returnExpiredBatch(Map<String,Object?> batch) async {
  final saved=await Navigator.push<bool>(context,MaterialPageRoute(builder:(_)=>SupplierReturnFormPage(
   supplierId:batch['supplier_id'] as int,
   supplierName:batch['supplier_name'].toString(),
   initialInvoiceId:batch['invoice_id'] as int?,
  )));
  if(saved==true)reload();
 }
 Future<void> _archiveProduct(Map<String,Object?> product) async {
  final confirmed=await showDialog<bool>(context:context,builder:(d)=>AlertDialog(
   title:const Text('إخفاء المنتج من التصنيفات'),
   content:Text('هل تريد إزالة «${product['name']}» من قائمة المنتجات؟ ستبقى الفواتير والمبيعات السابقة محفوظة.'),
   actions:[TextButton(onPressed:()=>Navigator.pop(d,false),child:Text(AppStrings.current('إلغاء'))),FilledButton(onPressed:()=>Navigator.pop(d,true),child:const Text('إخفاء'))],
  ));
  if(confirmed!=true)return;
  try{
   await AppDatabase.instance.archiveProduct(product['id'] as int);
   reload();
   if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('تم إخفاء المنتج مع الاحتفاظ بسجلاته السابقة')));
  }catch(error){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(error.toString().replaceFirst('Exception: ',''))));}
 }

 Future<void> _showBatches(Map<String,Object?> product) async {
  await showModalBottomSheet<void>(context:context,isScrollControlled:true,builder:(sheetContext)=>SafeArea(
   child:Padding(padding:const EdgeInsets.all(16),child:SizedBox(height:MediaQuery.of(sheetContext).size.height*.7,
    child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
     Text('دفعات: ${product['name']}',style:Theme.of(sheetContext).textTheme.titleLarge),
     const SizedBox(height:10),
     Expanded(child:FutureBuilder<List<Map<String,Object?>>>(future:AppDatabase.instance.getStockBatches(productId:product['id'] as int),builder:(context,snapshot){
      if(snapshot.connectionState==ConnectionState.waiting)return const Center(child:CircularProgressIndicator());
      if(snapshot.hasError)return const Center(child:Text('تعذر تحميل دفعات المنتج'));
      final batches=snapshot.data??[];
      if(batches.isEmpty)return const Center(child:Text('لا توجد دفعات شراء مرتبطة بهذا المنتج'));
      return ListView.builder(itemCount:batches.length,itemBuilder:(context,index){
       final batch=batches[index];
       final remaining=(batch['remaining_quantity'] as num).toDouble();
       final expiry=DateTime.tryParse(batch['expiry_date']?.toString()??'');
       final now=DateTime.now();
       final expired=expiry!=null&&DateTime(expiry.year,expiry.month,expiry.day).isBefore(DateTime(now.year,now.month,now.day));
       final expiryLabel=expiry==null?'غير محددة':'${expiry.year}-${expiry.month.toString().padLeft(2,'0')}-${expiry.day.toString().padLeft(2,'0')}';
       return Card(child:ListTile(
        leading:Icon(expired?Icons.error_outline:Icons.inventory_2_outlined,color:expired?Colors.red:Colors.teal),
        title:Text('المورد: ${batch['supplier_name']}'),
        subtitle:Text('المتبقي: $remaining • الصلاحية: $expiryLabel • فاتورة: ${batch['invoice_number']}'),
        trailing:expired&&remaining>0?PopupMenuButton<String>(
         onSelected:(value){
          Navigator.pop(sheetContext);
          if(value=='dispose')_disposeExpiredBatch(batch);
          if(value=='replace')_replaceExpiredBatch(batch);
          if(value=='return')_returnExpiredBatch(batch);
         },
         itemBuilder:(_)=>const[
          PopupMenuItem(value:'dispose',child:Text('إتلاف وتسجيل الخسارة')),
          PopupMenuItem(value:'replace',child:Text('استبدال بكمية جديدة')),
          PopupMenuItem(value:'return',child:Text('إرجاع للمورد')),
         ],
        ):null,
       ));
      });
     })),
    ]),
   )),
  ));
 }

 @override Widget build(BuildContext context)=>Scaffold(
  appBar:AppBar(title:const Text('إدارة المخزون'),actions:[IconButton(tooltip:AppStrings.current('مسح باركود'),onPressed:_scanInventorySearch,icon:const Icon(Icons.qr_code_scanner)),IconButton(tooltip:AppStrings.current('استيراد منتجات Excel'),onPressed:importExcel,icon:const Icon(Icons.file_upload_outlined))]),
  floatingActionButton:FloatingActionButton.extended(onPressed:()=>edit(),icon:const Icon(Icons.add),label:const Text('منتج جديد')),
  body:Column(children:[
   Padding(padding:const EdgeInsets.all(16),child:TextField(controller:search,onChanged:(_)=>reload(),decoration:InputDecoration(prefixIcon:Icon(Icons.search),hintText:AppStrings.current('بحث عن منتج')))),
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
      onTap:()=>_showBatches(p),
      trailing:Row(mainAxisSize:MainAxisSize.min,children:[
       if(q<=0.000001)IconButton(tooltip:AppStrings.current('إزالة من التصنيفات'),onPressed:()=>_archiveProduct(p),icon:const Icon(Icons.close,color:Colors.red)),
       PopupMenuButton<String>(onSelected:(v){if(v=='edit')edit(old:p);if(v=='in')move(p,'in');if(v=='out')move(p,'out');},itemBuilder:(_)=>[
        const PopupMenuItem(value:'in',child:Text('إدخال كمية')),const PopupMenuItem(value:'out',child:Text('إخراج كمية')),PopupMenuItem(value:'edit',child:Text(AppStrings.current('تعديل')))]),
      ]),
     ));
    });
   }))
  ]));
}

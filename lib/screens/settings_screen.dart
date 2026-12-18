// ignore_for_file: deprecated_member_use, curly_braces_in_flow_control_structures, use_build_context_synchronously
import 'dart:io';
import 'package:excel/excel.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../db/app_database.dart';
import '../models/customer.dart';
import '../security/pin_confirm.dart';
import '../security/pin_security.dart';
import '../services/app_locale.dart';
import '../services/app_strings.dart';
import '../services/expiry_notification_service.dart';
import '../utils/format.dart';
import 'account_screen.dart';
import 'backup_screen.dart';
import 'reports_screen.dart';
import 'store_information_screen.dart';

String _t(String s) => AppStrings.current(s);
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});
  @override
  State<SettingsScreen> createState()=>_SettingsScreenState();
}
class _SettingsScreenState extends State<SettingsScreen> {
  bool _busy=false;
  int? _expiryAlertDays;
  bool? _dailyExpiryNotification;
  late Future<Map<String,Object?>> _expirySettingsFuture;
  @override
  void initState(){super.initState();_expirySettingsFuture=AppDatabase.instance.getExpirySettings();}
  void _snack(String s){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(s)));}
  Future<File> _writeTemp(String name,List<int> bytes) async {
    final d=await getTemporaryDirectory();return File('${d.path}/$name').writeAsBytes(bytes,flush:true);
  }
  Future<void> _run(Future<void> Function() action) async {
    if(_busy)return;setState(()=>_busy=true);
    try{await action();}catch(e){_snack(AppStrings.format('تعذرت العملية: {e}',{'e':e}));}
    finally{if(mounted)setState(()=>_busy=false);}
  }
  Future<void> _exportExcel()=>_run(() async {
    final customers=await AppDatabase.instance.getCustomers();
    final excel=Excel.createExcel();final sheet=excel[_t('حسابات الزبائن')];
    sheet.appendRow([TextCellValue(_t('الزبون')),TextCellValue(_t('الهاتف')),TextCellValue('${_t('الرصيد')} (${currencyLabel()})')]);
    for(final Customer c in customers){sheet.appendRow([TextCellValue(c.name),TextCellValue(c.phone),DoubleCellValue(c.balance)]);}
    final bytes=excel.encode();if(bytes==null)throw Exception(_t('تعذر إنشاء ملف Excel'));
    final f=await _writeTemp('daftar-almahal-customers.xlsx',bytes);
    await Share.shareXFiles([XFile(f.path)],text:_t('تقرير حسابات الزبائن - دفتر المحل'));
  });
  Future<void> _setExpiryAlertDays() async {
    final current=await AppDatabase.instance.getExpirySettings();if(!mounted)return;
    final controller=TextEditingController(text:current['alert_days'].toString());
    final value=await showDialog<int>(context:context,builder:(ctx)=>AlertDialog(
      title:Text(_t('تنبيه صلاحية المنتجات')),
      content:TextField(controller:controller,keyboardType:TextInputType.number,decoration:InputDecoration(
        labelText:_t('عدد الأيام قبل انتهاء الصلاحية'),helperText:_t('مثال: 30 يوماً للتنبيه قبل الانتهاء'),border:const OutlineInputBorder())),
      actions:[
        TextButton(onPressed:()=>Navigator.pop(ctx),child:Text(_t('إلغاء'))),
        FilledButton(onPressed:(){final n=int.tryParse(controller.text.trim());if(n!=null&&n>=0&&n<=3650)Navigator.pop(ctx,n);},child:Text(_t('حفظ'))),
      ]));
    controller.dispose();
    if(value!=null){
      await AppDatabase.instance.saveExpirySettings(alertDays:value,dailyNotification:_dailyExpiryNotification??(current['daily_notification'] as num).toInt()==1);
      if(mounted)setState((){_expiryAlertDays=value;_expirySettingsFuture=AppDatabase.instance.getExpirySettings();});
      await ExpiryNotificationService.refreshSchedule();
      _snack(AppStrings.format('تم ضبط تنبيه الصلاحية قبل {n} يوم',{'n':value}));
    }
  }
  Future<void> _setPin() async {
    final prefs=await SharedPreferences.getInstance();final existing=prefs.getString('app_pin_hash');
    if(existing!=null&&existing.isNotEmpty&&!await confirmPinForDataProtection(context))return;
    if(!mounted)return;
    final first=TextEditingController(),second=TextEditingController();
    final ok=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
      title:Text(_t('تعيين رمز PIN')),
      content:Column(mainAxisSize:MainAxisSize.min,children:[
        TextField(controller:first,keyboardType:TextInputType.number,maxLength:6,obscureText:true,decoration:InputDecoration(labelText:_t('رمز من 4 إلى 6 أرقام'))),
        TextField(controller:second,keyboardType:TextInputType.number,maxLength:6,obscureText:true,decoration:InputDecoration(labelText:_t('تأكيد الرمز'))),
      ]),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:Text(_t('إلغاء'))),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:Text(_t('حفظ')))]));
    if(ok==true){
      if(!RegExp(r'^\d{4,6}$').hasMatch(first.text)||first.text!=second.text){_snack(_t('تأكد من إدخال 4 إلى 6 أرقام متطابقة'));}
      else{
        await prefs.setString('app_pin_hash',PinSecurity.createHash(first.text));
        await prefs.remove('pin_failed_attempts');await prefs.remove('pin_lock_until_ms');
        _snack(_t('تم تعيين رمز PIN. سيُطلب عند فتح التطبيق مجدداً.'));
      }
    }
    first.dispose();second.dispose();
  }
  Future<void> _removePin() async {
    final prefs=await SharedPreferences.getInstance();final stored=prefs.getString('app_pin_hash');
    if(stored==null||stored.isEmpty||!await confirmPinForDataProtection(context))return;
    await prefs.remove('app_pin_hash');await prefs.remove('pin_failed_attempts');await prefs.remove('pin_lock_until_ms');
    _snack(_t('تم إلغاء رمز PIN'));
  }
  Widget _section(String s)=>Padding(padding:const EdgeInsets.only(top:22,bottom:8),child:Text(_t(s),style:const TextStyle(fontWeight:FontWeight.bold,fontSize:17)));
  Widget _chevron(BuildContext c)=>Icon(Directionality.of(c)==TextDirection.rtl?Icons.chevron_left:Icons.chevron_right);
  @override
  Widget build(BuildContext context)=>ValueListenableBuilder<String>(valueListenable:AppLocale.language,
    builder:(context,language,_)=>Scaffold(appBar:AppBar(title:Text(_t('الإعدادات'))),
      body:ListView(padding:const EdgeInsets.all(16),children:[
        if(_busy)const LinearProgressIndicator(),
        Card(child:ListTile(leading:const Icon(Icons.language),title:Text(_t('لغة التطبيق')),
          subtitle:Text(_t('اختر العربية أو الفرنسية أو الإنجليزية، أو اتبع لغة الهاتف')),
          trailing:DropdownButton<String>(value:language,underline:const SizedBox.shrink(),items:[
            DropdownMenuItem(value:'system',child:Text(_t('لغة الهاتف'))),
            const DropdownMenuItem(value:'ar',child:Text('العربية')),
            const DropdownMenuItem(value:'fr',child:Text('Français')),
            const DropdownMenuItem(value:'en',child:Text('English')),
          ],onChanged:(v){if(v!=null)AppLocale.setLanguage(v);}))),
        Card(child:ListTile(leading:const Icon(Icons.storefront_outlined),title:Text(_t('معلومات المتجر')),
          subtitle:Text(_t('بيانات المتجر والشعار والختم والتوقيع للفواتير')),trailing:_chevron(context),
          onTap:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>StoreInformationScreen())))),
        Card(child:ListTile(leading:const Icon(Icons.cloud_sync_outlined),title:Text(_t('الحساب والمزامنة السحابية')),
          subtitle:Text(_t('إنشاء حساب أو تسجيل الدخول لاستعادة بيانات المتجر لاحقاً')),trailing:_chevron(context),
          onTap:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>AccountScreen())))),
        Card(child:ListTile(leading:const Icon(Icons.backup_outlined,color:Color(0xFF176B57)),title:Text(_t('النسخ الاحتياطي والحفظ')),
          subtitle:Text(_t('النسخة التلقائية، الحفظ خارج التطبيق، الرفع السحابي والاسترجاع في مكان واحد')),trailing:_chevron(context),
          onTap:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>const BackupScreen())))),
        _section('التقارير'),
        Card(child:ListTile(leading:const Icon(Icons.table_view_outlined),title:Text(_t('تصدير حسابات الزبائن إلى Excel')),
          subtitle:Text(_t('إنشاء ملف XLSX قابل للفتح والتعديل')),onTap:_busy?null:_exportExcel)),
        Card(child:ListTile(leading:const Icon(Icons.analytics_outlined),title:Text(_t('التقارير الشهرية وكشف PDF')),
          subtitle:Text(_t('عرض حركة الديون والدفعات وتصدير تقرير شهري'),
          ),onTap:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>const ReportsScreen())))),
        _section('إدارة الصلاحية'),
        Card(child:Column(children:[
          ListTile(leading:const Icon(Icons.event_available_outlined),title:Text(_t('مدة التنبيه قبل انتهاء الصلاحية')),
            subtitle:Text(_t('تحديد عدد الأيام لعرض المنتجات القريبة من الانتهاء في الرئيسية والمخزون')),onTap:_setExpiryAlertDays),
          const Divider(height:1),
          FutureBuilder<Map<String,Object?>>(future:_expirySettingsFuture,builder:(context,snapshot){
            final values=snapshot.data??const <String,Object?>{'alert_days':30,'daily_notification':1};
            final days=_expiryAlertDays??(values['alert_days'] as num).toInt();
            final enabled=_dailyExpiryNotification??(values['daily_notification'] as num).toInt()==1;
            return SwitchListTile(secondary:const Icon(Icons.notifications_active_outlined),title:Text(_t('إشعار يومي بالصلاحية')),
              subtitle:Text(enabled?AppStrings.format('مفعّل - مدة التنبيه {n} يوم',{'n':days}):_t('متوقف')),value:enabled,
              onChanged:snapshot.connectionState==ConnectionState.waiting?null:(v) async{
                await AppDatabase.instance.saveExpirySettings(alertDays:days,dailyNotification:v);if(!mounted)return;
                setState((){_dailyExpiryNotification=v;_expirySettingsFuture=AppDatabase.instance.getExpirySettings();});
                await ExpiryNotificationService.refreshSchedule();
              });
          }),
        ])),
        _section('الحماية'),
        Card(child:Column(children:[
          ListTile(leading:const Icon(Icons.lock_outline),title:Text(_t('تعيين أو تغيير رمز PIN')),
            subtitle:Text(_t('قفل التطبيق عند فتحه من جديد')),onTap:_setPin),
          const Divider(height:1),
          ListTile(leading:const Icon(Icons.lock_open),title:Text(_t('إلغاء رمز PIN')),onTap:_removePin),
        ])),
      ])));
}

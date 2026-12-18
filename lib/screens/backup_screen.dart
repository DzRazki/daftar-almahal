// ignore_for_file: deprecated_member_use, curly_braces_in_flow_control_structures, use_build_context_synchronously
import 'dart:convert';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../db/app_database.dart';
import '../security/pin_confirm.dart';
import '../services/app_locale.dart';
import '../services/app_strings.dart';
import '../services/cloud_backup_service.dart';
import 'account_screen.dart';

String _t(String s) => AppStrings.current(s);

class BackupScreen extends StatefulWidget {
  const BackupScreen({super.key});
  @override
  State<BackupScreen> createState() => _BackupScreenState();
}
class _BackupScreenState extends State<BackupScreen> {
  static const _green = Color(0xFF176B57);
  bool _busy = false;
  late Future<Map<String,Object?>> _local;
  late Future<Map<String,Object?>> _cloud;
  @override
  void initState() { super.initState(); _refresh(); }
  void _refresh() {
    _local = AppDatabase.instance.getAutomaticBackupInfo();
    _cloud = CloudBackupService.instance.getLastUploadInfo();
  }
  void _refreshState() { if (mounted) setState(_refresh); }
  void _snack(String s) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s))); }
  Future<File> _temp(String name, List<int> bytes) async {
    final d = await getTemporaryDirectory(); return File('${d.path}/$name').writeAsBytes(bytes, flush: true);
  }
  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return; setState(() => _busy = true);
    try { await action(); } catch(e) { _snack(AppStrings.format('تعذرت العملية: {e}', {'e': e})); }
    finally { if (mounted) setState(() => _busy = false); }
  }
  Future<void> _shareAuto() => _run(() async {
    if (!await confirmPinForDataProtection(context)) return;
    final f = await AppDatabase.instance.createAutomaticBackupShareCopy();
    await Share.shareXFiles([XFile(f.path)], text: _t('النسخة الاحتياطية التلقائية من متجري'));
  });
  Future<void> _manual() => _run(() async {
    if (!await confirmPinForDataProtection(context)) return;
    final data = await AppDatabase.instance.exportData();
    final bytes = utf8.encode(const JsonEncoder.withIndent('  ').convert(data));
    final f = await _temp('daftar-almahal-backup.json', bytes);
    await Share.shareXFiles([XFile(f.path)], text: _t('نسخة احتياطية من دفتر المحل'));
  });
  Future<void> _upload() => _run(() async {
    final ok = await CloudBackupService.instance.uploadLatestAutomaticBackup();
    if (!ok) throw StateError(_t('سجّل الدخول إلى حساب متجري أولاً وتأكد من وجود النسخة التلقائية.'));
    _refreshState(); _snack(_t('تم رفع ملف النسخة التلقائية الوحيد والتحقق منه في السحابة.'));
  });
  Future<bool> _confirm(String title, String message) async => await showDialog<bool>(
    context: context, builder: (ctx) => AlertDialog(title: Text(_t(title)), content: Text(_t(message)),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(_t('إلغاء'))),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(_t('استرجاع'))),
      ])) == true;
  Future<void> _restoreFile() => _run(() async {
    final picked = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ['json'], withData: true);
    if (picked == null || picked.files.single.bytes == null) return;
    if (!await _confirm('استرجاع النسخة الاحتياطية؟','سيتم استبدال بيانات التطبيق الحالية بالبيانات الموجودة في الملف. يُنصح بإنشاء نسخة احتياطية أولاً.')) return;
    if (!await confirmPinForDataProtection(context)) return;
    await AppDatabase.instance.importData(utf8.decode(picked.files.single.bytes!));
    _refreshState(); _snack(_t('تم استرجاع البيانات بنجاح'));
  });
  Future<void> _restoreCloud() => _run(() async {
    if (!await confirmPinForDataProtection(context)) return;
    if (!await _confirm('استرجاع النسخة السحابية؟','سيتم استبدال بيانات هذا الهاتف بمحتوى ملف النسخة التلقائية المحفوظ في حسابك. ستُنشأ نسخة أمان محلية قبل الاستبدال.')) return;
    final content = await CloudBackupService.instance.downloadLatestAutomaticBackup();
    await AppDatabase.instance.importData(content);
    _refreshState(); _snack(_t('تم تنزيل النسخة السحابية واسترجاع بيانات المتجر بنجاح.'));
  });
  String _size(Object? v) {
    final b=(v as num?)?.toInt() ?? 0;
    if (b<1024) return '$b ${_t('بايت')}';
    if (b<1048576) return '${(b/1024).toStringAsFixed(1)} ${_t('كيلوبايت')}';
    return '${(b/1048576).toStringAsFixed(2)} ${_t('ميغابايت')}';
  }
  String _date(DateTime d) => d.toLocal().toString().substring(0,16);
  Widget _section(String s) => Padding(padding: const EdgeInsets.only(top:18,bottom:8),
    child: Text(_t(s),style: const TextStyle(fontWeight:FontWeight.bold,fontSize:17)));
  Widget _chevron(BuildContext c) => Icon(Directionality.of(c)==TextDirection.rtl?Icons.chevron_left:Icons.chevron_right);
  Widget _action(IconData icon,String title,String subtitle,VoidCallback tap,{Widget? trailing}) => ListTile(
    leading:Icon(icon),title:Text(_t(title)),subtitle:Text(_t(subtitle)),trailing:trailing,onTap:_busy?null:tap);
  Widget _localStatus() => FutureBuilder<Map<String,Object?>>(future:_local,builder:(c,s) {
    final i=s.data; final exists=i?['exists']==true;
    final dt=(i?['created_at'] as DateTime?) ?? (i?['modified'] as DateTime?);
    final sub=s.connectionState==ConnectionState.waiting?_t('جارٍ فحص النسخة...'):
      exists?'${_t('الحجم')}: ${_size(i?['size'])}\n${_t('آخر نسخة')}: ${dt==null?_t('غير معروف'):_date(dt)}\n${_t('المسار الداخلي')}: ${i?['path']}':_t('سيُنشئ التطبيق النسخة داخل مساحة بياناته بعد تهيئة قاعدة البيانات.');
    return ListTile(leading:Icon(exists?Icons.verified_user_outlined:Icons.warning_amber_outlined,color:exists?Colors.green:Colors.orange),
      title:Text(_t(exists?'النسخة التلقائية موجودة':'لم تُنشأ نسخة تلقائية بعد')),subtitle:Text(sub),isThreeLine:exists);
  });
  Widget _cloudStatus() => FutureBuilder<Map<String,Object?>>(future:_cloud,builder:(c,s) {
    final i=s.data ?? const <String,Object?>{};
    final dt=DateTime.tryParse((i['uploaded_at']??'').toString());
    return ListTile(leading:const Icon(Icons.cloud_done_outlined,color:_green),title:Text(_t('النسخة الاحتياطية السحابية')),
      subtitle:Text(dt==null?_t('لم يُسجّل رفع ناجح من هذا الهاتف بعد.'):'${_t('آخر رفع ناجح')}: ${_date(dt)}'));
  });
  
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<String>(valueListenable: AppLocale.language, builder: (context, language, _) => _buildLocalized(context));
Widget _buildLocalized(BuildContext context) => ValueListenableBuilder<String>(valueListenable:AppLocale.language,
    builder:(context,language,_)=>Scaffold(appBar:AppBar(title:Text(_t('النسخ الاحتياطي والحفظ'))),
      body:ListView(padding:const EdgeInsets.all(16),children:[
        if(_busy) const LinearProgressIndicator(),
        Card(child:Column(children:[_localStatus(),const Divider(height:1),_cloudStatus()])),
        _section('الحفظ والمشاركة'),
        Card(child:Column(children:[
          _action(Icons.save_alt,'حفظ / مشاركة النسخة التلقائية خارج التطبيق','انسخ النسخة إلى التنزيلات أو Google Drive عبر نافذة المشاركة، دون نقل أو حذف النسخة الأصلية.',_shareAuto),
          const Divider(height:1),
          _action(Icons.backup_outlined,'إنشاء نسخة احتياطية يدوية','تصدير نسخة JSON مستقلة يمكنك حفظها في مكان تختاره',_manual),
        ])),
        _section('السحابة'),
        Card(child:Column(children:[
          _action(Icons.cloud_sync_outlined,'الحساب والمزامنة السحابية','إنشاء حساب أو تسجيل الدخول لاستعادة بيانات المتجر لاحقاً',() async {
            await Navigator.push(context,MaterialPageRoute(builder:(_)=>AccountScreen())); _refreshState();
          },trailing:_chevron(context)),
          const Divider(height:1),
          _action(Icons.cloud_upload_outlined,'رفع النسخة التلقائية الآن','يرفع ملف JSON التلقائي نفسه ويستبدل النسخة السابقة بعد نجاح الرفع والتحقق.',_upload),
        ])),
        _section('الاسترجاع'),
        Card(child:Column(children:[
          _action(Icons.restore,'استرجاع نسخة احتياطية','استيراد ملف JSON محفوظ سابقاً',_restoreFile),
          const Divider(height:1),
          _action(Icons.cloud_download_outlined,'استرجاع النسخة من السحابة','يتطلب تأكيد PIN والموافقة قبل استبدال بيانات الهاتف.',_restoreCloud),
        ])),
        const SizedBox(height:18),
        Text(_t('ملاحظة: احتفظ بنسخة احتياطية في مكان آمن. استرجاعها يستبدل البيانات الحالية.'),style:const TextStyle(color:Colors.black54,fontSize:12)),
      ])));
}

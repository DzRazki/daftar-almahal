// ignore_for_file: deprecated_member_use, curly_braces_in_flow_control_structures, use_build_context_synchronously
import 'dart:convert';
import 'dart:io';
import 'package:excel/excel.dart';
import '../security/pin_security.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../db/app_database.dart';
import '../services/cloud_backup_service.dart';
import '../services/app_locale.dart';
import '../services/expiry_notification_service.dart';
import '../models/customer.dart';
import '../services/app_strings.dart';
import 'reports_screen.dart';
import 'store_information_screen.dart';
import 'account_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _busy = false;
  int? _expiryAlertDays;
  bool? _dailyExpiryNotification;
  late Future<Map<String, Object?>> _expirySettingsFuture;
  late Future<Map<String, Object?>> _automaticBackupInfoFuture;
  late Future<Map<String, Object?>> _cloudBackupInfoFuture;

  @override
  void initState() {
    super.initState();
    _expirySettingsFuture = AppDatabase.instance.getExpirySettings();
    _automaticBackupInfoFuture = AppDatabase.instance.getAutomaticBackupInfo();
    _cloudBackupInfoFuture = CloudBackupService.instance.getLastUploadInfo();
  }

  Future<File> _writeTemp(String name, List<int> bytes) async {
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/$name');
    return file.writeAsBytes(bytes, flush: true);
  }

  Future<void> _shareFile(File file, String text) async {
    await Share.shareXFiles([XFile(file.path)], text: text);
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تعذرت العملية: $e')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<bool> _confirmPinForDataProtection() async {
    final prefs = await SharedPreferences.getInstance();
    final stored = prefs.getString('app_pin_hash');
    if (stored == null || stored.isEmpty) return true;

    final now = DateTime.now().millisecondsSinceEpoch;
    final lockedUntil = prefs.getInt('pin_lock_until_ms') ?? 0;
    if (lockedUntil > now) {
      final seconds = ((lockedUntil - now) / 1000).ceil();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('محاولات كثيرة. أعد المحاولة بعد $seconds ثانية.')),
        );
      }
      return false;
    }

    final controller = TextEditingController();
    final entered = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('تأكيد رمز PIN'),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: TextInputType.number,
          maxLength: 6,
          obscureText: true,
          decoration: const InputDecoration(
            labelText: 'أدخل رمز PIN للمتابعة',
            border: OutlineInputBorder(),
          ),
          onSubmitted: (value) => Navigator.pop(ctx, value.trim()),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(AppStrings.current('إلغاء'))),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: Text(AppStrings.current('تأكيد')),
          ),
        ],
      ),
    );
    controller.dispose();
    if (entered == null) return false;

    if (PinSecurity.verify(entered, stored)) {
      if (PinSecurity.needsUpgrade(stored)) {
        await prefs.setString('app_pin_hash', PinSecurity.createHash(entered));
      }
      await prefs.remove('pin_failed_attempts');
      await prefs.remove('pin_lock_until_ms');
      return true;
    }

    final attempts = (prefs.getInt('pin_failed_attempts') ?? 0) + 1;
    await prefs.setInt('pin_failed_attempts', attempts);
    var lockDuration = 0;
    if (attempts >= 12) {
      lockDuration = 15 * 60;
    } else if (attempts >= 10) {
      lockDuration = 5 * 60;
    } else if (attempts >= 7) {
      lockDuration = 60;
    } else if (attempts >= 5) {
      lockDuration = 30;
    }
    if (lockDuration > 0) {
      await prefs.setInt('pin_lock_until_ms', now + lockDuration * 1000);
    }
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(lockDuration > 0
              ? 'رمز PIN غير صحيح. أوقفنا المحاولات لمدة $lockDuration ثانية.'
              : 'رمز PIN غير صحيح.'),
        ),
      );
    }
    return false;
  }

  Future<void> _shareAutomaticBackup() => _run(() async {
    if (!await _confirmPinForDataProtection()) return;
    final file = await AppDatabase.instance.createAutomaticBackupShareCopy();
    await _shareFile(file, 'النسخة الاحتياطية التلقائية من متجري');
  });

  Future<void> _uploadAutomaticBackupToCloud() => _run(() async {
    final uploaded = await CloudBackupService.instance.uploadLatestAutomaticBackup();
    if (!uploaded) {
      throw StateError('سجّل الدخول إلى حساب متجري أولاً وتأكد من وجود النسخة التلقائية.');
    }
    if (!mounted) return;
    setState(() => _cloudBackupInfoFuture = CloudBackupService.instance.getLastUploadInfo());
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('تم رفع ملف النسخة التلقائية الوحيد والتحقق منه في السحابة.')),
    );
  });

  Future<void> _restoreCloudAutomaticBackup() => _run(() async {
    if (!await _confirmPinForDataProtection()) return;
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('استرجاع النسخة السحابية؟'),
        content: const Text('سيتم استبدال بيانات هذا الهاتف بمحتوى ملف النسخة التلقائية المحفوظ في حسابك. ستُنشأ نسخة أمان محلية قبل الاستبدال.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(AppStrings.current('إلغاء'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('استرجاع')),
        ],
      ),
    );
    if (yes != true) return;
    final content = await CloudBackupService.instance.downloadLatestAutomaticBackup();
    await AppDatabase.instance.importData(content);
    if (!mounted) return;
    setState(() {
      _automaticBackupInfoFuture = AppDatabase.instance.getAutomaticBackupInfo();
      _cloudBackupInfoFuture = CloudBackupService.instance.getLastUploadInfo();
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('تم تنزيل النسخة السحابية واسترجاع بيانات المتجر بنجاح.')),
    );
  });

  String _formatBackupSize(Object? value) {
    final bytes = (value as num?)?.toInt() ?? 0;
    if (bytes < 1024) return '$bytes بايت';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} كيلوبايت';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} ميغابايت';
  }

  Future<void> _backup() => _run(() async {
    if (!await _confirmPinForDataProtection()) return;
    final data = await AppDatabase.instance.exportData();
    final bytes = utf8.encode(const JsonEncoder.withIndent('  ').convert(data));
    final file = await _writeTemp('daftar-almahal-backup.json', bytes);
    await _shareFile(file, 'نسخة احتياطية من دفتر المحل');
  });

  Future<void> _restore() => _run(() async {
    final picked = await FilePicker.platform.pickFiles(
      type: FileType.custom, allowedExtensions: ['json'], withData: true);
    if (picked == null || picked.files.single.bytes == null) return;
    final yes = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('استرجاع النسخة الاحتياطية؟'),
      content: const Text('سيتم استبدال بيانات التطبيق الحالية بالبيانات الموجودة في الملف. يُنصح بإنشاء نسخة احتياطية أولاً.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(AppStrings.current('إلغاء'))),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('استرجاع')),
      ],
    ));
    if (yes != true) return;
    if (!await _confirmPinForDataProtection()) return;
    await AppDatabase.instance.importData(utf8.decode(picked.files.single.bytes!));
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('تم استرجاع البيانات بنجاح')));
  });

  Future<void> _exportExcel() => _run(() async {
    final customers = await AppDatabase.instance.getCustomers();
    final excel = Excel.createExcel();
    final sheet = excel['حسابات الزبائن'];
    sheet.appendRow([
      TextCellValue('الزبون'), TextCellValue('الهاتف'),
      TextCellValue('الرصيد (دج)'),
    ]);
    for (final Customer c in customers) {
      sheet.appendRow([
        TextCellValue(c.name), TextCellValue(c.phone),
        DoubleCellValue(c.balance),
      ]);
    }
    final bytes = excel.encode();
    if (bytes == null) throw Exception('تعذر إنشاء ملف Excel');
    final file = await _writeTemp('daftar-almahal-customers.xlsx', bytes);
    await _shareFile(file, 'تقرير حسابات الزبائن - دفتر المحل');
  });

  Future<void> _setExpiryAlertDays() async {
    final current = await AppDatabase.instance.getExpirySettings();
    if (!mounted) return;
    final controller = TextEditingController(text: current['alert_days'].toString());
    final value = await showDialog<int>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('تنبيه صلاحية المنتجات'),
      content: TextField(
        controller: controller,
        keyboardType: TextInputType.number,
        decoration: const InputDecoration(
          labelText: 'عدد الأيام قبل انتهاء الصلاحية',
          helperText: 'مثال: 30 يوماً للتنبيه قبل الانتهاء',
          border: OutlineInputBorder(),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: Text(AppStrings.current('إلغاء'))),
        FilledButton(
          onPressed: () {
            final days = int.tryParse(controller.text.trim());
            if (days == null || days < 0 || days > 3650) return;
            Navigator.pop(ctx, days);
          },
          child: Text(AppStrings.current('حفظ')),
        ),
      ],
    ));
    controller.dispose();
    if (value != null) {
      await AppDatabase.instance.saveExpirySettings(
        alertDays: value,
        dailyNotification: _dailyExpiryNotification ?? (current['daily_notification'] as num).toInt() == 1,
      );
      if (mounted) setState(() { _expiryAlertDays = value; _expirySettingsFuture = AppDatabase.instance.getExpirySettings(); });
      await ExpiryNotificationService.refreshSchedule();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تم ضبط تنبيه الصلاحية قبل $value يوم')),
      );
    }
  }

  Future<void> _setPin() async {
    final prefs = await SharedPreferences.getInstance();
    final existingPin = prefs.getString('app_pin_hash');
    if (existingPin != null && existingPin.isNotEmpty) {
      if (!await _confirmPinForDataProtection()) return;
    }
    final first = TextEditingController();
    final second = TextEditingController();
    final ok = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('تعيين رمز PIN'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: first, keyboardType: TextInputType.number, maxLength: 6,
          obscureText: true, decoration: const InputDecoration(labelText: 'رمز من 4 إلى 6 أرقام')),
        TextField(controller: second, keyboardType: TextInputType.number, maxLength: 6,
          obscureText: true, decoration: const InputDecoration(labelText: 'تأكيد الرمز')),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(AppStrings.current('إلغاء'))),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(AppStrings.current('حفظ'))),
      ],
    ));
    if (ok == true) {
      if (!RegExp(r'^\d{4,6}$').hasMatch(first.text) || first.text != second.text) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تأكد من إدخال 4 إلى 6 أرقام متطابقة')));
      } else {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('app_pin_hash', PinSecurity.createHash(first.text));
        await prefs.remove('pin_failed_attempts');
        await prefs.remove('pin_lock_until_ms');
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تم تعيين رمز PIN. سيُطلب عند فتح التطبيق مجدداً.')));
      }
    }
    first.dispose(); second.dispose();
  }

  Future<void> _removePin() async {
    final prefs = await SharedPreferences.getInstance();
    final stored = prefs.getString('app_pin_hash');
    if (stored == null || stored.isEmpty) return;
    if (!await _confirmPinForDataProtection()) return;
    await prefs.remove('app_pin_hash');
    await prefs.remove('pin_failed_attempts');
    await prefs.remove('pin_lock_until_ms');
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('تم إلغاء رمز PIN')));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('الإعدادات والنسخ الاحتياطي')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        if (_busy) const LinearProgressIndicator(),
        Card(
          child: ValueListenableBuilder<String>(
            valueListenable: AppLocale.language,
            builder: (context, language, _) => ListTile(
              leading: const Icon(Icons.language),
              title: Text(AppStrings.current('لغة التطبيق')),
              subtitle: Text(AppStrings.current('اختر العربية أو الفرنسية أو الإنجليزية، أو اتبع لغة الهاتف')),
              trailing: DropdownButton<String>(
                value: language,
                underline: const SizedBox.shrink(),
                items: const [
                  DropdownMenuItem(value: 'system', child: Text('لغة الهاتف')),
                  DropdownMenuItem(value: 'ar', child: Text('العربية')),
                  DropdownMenuItem(value: 'fr', child: Text('Français')),
                  DropdownMenuItem(value: 'en', child: Text('English')),
                ],
                onChanged: (value) {
                  if (value != null) AppLocale.setLanguage(value);
                },
              ),
            ),
          ),
        ),
        Card(child: ListTile(
          leading: const Icon(Icons.storefront_outlined),
          title: Text(AppStrings.current('معلومات المتجر')),
          subtitle: const Text('بيانات المتجر والشعار والختم والتوقيع للفواتير'),
          trailing: const Icon(Icons.chevron_left),
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const StoreInformationScreen())),
        )),
        Card(child: ListTile(
          leading: const Icon(Icons.cloud_sync_outlined),
          title: Text(AppStrings.current('الحساب والمزامنة السحابية')),
          subtitle: const Text('إنشاء حساب أو تسجيل الدخول لاستعادة بيانات المتجر لاحقاً'),
          trailing: const Icon(Icons.chevron_left),
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AccountScreen())),
        )),
        Card(
          child: Column(children: [
            FutureBuilder<Map<String, Object?>>(
              future: _cloudBackupInfoFuture,
              builder: (context, snapshot) {
                final info = snapshot.data ?? const <String, Object?>{};
                final uploadedAt = DateTime.tryParse((info['uploaded_at'] ?? '').toString());
                return ListTile(
                  leading: const Icon(Icons.cloud_done_outlined, color: Color(0xFF176B57)),
                  title: Text(AppStrings.current('النسخة الاحتياطية السحابية')),
                  subtitle: Text(uploadedAt == null
                      ? 'لم يُسجّل رفع ناجح من هذا الهاتف بعد.'
                      : 'آخر رفع ناجح: ${uploadedAt.toLocal().toString().substring(0, 16)}'),
                );
              },
            ),
            const Divider(height: 1),
            ListTile(
              leading: const Icon(Icons.cloud_upload_outlined),
              title: Text(AppStrings.current('رفع النسخة التلقائية الآن')),
              subtitle: const Text('يرفع ملف JSON التلقائي نفسه ويستبدل النسخة السابقة بعد نجاح الرفع والتحقق.'),
              onTap: _busy ? null : _uploadAutomaticBackupToCloud,
            ),
            const Divider(height: 1),
            ListTile(
              leading: const Icon(Icons.cloud_download_outlined),
              title: Text(AppStrings.current('استرجاع النسخة من السحابة')),
              subtitle: const Text('يتطلب تأكيد PIN والموافقة قبل استبدال بيانات الهاتف.'),
              onTap: _busy ? null : _restoreCloudAutomaticBackup,
            ),
          ]),
        ),
        const SizedBox(height: 18),
        const Text('النسخ الاحتياطي', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
        const SizedBox(height: 8),
        Card(child: Column(children: [
          FutureBuilder<Map<String, Object?>>(
            future: _automaticBackupInfoFuture,
            builder: (context, snapshot) {
              final info = snapshot.data;
              final exists = info?['exists'] == true;
              final created = info?['created_at'] as DateTime?;
              final modified = info?['modified'] as DateTime?;
              final date = created ?? modified;
              return ListTile(
                leading: Icon(exists ? Icons.verified_user_outlined : Icons.warning_amber_outlined,
                    color: exists ? Colors.green : Colors.orange),
                title: Text(exists ? 'النسخة التلقائية موجودة' : 'لم تُنشأ نسخة تلقائية بعد'),
                subtitle: Text(snapshot.connectionState == ConnectionState.waiting
                    ? 'جارٍ فحص النسخة...'
                    : exists
                        ? 'الحجم: ${_formatBackupSize(info?['size'])}\\nآخر نسخة: ${date == null ? 'غير معروف' : date.toLocal().toString().substring(0, 16)}\\nالمسار الداخلي: ${info?['path']}'
                        : 'سيُنشئ التطبيق النسخة داخل مساحة بياناته بعد تهيئة قاعدة البيانات.'),
                isThreeLine: true,
              );
            },
          ),
          const Divider(height: 1),
          ListTile(
            leading: const Icon(Icons.save_alt),
            title: const Text('حفظ / مشاركة النسخة التلقائية خارج التطبيق'),
            subtitle: const Text('انسخ النسخة إلى التنزيلات أو Google Drive عبر نافذة المشاركة، دون نقل أو حذف النسخة الأصلية.'),
            onTap: _busy ? null : _shareAutomaticBackup,
          ),
          const Divider(height: 1),
          ListTile(leading: const Icon(Icons.backup_outlined), title: const Text('إنشاء نسخة احتياطية يدوية'),
            subtitle: const Text('تصدير نسخة JSON مستقلة يمكنك حفظها في مكان تختاره'),
            onTap: _busy ? null : _backup),
          const Divider(height: 1),
          ListTile(leading: const Icon(Icons.restore), title: const Text('استرجاع نسخة احتياطية'),
            subtitle: const Text('استيراد ملف JSON محفوظ سابقاً'),
            onTap: _busy ? null : _restore),
        ])),
        const SizedBox(height: 22),
        const Text('التقارير', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
        const SizedBox(height: 8),
        Card(child: ListTile(leading: const Icon(Icons.table_view_outlined),
          title: const Text('تصدير حسابات الزبائن إلى Excel'),
          subtitle: const Text('إنشاء ملف XLSX قابل للفتح والتعديل'),
          onTap: _busy ? null : _exportExcel)),
        Card(child: ListTile(
          leading: const Icon(Icons.analytics_outlined),
          title: Text(AppStrings.current('التقارير الشهرية وكشف PDF')),
          subtitle: const Text('عرض حركة الديون والدفعات وتصدير تقرير شهري'),
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ReportsScreen())),
        )),
        const SizedBox(height: 22),
        const Text('إدارة الصلاحية', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
        const SizedBox(height: 8),
        Card(child: Column(children: [
          ListTile(
            leading: const Icon(Icons.event_available_outlined),
            title: const Text('مدة التنبيه قبل انتهاء الصلاحية'),
            subtitle: const Text('تحديد عدد الأيام لعرض المنتجات القريبة من الانتهاء في الرئيسية والمخزون'),
            onTap: _setExpiryAlertDays,
          ),
          const Divider(height: 1),
          FutureBuilder<Map<String, Object?>>(
            future: _expirySettingsFuture,
            builder: (context, snapshot) {
              final values = snapshot.data ?? const <String, Object?>{'alert_days': 30, 'daily_notification': 1};
              final days = _expiryAlertDays ?? (values['alert_days'] as num).toInt();
              final enabled = _dailyExpiryNotification ?? (values['daily_notification'] as num).toInt() == 1;
              return SwitchListTile(
                secondary: const Icon(Icons.notifications_active_outlined),
                title: const Text('إشعار يومي بالصلاحية'),
                subtitle: Text(enabled ? 'مفعّل - مدة التنبيه $days يوم' : 'متوقف'),
                value: enabled,
                onChanged: snapshot.connectionState == ConnectionState.waiting ? null : (value) async {
                  await AppDatabase.instance.saveExpirySettings(alertDays: days, dailyNotification: value);
                  if (!mounted) return;
                  setState(() {
                    _dailyExpiryNotification = value;
                    _expirySettingsFuture = AppDatabase.instance.getExpirySettings();
                  });
                  await ExpiryNotificationService.refreshSchedule();
                },
              );
            },
          ),
        ])),
        const SizedBox(height: 22),
        const Text('الحماية', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
        const SizedBox(height: 8),
        Card(child: Column(children: [
          ListTile(leading: const Icon(Icons.lock_outline), title: const Text('تعيين أو تغيير رمز PIN'),
            subtitle: const Text('قفل التطبيق عند فتحه من جديد'), onTap: _setPin),
          const Divider(height: 1),
          ListTile(leading: const Icon(Icons.lock_open), title: const Text('إلغاء رمز PIN'),
            onTap: _removePin),
        ])),
        const SizedBox(height: 18),
        const Text('ملاحظة: احتفظ بنسخة احتياطية في مكان آمن. استرجاعها يستبدل البيانات الحالية.',
          style: TextStyle(color: Colors.black54, fontSize: 12)),
      ]),
    );
  }
}

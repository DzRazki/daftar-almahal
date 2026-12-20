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

String _t(String arabic) => AppStrings.current(arabic);

/// One place for everything related to backups: status, saving/sharing,
/// cloud upload and restore.
class BackupScreen extends StatefulWidget {
  const BackupScreen({super.key});
  @override
  State<BackupScreen> createState() => _BackupScreenState();
}

class _BackupScreenState extends State<BackupScreen> {
  static const _green = Color(0xFF176B57);

  bool _busy = false;
  late Future<Map<String, Object?>> _automaticBackupInfoFuture;
  late Future<Map<String, Object?>> _cloudBackupInfoFuture;

  @override
  void initState() {
    super.initState();
    _automaticBackupInfoFuture = AppDatabase.instance.getAutomaticBackupInfo();
    _cloudBackupInfoFuture = CloudBackupService.instance.getLastUploadInfo();
  }

  void _refreshInfo() {
    if (!mounted) return;
    setState(() {
      _automaticBackupInfoFuture = AppDatabase.instance.getAutomaticBackupInfo();
      _cloudBackupInfoFuture = CloudBackupService.instance.getLastUploadInfo();
    });
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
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
      _snack(AppStrings.format('تعذرت العملية: {e}', {'e': e}));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // ---- Save / share ------------------------------------------------------

  Future<void> _shareAutomaticBackup() => _run(() async {
        if (!await confirmPinForDataProtection(context)) return;
        final file = await AppDatabase.instance.createAutomaticBackupShareCopy();
        await _shareFile(file, _t('النسخة الاحتياطية التلقائية من متجري'));
      });

  Future<void> _manualBackup() => _run(() async {
        if (!await confirmPinForDataProtection(context)) return;
        final data = await AppDatabase.instance.exportData();
        final bytes = utf8.encode(const JsonEncoder.withIndent('  ').convert(data));
        final file = await _writeTemp('daftar-almahal-backup.json', bytes);
        await _shareFile(file, _t('نسخة احتياطية من دفتر المحل'));
      });

  // ---- Cloud -------------------------------------------------------------

  Future<void> _uploadToCloud() => _run(() async {
        final uploaded = await CloudBackupService.instance.uploadLatestAutomaticBackup();
        if (!uploaded) {
          throw StateError(_t('سجّل الدخول إلى حساب متجري أولاً وتأكد من وجود النسخة التلقائية.'));
        }
        if (!mounted) return;
        setState(() => _cloudBackupInfoFuture = CloudBackupService.instance.getLastUploadInfo());
        _snack(_t('تم رفع ملف النسخة التلقائية الوحيد والتحقق منه في السحابة.'));
      });

  // ---- Restore -----------------------------------------------------------

  Future<bool> _confirmRestore(String titleKey, String messageKey) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(_t(titleKey)),
        content: Text(_t(messageKey)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(_t('إلغاء'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(_t('استرجاع'))),
        ],
      ),
    );
    return yes == true;
  }

  Future<void> _restoreFromFile() => _run(() async {
        final picked = await FilePicker.platform
            .pickFiles(type: FileType.custom, allowedExtensions: ['json'], withData: true);
        if (picked == null || picked.files.single.bytes == null) return;
        if (!await _confirmRestore('استرجاع النسخة الاحتياطية؟',
            'سيتم استبدال بيانات التطبيق الحالية بالبيانات الموجودة في الملف. يُنصح بإنشاء نسخة احتياطية أولاً.')) {
          return;
        }
        if (!await confirmPinForDataProtection(context)) return;
        await AppDatabase.instance.importData(utf8.decode(picked.files.single.bytes!));
        _refreshInfo();
        _snack(_t('تم استرجاع البيانات بنجاح'));
      });

  Future<void> _restoreFromCloud() => _run(() async {
        if (!await confirmPinForDataProtection(context)) return;
        if (!await _confirmRestore('استرجاع النسخة السحابية؟',
            'سيتم استبدال بيانات هذا الهاتف بمحتوى ملف النسخة التلقائية المحفوظ في حسابك. ستُنشأ نسخة أمان محلية قبل الاستبدال.')) {
          return;
        }
        final content = await CloudBackupService.instance.downloadLatestAutomaticBackup();
        await AppDatabase.instance.importData(content);
        _refreshInfo();
        _snack(_t('تم تنزيل النسخة السحابية واسترجاع بيانات المتجر بنجاح.'));
      });

  // ---- Formatting --------------------------------------------------------

  String _formatSize(Object? value) {
    final bytes = (value as num?)?.toInt() ?? 0;
    if (bytes < 1024) return '$bytes ${_t('بايت')}';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} ${_t('كيلوبايت')}';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} ${_t('ميغابايت')}';
  }

  String _formatDate(DateTime date) => date.toLocal().toString().substring(0, 16);

  // ---- UI ----------------------------------------------------------------

  Widget _sectionTitle(String key) => Padding(
        padding: const EdgeInsets.only(top: 18, bottom: 8),
        child: Text(_t(key), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
      );

  Widget _chevron(BuildContext context) => Icon(
      Directionality.of(context) == TextDirection.rtl ? Icons.chevron_left : Icons.chevron_right);

  Widget _action({
    required IconData icon,
    required String title,
    String? subtitle,
    required VoidCallback? onTap,
    Widget? trailing,
  }) =>
      ListTile(
        leading: Icon(icon),
        title: Text(_t(title)),
        subtitle: subtitle == null ? null : Text(_t(subtitle)),
        trailing: trailing,
        onTap: _busy ? null : onTap,
      );

  Widget _localStatus() => FutureBuilder<Map<String, Object?>>(
        future: _automaticBackupInfoFuture,
        builder: (context, snapshot) {
          final info = snapshot.data;
          final loading = snapshot.connectionState == ConnectionState.waiting;
          final exists = info?['exists'] == true;
          final created = info?['created_at'] as DateTime?;
          final modified = info?['modified'] as DateTime?;
          final date = created ?? modified;
          final String subtitle;
          if (loading) {
            subtitle = _t('جارٍ فحص النسخة...');
          } else if (exists) {
            subtitle = '${_t('الحجم')}: ${_formatSize(info?['size'])}\n'
                '${_t('آخر نسخة')}: ${date == null ? _t('غير معروف') : _formatDate(date)}\n'
                '${_t('المسار الداخلي')}: ${info?['path']}';
          } else {
            subtitle = _t('سيُنشئ التطبيق النسخة داخل مساحة بياناته بعد تهيئة قاعدة البيانات.');
          }
          return ListTile(
            leading: Icon(exists ? Icons.verified_user_outlined : Icons.warning_amber_outlined,
                color: exists ? Colors.green : Colors.orange),
            title: Text(exists ? _t('النسخة التلقائية موجودة') : _t('لم تُنشأ نسخة تلقائية بعد')),
            subtitle: Text(subtitle),
            isThreeLine: exists,
          );
        },
      );

  Widget _cloudStatus() => FutureBuilder<Map<String, Object?>>(
        future: _cloudBackupInfoFuture,
        builder: (context, snapshot) {
          final info = snapshot.data ?? const <String, Object?>{};
          final uploadedAt = DateTime.tryParse((info['uploaded_at'] ?? '').toString());
          return ListTile(
            leading: const Icon(Icons.cloud_done_outlined, color: _green),
            title: Text(_t('النسخة الاحتياطية السحابية')),
            subtitle: Text(uploadedAt == null
                ? _t('لم يُسجّل رفع ناجح من هذا الهاتف بعد.')
                : '${_t('آخر رفع ناجح')}: ${_formatDate(uploadedAt)}'),
          );
        },
      );

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String>(
      valueListenable: AppLocale.language,
      builder: (context, _, __) => Scaffold(
        appBar: AppBar(title: Text(_t('النسخ الاحتياطي والحفظ'))),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          if (_busy) const LinearProgressIndicator(),
          // Status of both copies at a glance.
          Card(
            child: Column(children: [
              _localStatus(),
              const Divider(height: 1),
              _cloudStatus(),
            ]),
          ),
          _sectionTitle('الحفظ والمشاركة'),
          Card(
            child: Column(children: [
              _action(
                icon: Icons.save_alt,
                title: 'حفظ / مشاركة النسخة التلقائية خارج التطبيق',
                subtitle:
                    'انسخ النسخة إلى التنزيلات أو Google Drive عبر نافذة المشاركة، دون نقل أو حذف النسخة الأصلية.',
                onTap: _shareAutomaticBackup,
              ),
              const Divider(height: 1),
              _action(
                icon: Icons.backup_outlined,
                title: 'إنشاء نسخة احتياطية يدوية',
                subtitle: 'تصدير نسخة JSON مستقلة يمكنك حفظها في مكان تختاره',
                onTap: _manualBackup,
              ),
            ]),
          ),
          _sectionTitle('السحابة'),
          Card(
            child: Column(children: [
              _action(
                icon: Icons.cloud_sync_outlined,
                title: 'الحساب والمزامنة السحابية',
                subtitle: 'إنشاء حساب أو تسجيل الدخول لاستعادة بيانات المتجر لاحقاً',
                trailing: _chevron(context),
                onTap: () async {
                  await Navigator.push(
                      context, MaterialPageRoute(builder: (_) => AccountScreen()));
                  _refreshInfo();
                },
              ),
              const Divider(height: 1),
              _action(
                icon: Icons.cloud_upload_outlined,
                title: 'رفع النسخة التلقائية الآن',
                subtitle: 'يرفع ملف JSON التلقائي نفسه ويستبدل النسخة السابقة بعد نجاح الرفع والتحقق.',
                onTap: _uploadToCloud,
              ),
            ]),
          ),
          _sectionTitle('الاسترجاع'),
          Card(
            child: Column(children: [
              _action(
                icon: Icons.restore,
                title: 'استرجاع نسخة احتياطية',
                subtitle: 'استيراد ملف JSON محفوظ سابقاً',
                onTap: _restoreFromFile,
              ),
              const Divider(height: 1),
              _action(
                icon: Icons.cloud_download_outlined,
                title: 'استرجاع النسخة من السحابة',
                subtitle: 'يتطلب تأكيد PIN والموافقة قبل استبدال بيانات الهاتف.',
                onTap: _restoreFromCloud,
              ),
            ]),
          ),
          const SizedBox(height: 18),
          Text(
            _t('ملاحظة: احتفظ بنسخة احتياطية في مكان آمن. استرجاعها يستبدل البيانات الحالية.'),
            style: const TextStyle(color: Colors.black54, fontSize: 12),
          ),
        ]),
      ),
    );
  }
}

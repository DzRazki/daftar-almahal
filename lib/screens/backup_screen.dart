// ignore_for_file: deprecated_member_use, curly_braces_in_flow_control_structures, use_build_context_synchronously
import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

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


  String _formatDate(DateTime date) => date.toLocal().toString().substring(0, 16);

  // ---- UI ----------------------------------------------------------------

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

  /// حالة النسخة المحلية والسحابية في بطاقة واحدة.
  Widget _statusCard() => FutureBuilder<Map<String, Object?>>(
        future: _automaticBackupInfoFuture,
        builder: (context, localSnap) => FutureBuilder<Map<String, Object?>>(
          future: _cloudBackupInfoFuture,
          builder: (context, cloudSnap) {
            final local = localSnap.data;
            final loading = localSnap.connectionState == ConnectionState.waiting;
            final exists = local?['exists'] == true;
            final date = (local?['created_at'] as DateTime?) ?? (local?['modified'] as DateTime?);
            final uploadedAt = DateTime.tryParse(
                ((cloudSnap.data ?? const <String, Object?>{})['uploaded_at'] ?? '').toString());
            final String subtitle;
            if (loading) {
              subtitle = _t('جارٍ فحص النسخة...');
            } else if (exists) {
              subtitle = '${_t('آخر نسخة على الجهاز')}: ${date == null ? _t('غير معروف') : _formatDate(date)}\n'
                  '${_t('آخر رفع إلى السحابة')}: ${uploadedAt == null ? _t('لم يتم بعد') : _formatDate(uploadedAt)}';
            } else {
              subtitle = _t('سيُنشئ التطبيق النسخة داخل مساحة بياناته بعد تهيئة قاعدة البيانات.');
            }
            return ListTile(
              leading: Icon(exists ? Icons.verified_user_outlined : Icons.warning_amber_outlined,
                  color: exists ? Colors.green : Colors.orange),
              title: Text(exists ? _t('بياناتك محفوظة') : _t('لم تُنشأ نسخة تلقائية بعد')),
              subtitle: Text(subtitle),
              isThreeLine: exists,
            );
          },
        ),
      );

  String? get _accountEmail {
    try {
      return Supabase.instance.client.auth.currentUser?.email;
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String>(
      valueListenable: AppLocale.language,
      builder: (context, _, __) => Scaffold(
        appBar: AppBar(title: Text(_t('النسخ الاحتياطي'))),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          if (_busy) const LinearProgressIndicator(),
          Card(child: _statusCard()),
          const SizedBox(height: 4),
          FilledButton.icon(
            onPressed: _busy ? null : _uploadToCloud,
            icon: const Icon(Icons.cloud_sync_outlined),
            label: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Text(_t('مزامنة الآن')),
            ),
          ),
          const SizedBox(height: 8),
          Card(
            child: Column(children: [
              _action(
                icon: Icons.cloud_download_outlined,
                title: 'استرجاع من السحابة',
                subtitle: 'يتطلب تأكيد PIN والموافقة قبل استبدال بيانات الهاتف.',
                onTap: _restoreFromCloud,
              ),
              const Divider(height: 1),
              _action(
                icon: Icons.person_outline,
                title: 'الحساب',
                subtitle: _accountEmail ?? 'إنشاء حساب أو تسجيل الدخول لاستعادة بيانات المتجر لاحقاً',
                trailing: _chevron(context),
                onTap: () async {
                  await Navigator.push(
                      context, MaterialPageRoute(builder: (_) => AccountScreen()));
                  if (mounted) setState(() {});
                  _refreshInfo();
                },
              ),
            ]),
          ),
          Card(
            child: ExpansionTile(
              title: Text(_t('خيارات متقدمة')),
              children: [
                _action(
                  icon: Icons.save_alt,
                  title: 'تصدير نسخة JSON (حفظ أو مشاركة)',
                  subtitle: 'ملف مستقل تحفظه في مكان تختاره، مثل التنزيلات أو Google Drive.',
                  onTap: _manualBackup,
                ),
                const Divider(height: 1),
                _action(
                  icon: Icons.restore,
                  title: 'استرجاع من ملف JSON',
                  subtitle: 'استيراد ملف نسخة محفوظ سابقاً.',
                  onTap: _restoreFromFile,
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Text(
            _t('ملاحظة: احتفظ بنسخة احتياطية في مكان آمن. استرجاعها يستبدل البيانات الحالية.'),
            style: const TextStyle(color: Colors.black54, fontSize: 12),
          ),
        ]),
      ),
    );
  }
}

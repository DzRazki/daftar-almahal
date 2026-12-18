import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/widgets.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Keeps exactly one private cloud object per account: the local automatic
/// backup JSON. It never uploads individual SQLite rows or outbox events.
class CloudBackupService with WidgetsBindingObserver {
  CloudBackupService._();
  static final CloudBackupService instance = CloudBackupService._();

  static const bucket = 'metjari-automatic-backups';
  static const objectName = 'automatic-backup.json';
  static const _lastSuccessKey = 'metjari_cloud_backup_last_success';
  static const _lastSizeKey = 'metjari_cloud_backup_last_size';

  bool _uploading = false;
  bool _uploadPending = false;
  bool _initialized = false;

  /// Retries the latest local snapshot after login and whenever the app resumes.
  void initialize() {
    if (_initialized) return;
    _initialized = true;
    WidgetsBinding.instance.addObserver(this);
    try {
      _client?.auth.onAuthStateChange.listen((_) {
        unawaited(uploadLatestAutomaticBackup().catchError((_) => false));
      });
    } catch (_) {
      // Offline startup remains fully local.
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(uploadLatestAutomaticBackup().catchError((_) => false));
    }
  }

  SupabaseClient? get _client {
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  String? get _objectPath {
    final user = _client?.auth.currentUser;
    if (user == null) return null;
    return '${user.id}/$objectName';
  }

  /// Uploads the latest validated local automatic backup to one stable path.
  /// Repeated writes are coalesced; the same cloud object is overwritten.
  Future<bool> uploadLatestAutomaticBackup() async {
    if (_uploading) {
      _uploadPending = true;
      return false;
    }
    _uploading = true;
    var uploaded = false;
    try {
      do {
        _uploadPending = false;
        final client = _client;
        final path = _objectPath;
        if (client == null || path == null) return uploaded;
        final directory = await getDatabasesPath();
        final file = File(p.join(directory, 'daftar-almahal-auto-backup.json'));
        if (!await file.exists()) return uploaded;

        final bytes = await file.readAsBytes();
        final decoded = jsonDecode(utf8.decode(bytes));
        if (decoded is! Map ||
            decoded['format'] != 'daftar-almahal-backup' ||
            decoded['version'] != 13) {
          throw const FormatException('النسخة التلقائية المحلية غير صالحة للرفع.');
        }

        await client.storage.from(bucket).uploadBinary(
          path,
          bytes,
          fileOptions: const FileOptions(
            cacheControl: '0',
            upsert: true,
            contentType: 'application/json',
          ),
        );

        // Verify the bytes stored at the one canonical path before reporting success.
        final remoteBytes = await client.storage.from(bucket).download(path);
        if (sha256.convert(remoteBytes).toString() != sha256.convert(bytes).toString()) {
          throw const FormatException('تعذر التحقق من النسخة الاحتياطية بعد رفعها.');
        }
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_lastSuccessKey, DateTime.now().toUtc().toIso8601String());
        await prefs.setInt(_lastSizeKey, bytes.length);
        uploaded = true;
      } while (_uploadPending);
      return uploaded;
    } finally {
      _uploading = false;
    }
  }

  /// Downloads the single automatic backup for the currently signed-in account.
  /// The caller must confirm and pass the content to AppDatabase.importData.
  Future<String> downloadLatestAutomaticBackup() async {
    final client = _client;
    final path = _objectPath;
    if (client == null || path == null) {
      throw StateError('سجّل الدخول إلى حساب متجري أولاً.');
    }
    final bytes = await client.storage.from(bucket).download(path);
    final content = utf8.decode(bytes);
    final decoded = jsonDecode(content);
    if (decoded is! Map ||
        decoded['format'] != 'daftar-almahal-backup' ||
        decoded['version'] != 13) {
      throw const FormatException('النسخة السحابية غير صالحة أو إصدارها غير مدعوم.');
    }
    return content;
  }

  Future<Map<String, Object?>> getLastUploadInfo() async {
    final prefs = await SharedPreferences.getInstance();
    return <String, Object?>{
      'uploaded_at': prefs.getString(_lastSuccessKey),
      'size': prefs.getInt(_lastSizeKey),
    };
  }
}

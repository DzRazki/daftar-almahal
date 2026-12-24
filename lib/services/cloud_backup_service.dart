import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/widgets.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart' show getDatabasesPath;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../db/app_database.dart';

enum BackupSyncAction { upload, restore }

/// Pure decision rule for the single sync manager (unit-tested).
/// - no cloud copy                         -> upload
/// - this device has no store data          -> restore (never upload an empty DB)
/// - normal case (known stamp, cloud unchanged since our last sync) -> upload
/// - otherwise the cloud copy changed elsewhere or was never compared:
///   the newer snapshot wins; ties keep local. The replaced side is saved to a
///   recovery file first (see _upload / importData).
BackupSyncAction decideBackupSync({
  required bool remoteExists,
  required bool hasLocalData,
  required bool remoteChangedSinceLastSync,
  required DateTime? remoteCreatedAt,
  required DateTime? localCreatedAt,
}) {
  if (!remoteExists) return BackupSyncAction.upload;
  if (!hasLocalData) return BackupSyncAction.restore;
  if (!remoteChangedSinceLastSync) return BackupSyncAction.upload;
  if (remoteCreatedAt == null) return BackupSyncAction.upload;
  if (localCreatedAt == null || remoteCreatedAt.isAfter(localCreatedAt)) {
    return BackupSyncAction.restore;
  }
  return BackupSyncAction.upload;
}

/// Stores one private cloud object per account: the automatic backup JSON.
/// It does not upload individual SQLite rows or sync-outbox records.
class CloudBackupService with WidgetsBindingObserver {
  CloudBackupService._();
  static final CloudBackupService instance = CloudBackupService._();

  static const bucket = 'metjari-automatic-backups';
  static const objectName = 'automatic-backup.json';
  static const _lastSuccessKey = 'metjari_cloud_backup_last_success';
  static const _lastSizeKey = 'metjari_cloud_backup_last_size';
  static const _initializedKeyPrefix = 'metjari_cloud_backup_initialized_';
  static const _stampKeyPrefix = 'metjari_cloud_backup_remote_stamp_';

  bool _syncing = false;
  bool _syncPending = false;
  bool _initialized = false;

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

  String? get _accountInitializedKey {
    final user = _client?.auth.currentUser;
    if (user == null) return null;
    return '$_initializedKeyPrefix${user.id}';
  }

  /// On first login, restore a cloud backup when this device has no store data.
  /// On an established device, upload its newest local automatic backup.
  /// This prevents a fresh empty installation from overwriting cloud data.
  Future<bool> synchronizeAccountBackup() async {
    if (_syncing) {
      _syncPending = true;
      return false;
    }
    _syncing = true;
    var completed = false;
    try {
      do {
        _syncPending = false;
        final client = _client;
        final path = _objectPath;
        final initializedKey = _accountInitializedKey;
        if (client == null || path == null || initializedKey == null) return completed;

        final prefs = await SharedPreferences.getInstance();
        final stampKey = '$_stampKeyPrefix${client.auth.currentUser!.id}';
        final remoteStamp = await _remoteStamp(client, path);
        final remoteChanged = remoteStamp != null && remoteStamp != prefs.getString(stampKey);
        final hasLocalData = await AppDatabase.instance.hasBusinessData();

        // The cloud copy is only downloaded when it may differ from what this
        // device last saw (first login, new phone, or another device uploaded).
        String? remoteContent;
        DateTime? remoteCreatedAt;
        if (remoteStamp != null && (!hasLocalData || remoteChanged)) {
          remoteContent = await _downloadIfPresent(client, path);
          remoteCreatedAt = _createdAt(remoteContent);
        }

        final action = decideBackupSync(
          remoteExists: remoteStamp != null,
          hasLocalData: hasLocalData,
          remoteChangedSinceLastSync: remoteChanged,
          remoteCreatedAt: remoteCreatedAt,
          localCreatedAt: await _localCreatedAt(),
        );

        if (action == BackupSyncAction.restore && remoteContent != null) {
          // importData keeps the previous local data in pre_restore_backup.json.
          await AppDatabase.instance.importData(remoteContent);
          await prefs.setString(stampKey, remoteStamp!);
          await prefs.setBool(_accountInitializedKey!, true);
          completed = true;
          // importData refreshes the local automatic backup; its upload is
          // coalesced into the next loop, which verifies the restored file.
          _syncPending = true;
        } else {
          if (remoteContent != null) await _saveRemoteRecovery(remoteContent);
          completed = await _uploadCurrentAutomaticBackup(client, path, prefs);
          if (completed) {
            final stamp = await _remoteStamp(client, path);
            if (stamp != null) await prefs.setString(stampKey, stamp);
            await prefs.setBool(_accountInitializedKey!, true);
          }
        }
      } while (_syncPending);
      return completed;
    } finally {
      _syncing = false;
    }
  }

  /// Called after every successful local automatic-backup refresh.
  Future<bool> uploadLatestAutomaticBackup() => synchronizeAccountBackup();

  /// Cheap change detector for the single cloud object (no download).
  Future<String?> _remoteStamp(SupabaseClient client, String path) async {
    final userId = client.auth.currentUser!.id;
    final files = await client.storage
        .from(bucket)
        .list(path: userId, searchOptions: const SearchOptions(search: objectName));
    for (final f in files) {
      if (f.name == objectName) return f.updatedAt ?? f.createdAt ?? 'present';
    }
    return null;
  }

  DateTime? _createdAt(String? content) {
    if (content == null) return null;
    try {
      final decoded = jsonDecode(content);
      final v = decoded is Map ? decoded['created_at'] : null;
      return v is String ? DateTime.tryParse(v) : null;
    } catch (_) {
      return null;
    }
  }

  Future<DateTime?> _localCreatedAt() async {
    try {
      final directory = await getDatabasesPath();
      final file = File(p.join(directory, 'daftar-almahal-auto-backup.json'));
      if (!await file.exists()) return null;
      return _createdAt(await file.readAsString());
    } catch (_) {
      return null;
    }
  }

  /// Before the cloud copy is replaced by a different local snapshot, keep it.
  Future<void> _saveRemoteRecovery(String content) async {
    try {
      final directory = await getDatabasesPath();
      await File(p.join(directory, 'cloud_before_overwrite.json'))
          .writeAsString(content, flush: true);
    } catch (_) {}
  }

  Future<String?> _downloadIfPresent(SupabaseClient client, String path) async {
    try {
      final bytes = await client.storage.from(bucket).download(path);
      final content = utf8.decode(bytes);
      final decoded = jsonDecode(content);
      if (decoded is! Map ||
          decoded['format'] != 'daftar-almahal-backup' ||
          decoded['version'] is! int ||
          (decoded['version'] as int) < 1 ||
          (decoded['version'] as int) > kBackupFormatVersion) {
        throw const FormatException('النسخة السحابية غير صالحة أو إصدارها غير مدعوم.');
      }
      return content;
    } on StorageException catch (error) {
      final message = error.message.toLowerCase();
      if (error.statusCode == '404' ||
          message.contains('object not found') ||
          message.contains('not found')) {
        return null;
      }
      rethrow;
    }
  }

  Future<bool> _uploadCurrentAutomaticBackup(
    SupabaseClient client,
    String path,
    SharedPreferences prefs,
  ) async {
    final directory = await getDatabasesPath();
    final file = File(p.join(directory, 'daftar-almahal-auto-backup.json'));
    if (!await file.exists()) return false;

    final bytes = await file.readAsBytes();
    final decoded = jsonDecode(utf8.decode(bytes));
    if (decoded is! Map ||
        decoded['format'] != 'daftar-almahal-backup' ||
        decoded['version'] != kBackupFormatVersion) {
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

    // Verify remote bytes before recording success.
    final remoteBytes = await client.storage.from(bucket).download(path);
    if (sha256.convert(remoteBytes).toString() != sha256.convert(bytes).toString()) {
      throw const FormatException('تعذر التحقق من النسخة الاحتياطية بعد رفعها.');
    }
    await prefs.setString(_lastSuccessKey, DateTime.now().toUtc().toIso8601String());
    await prefs.setInt(_lastSizeKey, bytes.length);
    return true;
  }

  /// Downloads the account's single automatic backup. Used by settings restore.
  Future<String> downloadLatestAutomaticBackup() async {
    final client = _client;
    final path = _objectPath;
    if (client == null || path == null) {
      throw StateError('سجّل الدخول إلى حساب متجري أولاً.');
    }
    final content = await _downloadIfPresent(client, path);
    if (content == null) throw StateError('لا توجد نسخة احتياطية سحابية لهذا الحساب بعد.');
    return content;
  }

  Future<Map<String, Object?>> getLastUploadInfo() async {
    final prefs = await SharedPreferences.getInstance();
    return <String, Object?>{
      'uploaded_at': prefs.getString(_lastSuccessKey),
      'size': prefs.getInt(_lastSizeKey),
    };
  }

  /// Retry after login and whenever the app resumes, using restore-first logic.
  void initialize() {
    if (_initialized) return;
    _initialized = true;
    WidgetsBinding.instance.addObserver(this);
    try {
      _client?.auth.onAuthStateChange.listen((_) {
        unawaited(synchronizeAccountBackup().catchError((_) => false));
      });
    } catch (_) {
      // Offline startup remains fully local.
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(synchronizeAccountBackup().catchError((_) => false));
    }
  }
}

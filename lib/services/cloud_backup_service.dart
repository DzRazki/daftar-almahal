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

/// The cloud side of the single account backup object (injectable for tests).
abstract class BackupRemote {
  /// Signed-in account id, or null when logged out.
  String? get userId;

  /// Change marker of the cloud object (no download); null when it does not exist.
  Future<String?> stamp();

  /// Raw bytes of the cloud object; null when it does not exist.
  Future<List<int>?> download();

  Future<void> upload(List<int> bytes);
}

/// The local side: store database, local automatic backup file, recovery files.
abstract class BackupLocal {
  Future<bool> hasBusinessData();
  Future<void> importData(String json);

  /// Bytes of the validated local automatic backup, or null if none exists.
  Future<List<int>?> readAutomaticBackup();

  /// Keeps a copy of data that is about to be replaced (last few are retained).
  Future<void> saveRecovery(String prefix, String content);
}

class SupabaseBackupRemote implements BackupRemote {
  SupabaseClient? get _client {
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  /// On first login, restore a cloud backup when this device has no store data.
  /// On an established device, upload its newest local automatic backup.
  /// When the cloud copy changed elsewhere, the newer snapshot wins and the
  /// replaced side is kept as a recovery file. A fresh empty installation never
  /// overwrites cloud data.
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
        final userId = _remote.userId;
        if (userId == null) return completed;

        final prefs = await SharedPreferences.getInstance();
        final stampKey = '$_stampKeyPrefix$userId';
        final initializedKey = '$_initializedKeyPrefix$userId';
        final remoteStamp = await _remote.stamp();
        final remoteChanged = remoteStamp != null && remoteStamp != prefs.getString(stampKey);
        final hasLocalData = await _local.hasBusinessData();

        // The cloud copy is only downloaded when it may differ from what this
        // device last saw (first login, new phone, or another device uploaded).
        String? remoteContent;
        DateTime? remoteCreatedAt;
        if (remoteStamp != null && (!hasLocalData || remoteChanged)) {
          remoteContent = await _downloadValidated();
          remoteCreatedAt = _createdAt(remoteContent);
        }

        final action = decideBackupSync(
          remoteExists: remoteStamp != null,
          hasLocalData: hasLocalData,
          remoteChangedSinceLastSync: remoteChanged,
          remoteCreatedAt: remoteCreatedAt,
          localCreatedAt: _createdAt(await _readLocalText()),
        );

        if (action == BackupSyncAction.restore && remoteContent != null) {
          // importData keeps the previous local data in pre_restore_backup.json.
          await _local.importData(remoteContent);
          await prefs.setString(stampKey, remoteStamp!);
          await prefs.setBool(initializedKey, true);
          completed = true;
          // importData refreshes the local automatic backup; its upload is
          // coalesced into the next loop, which verifies the restored file.
          _syncPending = true;
        } else {
          if (remoteContent != null) {
            await _local.saveRecovery('cloud_before_overwrite', remoteContent);
          }
          completed = await _uploadCurrentAutomaticBackup(prefs);
          if (completed) {
            final stamp = await _remote.stamp();
            if (stamp != null) await prefs.setString(stampKey, stamp);
            await prefs.setBool(initializedKey, true);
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

  Future<String?> _readLocalText() async {
    try {
      final bytes = await _local.readAutomaticBackup();
      return bytes == null ? null : utf8.decode(bytes);
    } catch (_) {
      return null;
    }
  }

  /// Downloads and validates the cloud object; null when it does not exist.
  Future<String?> _downloadValidated() async {
    final bytes = await _remote.download();
    if (bytes == null) return null;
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
  }

  Future<bool> _uploadCurrentAutomaticBackup(SharedPreferences prefs) async {
    final bytes = await _local.readAutomaticBackup();
    if (bytes == null) return false;
    final decoded = jsonDecode(utf8.decode(bytes));
    if (decoded is! Map ||
        decoded['format'] != 'daftar-almahal-backup' ||
        decoded['version'] != kBackupFormatVersion) {
      throw const FormatException('النسخة التلقائية المحلية غير صالحة للرفع.');
    }

    await _remote.upload(bytes);

    // Verify remote bytes before recording success.
    final remoteBytes = await _remote.download();
    if (remoteBytes == null ||
        sha256.convert(remoteBytes).toString() != sha256.convert(bytes).toString()) {
      throw const FormatException('تعذر التحقق من النسخة الاحتياطية بعد رفعها.');
    }
    await prefs.setString(_lastSuccessKey, DateTime.now().toUtc().toIso8601String());
    await prefs.setInt(_lastSizeKey, bytes.length);
    return true;
  }

  /// Downloads the account's single automatic backup. Used by settings restore.
  Future<String> downloadLatestAutomaticBackup() async {
    if (_remote.userId == null) {
      throw StateError('سجّل الدخول إلى حساب متجري أولاً.');
    }
    final content = await _downloadValidated();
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

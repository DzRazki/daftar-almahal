import 'package:flutter_test/flutter_test.dart';
import 'package:daftar_almahal/services/cloud_backup_service.dart';

BackupSyncAction decide({
  bool remoteExists = true,
  bool hasLocalData = true,
  bool changed = false,
  DateTime? remote,
  DateTime? local,
}) =>
    decideBackupSync(
      remoteExists: remoteExists,
      hasLocalData: hasLocalData,
      remoteChangedSinceLastSync: changed,
      remoteCreatedAt: remote,
      localCreatedAt: local,
    );

void main() {
  final older = DateTime(2026, 12, 20, 10);
  final newer = DateTime(2026, 12, 24, 10);

  test('no cloud copy: upload', () {
    expect(decide(remoteExists: false), BackupSyncAction.upload);
    expect(decide(remoteExists: false, hasLocalData: false), BackupSyncAction.upload);
  });

  test('new phone (no local data): restore, never upload an empty database', () {
    expect(decide(hasLocalData: false, remote: older), BackupSyncAction.restore);
  });

  test('normal case: cloud unchanged since our last sync -> upload', () {
    expect(decide(changed: false, remote: newer, local: older), BackupSyncAction.upload);
  });

  test('another device uploaded something newer: restore (local copy is kept)', () {
    expect(decide(changed: true, remote: newer, local: older), BackupSyncAction.restore);
  });

  test('cloud changed but local is newer: upload', () {
    expect(decide(changed: true, remote: older, local: newer), BackupSyncAction.upload);
  });

  test('same snapshot (first run after update): upload, no restore', () {
    expect(decide(changed: true, remote: newer, local: newer), BackupSyncAction.upload);
  });

  test('cloud copy without a readable date never overwrites local', () {
    expect(decide(changed: true, remote: null, local: older), BackupSyncAction.upload);
  });

  test('no local snapshot yet but local data and newer cloud: restore', () {
    expect(decide(changed: true, remote: newer, local: null), BackupSyncAction.restore);
  });
}

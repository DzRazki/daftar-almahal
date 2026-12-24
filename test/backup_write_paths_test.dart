import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Guard: every public AppDatabase method that writes store data must refresh
/// the local backup (which then uploads). New write paths that forget it fail here.
void main() {
  test('every public AppDatabase write refreshes the local backup', () {
    final source = File('lib/db/app_database.dart').readAsStringSync();
    final chunks = source.split(RegExp(r'\n(?=  (?:static )?Future[^\n]*\{\n)'));
    final writes = RegExp(r'\.(insert|update|delete|rawInsert|rawUpdate|rawDelete|execute|batch)\(|\.transaction\(');
    // Internal sync-queue bookkeeping: not part of the exported store data.
    const allowed = {'acknowledgeSyncChanges', 'recordSyncFailure', 'getOrCreateSyncDeviceUuid'};
    final missing = <String>[];
    var checked = 0;
    for (final chunk in chunks) {
      final head = chunk.split('\n').first.trim();
      if (!head.startsWith('Future') && !head.startsWith('static Future')) continue;
      final name = RegExp(r'(\w+)\(').firstMatch(head)?.group(1);
      if (name == null || name.startsWith('_')) continue;
      if (!writes.hasMatch(chunk)) continue;
      checked++;
      if (!chunk.contains('_refreshAutomaticBackup') && !allowed.contains(name)) missing.add(name);
    }
    expect(checked, greaterThan(15));
    expect(missing, isEmpty, reason: 'writes without a backup refresh: $missing');
  });

  test('code outside AppDatabase that writes store tables refreshes the backup', () {
    final source = File('lib/services/pos_snapshot.dart').readAsStringSync();
    expect(source.contains('refreshBackupAfterExternalWrite'), isTrue);
  });
}
